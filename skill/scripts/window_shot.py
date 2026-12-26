#!/usr/bin/env python3
"""window_shot — 按窗截图 / 逐屏截图(继承自 control-mac 实战版,信封化)。

用法(三选一):
    ... window_shot.py --id 3321                 # 按 CGWindowNumber 截
    ... window_shot.py --window 关键词            # owner/title 子串匹配,多个取面积最大
    ... window_shot.py --display 2               # 截整个显示器(编号=state.displays 顺序,-D N)
可加:--out <路径>(默认落 ~/🤖AgentFileLocal/skillruns/icloud-macctl/shots/)
      --all(枚举窗口时含离屏/其他空间;离屏窗口照样可截 —— 不受遮挡与空间限制)

data 返回:目标窗口/屏幕元数据 + 像素尺寸 + scale + to_global 换算参数
    global_x = bounds_x + pixel_x / scale
    global_y = bounds_y + pixel_y / scale
"""

import argparse
import subprocess
import sys
import Quartz
from AppKit import NSScreen
import mcclib

CMD = "shot"


def build_displays() -> list[dict]:
    screens = NSScreen.screens()
    main_h = screens[0].frame().size.height
    out = []
    for i, s in enumerate(screens):
        f = s.frame()
        out.append({
            "index": i + 1,  # 对应 screencapture -D N(1 起)
            "id": int(s.deviceDescription()["NSScreenNumber"]),
            "name": s.localizedName(),
            "origin": [int(f.origin.x), int(main_h - f.origin.y - f.size.height)],
            "size": [int(f.size.width), int(f.size.height)],
        })
    return out


def rect_area(b: dict) -> int:
    return int(b["Width"]) * int(b["Height"])


def find_windows(include_all: bool) -> list[dict]:
    opts = (Quartz.kCGWindowListOptionAll if include_all else Quartz.kCGWindowListOptionOnScreenOnly) \
        | Quartz.kCGWindowListExcludeDesktopElements
    raw = Quartz.CGWindowListCopyWindowInfo(opts, Quartz.kCGNullWindowID) or []
    out = []
    for w in raw:
        if int(w.get("kCGWindowLayer", 0)) != 0:
            continue
        b = w.get("kCGWindowBounds")
        if not b or rect_area(b) <= 0:
            continue
        out.append({
            "id": int(w["kCGWindowNumber"]),
            "owner": w.get("kCGWindowOwnerName", ""),
            "title": w.get("kCGWindowName", ""),
            "bounds": [int(b["X"]), int(b["Y"]), int(b["Width"]), int(b["Height"])],
            "area": rect_area(b),
        })
    out.sort(key=lambda x: (-x["area"], x["id"]))
    return out


def px_size(path) -> tuple[int, int]:
    r = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(path)],
                       capture_output=True, text=True)
    w = h = None
    for line in r.stdout.splitlines():
        if "pixelWidth" in line:
            w = int(line.rsplit(":", 1)[1])
        elif "pixelHeight" in line:
            h = int(line.rsplit(":", 1)[1])
    if not w or not h:
        mcclib.die(CMD, "SIPS_FAILED", f"无法读取像素尺寸:{r.stderr.strip()}")
    return w, h


def main() -> None:
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--id", type=int)
    ap.add_argument("--window")
    ap.add_argument("--display", type=int)
    ap.add_argument("--out")
    ap.add_argument("--all", action="store_true")
    args = ap.parse_args()

    mcclib.ensure_dirs()

    if args.display is not None:
        displays = build_displays()
        hit = next((d for d in displays if d["index"] == args.display), None)
        if hit is None:
            mcclib.die(CMD, "DISPLAY_NOT_FOUND",
                       f"没有第 {args.display} 屏(现有 {len(displays)} 屏)",
                       hint="先跑 state.py 看 displays 顺序")
        out = args.out or str(mcclib.SHOTS_DIR / f"{mcclib.stamp()}_{mcclib.DEVICE}_disp{args.display}.png")
        r = subprocess.run(["screencapture", "-x", "-D", str(args.display), out],
                           capture_output=True, text=True)
        if r.returncode != 0:
            mcclib.die(CMD, "CAPTURE_FAILED", f"screencapture -D 失败:{r.stderr.strip()}")
        w, h = px_size(out)
        scale = round(w / hit["size"][0], 4)
        mcclib.ok(CMD, {
            "path": out,
            "target": {"type": "display", "index": hit["index"], "id": hit["id"],
                       "name": hit["name"], "bounds": hit["origin"] + hit["size"]},
            "image": {"w": w, "h": h, "scale": scale},
            "to_global": {"origin": hit["origin"],
                          "formula": "global = origin + pixel/scale"},
        })
        return

    wins = find_windows(args.all)
    target = None
    if args.id is not None:
        target = next((w for w in wins if w["id"] == args.id), None)
        if target is None:  # 离屏窗口不在 onscreen 枚举里时兜底全量再查
            target = next((w for w in find_windows(True) if w["id"] == args.id), None)
    elif args.window:
        kw = args.window.lower()
        cands = [w for w in wins if kw in w["owner"].lower() or kw in w["title"].lower()]
        target = cands[0] if cands else None
        if target is None and not args.all:
            cands = [w for w in find_windows(True)
                     if kw in w["owner"].lower() or kw in w["title"].lower()]
            target = cands[0] if cands else None
    else:
        mcclib.die(CMD, "USAGE", "必须给 --id / --window / --display 之一",
                   hint="先跑 state.py 拿窗口清单")

    if target is None:
        mcclib.die(CMD, "WINDOW_NOT_FOUND",
                   f"找不到窗口(id={args.id} 关键词={args.window})",
                   hint="跑 state.py 核对窗口清单;离屏窗口加 --all")
    if target.get("onscreen") is False:
        mcclib.note("目标窗口不在当前屏幕上(离屏/其他空间)—— 按窗截图不受影响,继续")

    out = args.out or str(mcclib.SHOTS_DIR / f"{mcclib.stamp()}_{mcclib.DEVICE}_win{target['id']}.png")

    r = subprocess.run(["screencapture", "-x", "-o", f"-l{target['id']}", out],
                       capture_output=True, text=True)
    if r.returncode != 0:
        mcclib.die(CMD, "CAPTURE_FAILED",
                   f"screencapture -l{target['id']} 失败:{r.stderr.strip()}",
                   hint="此失败=屏幕录制权限典型指纹;先跑 preflight.sh 看 C 项")
    w, h = px_size(out)
    bw = target["bounds"][2]
    scale = round(w / bw, 4) if bw else 1.0
    mcclib.ok(CMD, {
        "path": out,
        "target": {"type": "window", **target},
        "image": {"w": w, "h": h, "scale": scale},
        "to_global": {"origin": target["bounds"][:2],
                      "formula": "global = origin + pixel/scale"},
    })


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001 —— 信封化兜底
        mcclib.die(CMD, "SHOT_FAILED", str(e))
