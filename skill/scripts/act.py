#!/usr/bin/env python3
"""act — 动作执行(--ref 寻址 + STALE_REF 防呆 + 优先级链 + 私有事件源)。

用法(全部走 JSON 信封;密钥类文本一律 --stdin,不进 argv/日志):
    … act.py --snapshot <id> --ref eN click [--verify]
    … act.py --snapshot <id> --ref eN dblclick | right | press | focus
    … act.py --snapshot <id> --ref eN type --text "中文"   |  --stdin
    … act.py --snapshot <id> --ref eN set  --text "值"     |  --stdin
    … act.py --snapshot <id> --ref eN scroll --dy 5 [--dx 0]
    … act.py --key "cmd+s"                                  # 发给前台应用
    … act.py --move --x 100 --y 200                         # 裸移动光标

机制与铁则:
  · ref 解析:快照 path 链 → 活树逐级重解析 → role/title 校验,不符即
    STALE_REF(error.disposition="re-snapshot")——界面变了必须重照快照,拒绝盲操作
  · click 优先级:元素有 AXPress ⇒ AX 动作;否则 CGEvent 定点点击
  · set 优先级:AXValue 可写 ⇒ AX 写入;否则 focus+逐字注入
  · 键鼠 CGEvent 一律用【私有事件源】kCGEventSourceStatePrivate(-1) 创建,
    并打 userData 魔数 ACT_MAGIC —— 预留:锁屏 APP 以此放行 Agent 事件、拦截物理输入
  · CGEvent 点击前若目标 App 非前台 ⇒ 先激活(老 skill 坑:不激活点击只落焦不响应)
"""

import argparse
import json
import sys
import time
import Quartz
import ApplicationServices as AS
from AppKit import NSWorkspace
import mcclib
from ax_tree import ax_copy, ax_str, ax_geo, ax_actions

CMD = "act"

# 预留锁屏 APP 识别位:私有源 + userData 魔数(物理外设事件无此标记)
ACT_MAGIC = 0x6D6163746C  # 'mactl'
PRIVATE_SOURCE = -1       # kCGEventSourceStatePrivate
F_KCGEVENTSOURCEUSERDATA = getattr(Quartz, "kCGEventSourceUserData", 41)

KEYCODES = {
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
    "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
    "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
    "0": 29, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25,
    "-": 27, "=": 24, "[": 33, "]": 30, ";": 41, "'": 39, ",": 43, ".": 47, "/": 44, "\\": 42, "`": 50,
    "return": 36, "enter": 36, "tab": 48, "space": 49, "esc": 53, "escape": 53,
    "delete": 51, "backspace": 51, "forwarddelete": 117,
    "up": 126, "down": 125, "left": 123, "right": 124,
    "f1": 80, "f2": 79, "f3": 81, "f4": 91, "f5": 89, "f6": 87,
    "f7": 92, "f8": 88, "f9": 90, "f10": 76, "f11": 71, "f12": 81,
    "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
}
MODS = {"cmd": 0x100000, "command": 0x100000,
        "ctrl": 0x40000, "control": 0x40000,
        "alt": 0x80000, "option": 0x80000,
        "shift": 0x20000, "fn": 0x800000}


class Src:
    """私有事件源(模块级单例):Agent 合成事件的身份证。"""
    _src = None

    @classmethod
    def get(cls):
        if cls._src is None:
            cls._src = Quartz.CGEventSourceCreate(PRIVATE_SOURCE)
        return cls._src


def mark(ev):
    Quartz.CGEventSetIntegerValueField(ev, F_KCGEVENTSOURCEUSERDATA, ACT_MAGIC)
    return ev


def cg_move(pt):
    Quartz.CGEventPost(0, mark(Quartz.CGEventCreateMouseEvent(Src.get(), 5, pt, 0)))
    time.sleep(0.04)


