#!/usr/bin/env python3
"""ax_tree — AX 元素树感知(元素带稳定 ref + 能力表 + 坐标,快照落盘)。

用法:
    uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa \
        --with pyobjc-framework-ApplicationServices \
        python3 "$(dirname "$0")/ax_tree.py" [--app AppName|--pid N] [--depth N] \
        [--window 关键词] [--root e12]

行为:
  · 对目标 App 的 AX 树做限深遍历,每个元素分配 ref(e1,e2,…),记录:
    role/title/value 摘要/全局坐标 pos(CG)/size/可用动作 actions/深度/路径链 path
  · 快照整存 SNAP_DIR/<snapshot_id>.json(device/app/elements 全量)——
    act.py 靠 path 链回活树重解析,role/title 不符即报 STALE_REF(防呆铁闸)
  · --root e12:以该元素为根下钻生成【新快照】(新 ref,原快照文件不动)
  · 元素上限 500,超限截断并在 data.truncated 提示下钻

坐标:pos 为 CG 全局坐标,直接可喂 act.py 的 CGEvent 定点与 window_shot 的换算。
"""

import argparse
import json
import sys
import time
import ApplicationServices as AS
from AppKit import NSWorkspace
import mcclib

CMD = "ax"
MAX_ELEMENTS = 500
MAX_VALUE_LEN = 48


def ax_copy(el, attr):
    err, val = AS.AXUIElementCopyAttributeValue(el, attr, None)
    return err, val


def ax_str(el, attr) -> str:
    err, val = ax_copy(el, attr)
    if err == 0 and val is not None:
        try:
            return str(val)
        except Exception:
            return ""
    return ""


def ax_geo(el):
    """返回 (pos[x,y] CG 全局, size[w,h]);取不到则 (None, None)。"""
    err, pv = ax_copy(el, AS.kAXPositionAttribute)
    err2, sv = ax_copy(el, AS.kAXSizeAttribute)
    pos = size = None
    if err == 0 and pv is not None:
        try:
            okp, pt = AS.AXValueGetValue(pv, AS.kAXValueCGPointType, None)
            if okp:
                pos = [round(pt.x), round(pt.y)] if hasattr(pt, "x") else [round(pt[0]), round(pt[1])]
        except Exception:
            pos = None
    if err2 == 0 and sv is not None:
        try:
            oks, sz = AS.AXValueGetValue(sv, AS.kAXValueCGSizeType, None)
            if oks:
                size = [round(sz.width), round(sz.height)] if hasattr(sz, "width") else [round(sz[0]), round(sz[1])]
        except Exception:
            size = None
    return pos, size


def _clean_action(n) -> str:
    """部分 App 返回 AXAction 对象(str() 是多行 Name:/Target: 块),取首行清洗。"""
    s = str(n).splitlines()[0].strip()
    if s.startswith("Name:"):
        s = s[5:].strip()
    return s


def ax_actions(el) -> list[str]:
    err, names = AS.AXUIElementCopyActionNames(el, None)
    if err == 0 and names:
        return [_clean_action(n) for n in names if _clean_action(n)]
    return []


def find_app(arg_app: str | None, arg_pid: int | None):
    ws = NSWorkspace.sharedWorkspace()
    apps = [a for a in ws.runningApplications() if a.activationPolicy() == 0]
    if arg_pid is not None:
        for a in apps:
            if a.processIdentifier() == arg_pid:
                return a
        mcclib.die(CMD, "APP_NOT_FOUND", f"没有 pid={arg_pid} 的前台类应用")
    if arg_app:
        kw = arg_app.lower()
        hits = [a for a in apps
                if kw in a.localizedName().lower() or kw in (a.bundleIdentifier() or "").lower()]
        if not hits:
            known = ", ".join(sorted(a.localizedName() for a in apps)[:30])
            mcclib.die(CMD, "APP_NOT_FOUND", f"找不到应用「{arg_app}」",
                       hint=f"在跑的有:{known}")
        return hits[0]
    front = ws.frontmostApplication()
    if front is None:
        mcclib.die(CMD, "APP_NOT_FOUND", "没有前台应用,请给 --app 或 --pid")
    return front


class Tree:
    def __init__(self, maxdepth: int):
        self.maxdepth = maxdepth
        self.n = 0
        self.elements: dict[str, dict] = {}
        self.truncated = False

    def walk(self, el, parent: str | None, path: list, depth: int, label: str = "") -> str | None:
        if self.n >= MAX_ELEMENTS or depth > self.maxdepth:
            self.truncated = True
            return None
        self.n += 1
        ref = f"e{self.n}"
        role = ax_str(el, AS.kAXRoleAttribute) or "?"
        title = ax_str(el, AS.kAXTitleAttribute)
        subrole = ax_str(el, AS.kAXSubroleAttribute)
        value = ax_str(el, AS.kAXValueAttribute)
        if len(value) > MAX_VALUE_LEN:
            value = value[:MAX_VALUE_LEN] + "…"
        pos, size = ax_geo(el)
        rec = {
            "ref": ref, "parent": parent, "depth": depth, "label": label,
            "role": role, "subrole": subrole or None,
            "title": title or None, "value": value or None,
            "pos": pos, "size": size,
            "actions": ax_actions(el),
            "path": path,
        }
        self.elements[ref] = rec
        if depth < self.maxdepth:
            err, kids = ax_copy(el, AS.kAXChildrenAttribute)
            if err == 0 and kids:
                for i, k in enumerate(kids):
                    self.walk(k, ref, path + [{"a": "AXChildren", "i": i}], depth + 1)
        return ref


