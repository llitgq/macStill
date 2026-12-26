#!/usr/bin/env python3
"""state — 屏幕 / 窗口 / frontmost 感知(icloud-macctl 单一坐标事实源)。

用法:
    uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa \
        python3 "$(dirname "$0")/state.py" [--all]

输出(JSON 信封):
    displays[] : id(=CGDirectDisplayID) name origin[x,y] size[w,h] scale first(是否第0屏)
    windows[]  : id owner title bounds[x,y,w,h] area display(所属显示器id) onscreen
                 (默认只列 layer=0 的正常窗口;--all 连同其他空间/离屏窗口一起列出)
    frontmost  : name bundle_id pid
    display_map: {display_id: [window_id, ...]}(按重叠面积归属)
    title_available: 标题字段是否可用(false ⇒ 屏幕录制指纹:窗口名已被系统隐去)

坐标:CG 全局坐标,原点=主显示器左上角;其他显示器表现为负值。
显示顺序与 `screencapture -D N`(1 起)一致:displays 第 i 项 ↔ -D (i+1)。
"""

import sys
import Quartz
from AppKit import NSWorkspace, NSScreen
import mcclib

CMD = "state"


def build_displays() -> list[dict]:
    screens = NSScreen.screens()
    main_h = screens[0].frame().size.height
    out = []
    for i, s in enumerate(screens):
        f = s.frame()
        desc = s.deviceDescription()
        did = int(desc["NSScreenNumber"])
        out.append({
            "id": did,
            "name": s.localizedName(),
            "origin": [int(f.origin.x), int(main_h - f.origin.y - f.size.height)],
            "size": [int(f.size.width), int(f.size.height)],
            "scale": float(s.backingScaleFactor()),
            "first": i == 0,
        })
    return out


def rect_area(r: dict) -> int:
    return int(r["Width"]) * int(r["Height"])


def overlap(wb: dict, d: dict) -> int:
    wx, wy = int(wb["X"]), int(wb["Y"])
    ww, wh = int(wb["Width"]), int(wb["Height"])
    dx, dy = d["origin"]
    dw, dh = d["size"]
    ox = max(0, min(wx + ww, dx + dw) - max(wx, dx))
    oy = max(0, min(wy + wh, dy + dh) - max(wy, dy))
    return ox * oy


def build_windows(displays: list[dict], include_all: bool) -> list[dict]:
    if include_all:
        opts = Quartz.kCGWindowListOptionAll | Quartz.kCGWindowListExcludeDesktopElements
    else:
        opts = Quartz.kCGWindowListOptionOnScreenOnly | Quartz.kCGWindowListExcludeDesktopElements
    raw = Quartz.CGWindowListCopyWindowInfo(opts, Quartz.kCGNullWindowID) or []
    wins = []
    for w in raw:
        layer = int(w.get("kCGWindowLayer", 0))
        if not include_all and layer != 0:
            continue
        b = w.get("kCGWindowBounds")
        if not b or rect_area(b) <= 0:
            continue
        wid = int(w["kCGWindowNumber"])
        best, best_a = None, -1
        for d in displays:
            a = overlap(b, d)
            if a > best_a:
                best, best_a = d["id"], a
        wins.append({
            "id": wid,
            "owner": w.get("kCGWindowOwnerName", ""),
            "title": w.get("kCGWindowName", ""),
            "bounds": [int(b["X"]), int(b["Y"]), int(b["Width"]), int(b["Height"])],
            "area": rect_area(b),
            "layer": layer,
            "onscreen": bool(w.get("kCGWindowIsOnscreen", False)),
            "display": best,
        })
    wins.sort(key=lambda x: (-x["area"], x["id"]))
    return wins


def main() -> None:
    include_all = "--all" in sys.argv[1:]
    displays = build_displays()
    windows = build_windows(displays, include_all)
    app = NSWorkspace.sharedWorkspace().frontmostApplication()
    front = None
    if app is not None:
        front = {"name": app.localizedName(),
                 "bundle_id": app.bundleIdentifier(),
                 "pid": int(app.processIdentifier())}
    display_map: dict[str, list[int]] = {}
    for w in windows:
        display_map.setdefault(str(w["display"]), []).append(w["id"])
    title_available = any(w["title"] for w in windows)
    mcclib.ok(CMD, {
        "displays": displays,
        "windows": windows,
        "frontmost": front,
        "display_map": display_map,
        "title_available": title_available,
        "note": "bounds=CG全局坐标(主屏左上原点);displays 第 i 项对应 screencapture -D (i+1);"
                "title_available=false ⇒ 屏幕录制权限指纹",
    })


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # noqa: BLE001 —— 信封化兜底
        mcclib.die(CMD, "STATE_FAILED", str(e))