def cg_click(pt, button: int = 0, clicks: int = 1):
    down_type = {0: 1, 1: 3}.get(button, 3)
    up_type = {0: 2, 1: 4}.get(button, 4)
    cg_move(pt)
    for i in range(1, clicks + 1):
        d = Quartz.CGEventCreateMouseEvent(Src.get(), down_type, pt, button)
        u = Quartz.CGEventCreateMouseEvent(Src.get(), up_type, pt, button)
        for ev in (d, u):
            Quartz.CGEventSetIntegerValueField(ev, Quartz.kCGMouseEventClickState, i)
        Quartz.CGEventPost(0, mark(d))
        time.sleep(0.03)
        Quartz.CGEventPost(0, mark(u))
        time.sleep(0.1)


def cg_scroll(pt, dy: int, dx: int = 0):
    cg_move(pt)
    ev = Quartz.CGEventCreateScrollWheelEvent(Src.get(), 1, 1, int(-dy))  # 1=线单位,正值=上滚 ⇒ dy 正=上
    if dx:
        Quartz.CGEventSetIntegerValueField(ev, Quartz.kCGScrollWheelEventDeltaAxis2, -int(dx))
    Quartz.CGEventPost(0, mark(ev))
    time.sleep(0.15)


def cg_type_text(text: str):
    src = Src.get()
    for ch in text:
        if ch == "\n":
            cg_key("return")
            continue
        n = len(ch.encode("utf-16-le")) // 2  # UniCharCount 按 UTF-16 码元计
        down = Quartz.CGEventCreateKeyboardEvent(src, 0, True)
        up = Quartz.CGEventCreateKeyboardEvent(src, 0, False)
        for ev in (down, up):
            Quartz.CGEventKeyboardSetUnicodeString(ev, n, ch)
            mark(ev)
        Quartz.CGEventPost(0, down)
        time.sleep(0.008)
        Quartz.CGEventPost(0, up)
        time.sleep(0.012)


def cg_key(combo: str):
    parts = [p.strip().lower() for p in combo.split("+") if p.strip()]
    if not parts:
        mcclib.die(CMD, "USAGE", "空组合", hint='形如 "cmd+s" / "return" / "shift+cmd+4"')
    flags = 0
    for p in parts[:-1]:
        if p not in MODS:
            mcclib.die(CMD, "USAGE", f"未知修饰键 {p}", hint=str(list(MODS)))
        flags |= MODS[p]
    key = parts[-1]
    code = KEYCODES.get(key)
    if code is None:
        mcclib.die(CMD, "USAGE", f"未知按键 {key}", hint="支持 a-z/0-9/常用符号/命名键(return esc tab f1…)")
    d = Quartz.CGEventCreateKeyboardEvent(Src.get(), code, True)
    u = Quartz.CGEventCreateKeyboardEvent(Src.get(), code, False)
    for ev in (d, u):
        Quartz.CGEventSetFlags(ev, flags)
        mark(ev)
    Quartz.CGEventPost(0, d)
    time.sleep(0.02)
    Quartz.CGEventPost(0, u)
    time.sleep(0.08)


# ── ref 解析与防呆 ─────────────────────────────────────────

def load_snapshot(snap_id: str | None) -> dict:
    mcclib.ensure_dirs()
    if snap_id:
        p = mcclib.SNAP_DIR / f"{snap_id}.json"
        if not p.exists():
            mcclib.die(CMD, "SNAPSHOT_NOT_FOUND", f"{p} 不存在",
                       hint="先跑 ax_tree.py 生成快照")
    else:
        snaps = sorted(mcclib.SNAP_DIR.glob("*.json"))
        if not snaps:
            mcclib.die(CMD, "SNAPSHOT_NOT_FOUND", "无快照,先跑 ax_tree.py")
        p = snaps[-1]
    return json.loads(p.read_text(encoding="utf-8"))