def render(elements: dict) -> str:
    lines = []

    def add(ref: str) -> None:
        e = elements[ref]
        pad = "  " * e["depth"]
        bits = [ref, e["role"]]
        if e["title"]:
            bits.append(f"'{e['title']}'")
        if e["value"]:
            bits.append(f"val={e['value']!r}")
        if e["pos"] and e["size"]:
            bits.append(f"@({e['pos'][0]},{e['pos'][1]}) {e['size'][0]}x{e['size'][1]}")
        if e["actions"]:
            bits.append("[" + ",".join(e["actions"][:4]) + "]")
        lines.append(pad + "  ".join(bits))

    roots = sorted((r for r, e in elements.items() if e["parent"] is None),
                   key=lambda r: elements[r]["depth"])
    for r in roots:
        add(r)
    by_parent: dict[str, list[str]] = {}
    for r, e in elements.items():
        if e["parent"]:
            by_parent.setdefault(e["parent"], []).append(r)
    # 按父子序输出(DFS)
    ordered: list[str] = []
    stack = [r for r in reversed(roots)]
    while stack:
        r = stack.pop()
        ordered.append(r)
        for c in reversed(by_parent.get(r, [])):
            stack.append(c)
    lines = []
    for r in ordered:
        add(r)
    return "\n".join(lines)


def main() -> None:
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--app")
    ap.add_argument("--pid", type=int)
    ap.add_argument("--depth", type=int, default=8)
    ap.add_argument("--window")
    ap.add_argument("--root")  # 保留参数:下钻在 resolve 中实现
    args = ap.parse_args()

    mcclib.ensure_dirs()
    app = find_app(args.app, args.pid)
    pid = app.processIdentifier()
    root_el = AS.AXUIElementCreateApplication(pid)
    err, wins = ax_copy(root_el, AS.kAXWindowsAttribute)
    if err != 0:
        mcclib.die(CMD, "AX_FAILED",
                   f"AXWindows 读取失败 err={err}",
                   hint="err=-25211 等 ⇒ 辅助功能权限;先跑 preflight.sh A 项;应用可能无窗口")

    tw = args.window.lower() if args.window else None
    tree = Tree(args.depth)
    for i, w in enumerate(wins or []):
        wtitle = ax_str(w, AS.kAXTitleAttribute)
        if tw and tw not in wtitle.lower():
            continue
        tree.walk(w, None, [{"a": "AXWindows", "i": i}], 0, label=wtitle)

    if args.root:
        base = tree.elements.get(args.root)
        if base is None:
            mcclib.die(CMD, "REF_NOT_FOUND", f"本快照内没有 {args.root}",
                       hint="--root 只能在本次输出的 refs 里挑")
        sub = Tree(args.depth)
        # 重取窗口再按路径链下钻,保证根是活树元素;
        # 子树内所有 ref 的 path 前缀带上根路径 ⇒ 新快照的 ref 依旧从 App 根全局可解析
        el, err = resolve_path(root_el, base["path"])
        if err != 0 or el is None:
            mcclib.die(CMD, "STALE_REF", f"根 {args.root} 无法按路径链重解析",
                       hint="界面已变化 ⇒ 重新跑一次 ax_tree 取新快照")
        sub.walk(el, None, list(base["path"]), 0, label=base["title"] or base["role"])
        tree = sub

    elements = tree.elements
    snap_id = f"{time.strftime('%Y%m%d-%H%M%S')}_{mcclib.DEVICE}_{app.localizedName()}"
    snap_path = mcclib.SNAP_DIR / f"{snap_id}.json"
    snap = {
        "snapshot_id": snap_id,
        "device": mcclib.DEVICE,
        "created": time.strftime("%Y-%m-%d %H:%M:%S"),
        "app": {"name": app.localizedName(), "pid": pid,
                "bundle_id": app.bundleIdentifier()},
        "elements": elements,
        "truncated": tree.truncated,
    }
    snap_path.write_text(json.dumps(snap, ensure_ascii=False, indent=1), encoding="utf-8")

    mcclib.ok(CMD, {
        "snapshot_id": snap_id,
        "snapshot_file": str(snap_path),
        "app": snap["app"],
        "count": len(elements),
        "truncated": tree.truncated,
        "elements": elements,
        "render": render(elements),
        "next": f"act.py --snapshot {snap_id} --ref eN click|type|key|set|press …",
    })


def resolve_path(root_el, path: list):
    """按快照存的路径链在活树上重解析;每步校验索引不越界。"""
    el = root_el
    for step in path:
        attr = step["a"]
        err, kids = AS.AXUIElementCopyAttributeValue(el, attr, None)
        if err != 0 or not kids or step["i"] >= len(kids):
            return None, err or -1
        el = kids[step["i"]]
    return el, 0


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001 —— 信封化兜底
        mcclib.die(CMD, "AX_FAILED", str(e))