def resolve_ref(snap: dict, ref: str):
    """快照 path 链 → 活树重解析 → role/title 校验。返回 (live_el, rec)。"""
    rec = (snap.get("elements") or {}).get(ref)
    if rec is None:
        mcclib.die(CMD, "REF_NOT_FOUND", f"快照 {snap['snapshot_id']} 内没有 {ref}",
                   disposition_hint="重跑 ax_tree 后用新 ref")
    pid = snap["app"]["pid"]
    app = next((a for a in NSWorkspace.sharedWorkspace().runningApplications()
                if a.processIdentifier() == pid), None)
    if app is None:
        mcclib.die(CMD, "APP_NOT_RUNNING", f"{snap['app']['name']}(pid {pid})已退出")
    el = AS.AXUIElementCreateApplication(pid)
    for step in rec["path"]:
        attr = step["a"]
        err, kids = AS.AXUIElementCopyAttributeValue(el, attr, None)
        if err != 0 or not kids or step["i"] >= len(kids):
            mcclib.fail(CMD, "STALE_REF",
                        f"ref {ref} 路径链断于 {attr}[{step['i']}]",
                        hint="界面已变化 ⇒ 重新跑 ax_tree.py 生成新快照再用新 ref",
                        extra={"disposition": "re-snapshot"})
            sys.exit(1)
        el = kids[step["i"]]
    live_role = ax_str(el, AS.kAXRoleAttribute)
    live_title = ax_str(el, AS.kAXTitleAttribute)
    if rec["role"] and live_role != rec["role"]:
        mcclib.fail(CMD, "STALE_REF",
                    f"ref {ref} 元素已变身:{rec['role']} → {live_role}(title {rec['title']!r}→{live_title!r})",
                    hint="重新跑 ax_tree.py 取新快照",
                    extra={"disposition": "re-snapshot"})
        sys.exit(1)
    if rec["title"] and live_title != rec["title"]:
        mcclib.fail(CMD, "STALE_REF",
                    f"ref {ref} 标题已变:{rec['title']!r} → {live_title!r}",
                    hint="重新跑 ax_tree.py 取新快照",
                    extra={"disposition": "re-snapshot"})
        sys.exit(1)
    return el, rec


def ensure_front(app_pid: int) -> str:
    """CGEvent 定点前确保目标 App 前台;返回说明(已在前台/已激活)。"""
    ws = NSWorkspace.sharedWorkspace()
    front = ws.frontmostApplication()
    target = next((a for a in ws.runningApplications() if a.processIdentifier() == app_pid), None)
    if target is None:
        mcclib.die(CMD, "APP_NOT_RUNNING", f"pid {app_pid} 已退出")
    if front is not None and front.processIdentifier() == app_pid:
        return "front"
    target.activateWithOptions_(1)  # NSApplicationActivateIgnoringOtherApps
    time.sleep(0.35)
    return "activated"


def live_center(el):
    pos, size = ax_geo(el)
    if not pos or not size:
        mcclib.die(CMD, "NO_GEOMETRY", "元素无坐标(可能已隐藏)", hint="重照快照")
    return Quartz.CGPointMake(pos[0] + size[0] / 2, pos[1] + size[1] / 2), pos, size


def readback(el) -> dict:
    return {"role": ax_str(el, AS.kAXRoleAttribute),
            "title": ax_str(el, AS.kAXTitleAttribute),
            "value": ax_str(el, AS.kAXValueAttribute)}


def read_stdin_text() -> str:
    return sys.stdin.read() if not sys.stdin.isatty() else ""


def main() -> None:
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--snapshot")
    ap.add_argument("--ref")
    ap.add_argument("--key")
    ap.add_argument("--move", action="store_true")
    ap.add_argument("--x", type=float)
    ap.add_argument("--y", type=float)
    ap.add_argument("--text")
    ap.add_argument("--stdin", action="store_true")
    ap.add_argument("--dx", type=float, default=0.0)
    ap.add_argument("--dy", type=float, default=0.0)
    ap.add_argument("--verify", action="store_true")
    ap.add_argument("--cgevent", action="store_true",
                    help="click 强制走 CGEvent 定点(真鼠标轨迹),跳过 AXPress 优先级")
    ap.add_argument("action", nargs="?", default=None)
    args = ap.parse_args()

    # 独立形态:组合键 / 裸移动(无需 action 位置参数)
    if args.key:
        cg_key(args.key)
        mcclib.ok(CMD, {"action": "key", "combo": args.key,
                        "source": "private", "magic": hex(ACT_MAGIC)})
        return
    if args.move:
        if args.x is None or args.y is None:
            mcclib.die(CMD, "USAGE", "--move 需 --x --y")
        cg_move(Quartz.CGPointMake(args.x, args.y))
        mcclib.ok(CMD, {"action": "move", "at": [args.x, args.y]})
        return
    if not args.action:
        mcclib.die(CMD, "USAGE",
                   "缺动作:click|dblclick|right|press|focus|type|set|scroll",
                   hint="--key/--move 为独立形态;--ref 形态例:--snapshot <id> --ref eN click")

    # --ref 形态
    if not args.ref:
        mcclib.die(CMD, "USAGE", f"动作 {args.action} 需要 --ref(或独立形态 --key/--move)")
    snap = load_snapshot(args.snapshot)
    el, rec = resolve_ref(snap, args.ref)
    pid = snap["app"]["pid"]
    act = args.action
    data: dict = {"action": act, "ref": args.ref,
                  "snapshot_id": snap["snapshot_id"],
                  "app": snap["app"]["name"]}

    if act == "click":
        if "AXPress" in ax_actions(el) and not args.cgevent:
            AS.AXUIElementPerformAction(el, "AXPress")  # AX 动作后台即可生效,无需抢前台
            data["mechanism"] = "AXPress"
        else:
            data["foreground"] = ensure_front(pid)
            center, _, _ = live_center(el)
            cg_click(center)
            data["mechanism"] = "cgevent"
    elif act == "dblclick":
        data["foreground"] = ensure_front(pid)  # 老坑:双击不激活只落焦不响应
        center, _, _ = live_center(el)
        cg_click(center, clicks=2)
        data["mechanism"] = "cgevent"
    elif act == "right":
        data["foreground"] = ensure_front(pid)
        center, _, _ = live_center(el)
        cg_click(center, button=1)
        data["mechanism"] = "cgevent"
    elif act == "press":
        acts = ax_actions(el)
        if "AXPress" not in acts:
            mcclib.die(CMD, "NO_ACTION", f"元素无 AXPress(可用:{acts[:6]})",
                       hint="改用 click(CGEVENT 定点)或先重照快照")
        AS.AXUIElementPerformAction(el, "AXPress")
        data["mechanism"] = "AXPress"
    elif act == "focus":
        err = AS.AXUIElementSetAttributeValue(
            el, AS.kAXFocusedAttribute, True)
        if err != 0:
            center, _, _ = live_center(el)
            cg_click(center)
            data["mechanism"] = "cgevent_click_fallback"
        else:
            data["mechanism"] = "AXFocused"
        time.sleep(0.15)
    elif act == "set":
        text = read_stdin_text() if args.stdin else args.text
        if text is None:
            mcclib.die(CMD, "USAGE", "set 需要 --text 或 --stdin")
        err = AS.AXUIElementSetAttributeValue(el, AS.kAXValueAttribute, text)
        if err == 0:
            data["mechanism"] = "AXValue_set"
        else:
            ensure_front(pid)
            center, _, _ = live_center(el)
            cg_click(center)
            cg_type_text(text)
            data["mechanism"] = "focus+type_fallback"
        time.sleep(0.15)
    elif act == "type":
        text = read_stdin_text() if args.stdin else args.text
        if not text:
            mcclib.die(CMD, "USAGE", "type 需要 --text 或 --stdin")
        err = AS.AXUIElementSetAttributeValue(el, AS.kAXFocusedAttribute, True)
        if err != 0:  # AX 设焦失败 ⇒ 定点点击落焦(需前台)
            data["foreground"] = ensure_front(pid)
            center, _, _ = live_center(el)
            cg_click(center)
        else:
            data["mechanism"] = "cg_unicode"
        time.sleep(0.12)
        cg_type_text(text)
        data["mechanism"] = data.get("mechanism", "cg_unicode")
        data["chars"] = len(text)
    elif act == "scroll":
        data["foreground"] = ensure_front(pid)  # 滚轮事件落在前台应用
        center, _, _ = live_center(el)
        cg_scroll(center, int(args.dy), int(args.dx))
        data["mechanism"] = "cg_scroll"
    else:
        mcclib.die(CMD, "USAGE", f"未知动作 {act}",
                   hint="click|dblclick|right|press|focus|type|set|scroll")

    if args.verify:
        data["readback"] = readback(el)
    mcclib.ok(CMD, data)


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001 —— 信封化兜底
        mcclib.die(CMD, "ACT_FAILED", str(e))
