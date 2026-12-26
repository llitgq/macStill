#!/bin/bash
# preflight — icloud-macctl 四层红绿灯
#   A  辅助功能(AX 读取)          System Events 行为探针
#   B  辅助功能(事件投递 CGEvent) API 预检 + 私有源鼠标 +1px 行为探针(完成后原位还原)
#   C  屏幕录制(按窗截图)          screencapture -l 行为探针(缺权限时必然失败,指纹=壁纸无窗口)
#   D  功能自检(能力实测)          D1 整屏实截 · D2 离屏窗口实截 · D3 真实点击(前台切换为证)
#                                   · D4 真实拖动+还原(Bounds 差值为证)—— 权限绿≠能力能用,
#                                     长链路 selftest 前必须 D 层全绿/跳过
# 用法:bash "$(dirname "$0")/preflight.sh"
# 输出:人类可读红绿灯 + 末行纯 JSON(PREFLIGHT 行)供机器判定;退出码 0=全绿 1=有红
set -uo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
RUN="$HOME/🤖AgentFileLocal/skillruns/icloud-macctl"
mkdir -p "$RUN/tmp"
PCAP="$RUN/tmp/preflight_window.png"

echo "════ icloud-macctl preflight ════"

# ── 0. 环境件 ──────────────────────────────────────────────
HAS_UV=green
command -v uv >/dev/null 2>&1 || HAS_UV=red
command -v python3 >/dev/null 2>&1 || HAS_UV=red
if [ "$HAS_UV" = red ]; then
  echo "• 环境(uv/python3):RED —— 本技能脚本依赖 uv + pyobjc 运行"
  echo "  修复:brew install uv(或检查 PATH)"
else
  echo "• 环境(uv/python3):GREEN"
fi

# ── A. 辅助功能:AX 读取 ───────────────────────────────────
ax_out=$(osascript -e 'tell application "System Events" to count windows of application process "Finder"' 2>&1)
if [ $? -eq 0 ]; then
  A=green
  echo "• A 辅助功能(AX 读取):GREEN —— System Events 可读应用窗口(返回 $ax_out)"
else
  A=red
  echo "• A 辅助功能(AX 读取):RED —— $ax_out"
  echo "  修复:系统设置 → 隐私与安全性 → 辅助功能,给宿主(运行 Claude 的 App)开权限;"
  echo "        列表里有条目但已开仍红 → 关一次再开;仍不行 → 终端执行 tccutil reset Accessibility 后重新授权"
fi

# ── B. 事件投递:CGPreflightPostEventAccess + 私有源行为探针 ──
b_json=$(python3 - <<'PYEOF'
import ctypes, json, time
from ctypes import c_double, c_int64, c_uint32, c_void_p, Structure, c_bool

cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")

class CGPoint(Structure):
    _fields_ = [("x", c_double), ("y", c_double)]

cg.CGPreflightPostEventAccess.restype = c_bool
api_ok = bool(cg.CGPreflightPostEventAccess())

cg.CGEventCreate.restype = c_void_p
cg.CGEventCreate.argtypes = [c_void_p]
cg.CGEventGetLocation.restype = CGPoint
cg.CGEventGetLocation.argtypes = [c_void_p]
p0 = cg.CGEventGetLocation(cg.CGEventCreate(None))

cg.CGEventSourceCreate.restype = c_void_p
cg.CGEventSourceCreate.argtypes = [c_int64]
src = cg.CGEventSourceCreate(-1)            # kCGEventSourceStatePrivate(预留:锁屏 APP 放行合成事件用)

cg.CGEventCreateMouseEvent.restype = c_void_p
cg.CGEventCreateMouseEvent.argtypes = [c_void_p, c_uint32, CGPoint, c_uint32]
cg.CGEventPost.argtypes = [c_uint32, c_void_p]

def try_move(dx, dy):
    ev = cg.CGEventCreateMouseEvent(src, 5, CGPoint(p0.x + dx, p0.y + dy), 0)  # kCGEventMouseMoved
    cg.CGEventPost(0, ev)                   # kCGHIDEventTap
    time.sleep(0.15)
    return cg.CGEventGetLocation(cg.CGEventCreate(None))

moved = False
for dx, dy in ((1, 1), (-1, -1)):
    p1 = try_move(dx, dy)
    if abs(p1.x - p0.x) > 0.4 or abs(p1.y - p0.y) > 0.4:
        moved = True
        break

back = cg.CGEventCreateMouseEvent(src, 5, CGPoint(p0.x, p0.y), 0)
cg.CGEventPost(0, back)                      # 原位还原
print(json.dumps({"api": api_ok, "moved": moved}))
PYEOF
)
b_api=$(printf '%s' "$b_json" | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d["api"])' 2>/dev/null || echo parse_err)
b_moved=$(printf '%s' "$b_json" | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d["moved"])' 2>/dev/null || echo parse_err)
if [ "$b_api" = "True" ] && [ "$b_moved" = "True" ]; then
  B=green
  echo "• B 事件投递(Ctrl/键鼠合成):GREEN —— API 预检过,+1px 行为探针生效并已原位还原"
  echo "  预留:本次探针已用私有事件源(kCGEventSourceStatePrivate),锁屏 APP 将按此放行 Agent 事件"
elif [ "$b_api" = "True" ] && [ "$b_moved" = "False" ]; then
  B=red
  echo "• B 事件投递:RED —— API 预检过但事件未生效(可能被拦截类工具过滤,或事件源异常)"
elif [ "$b_api" = "False" ]; then
  B=red
  echo "• B 事件投递:RED —— CGPreflightPostEventAccess=false,缺辅助功能权限(与 A 同一处授权)"
else
  B=red
  echo "• B 事件投递:RED —— 探针输出异常:$b_json"
fi

# ── C. 屏幕录制:按窗截图行为探针 ──────────────────────────
c_json=""
if [ "$HAS_UV" = green ]; then
  c_json=$(uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa python3 - <<'PYEOF'
import json, sys
import Quartz
from AppKit import NSWorkspace

app = NSWorkspace.sharedWorkspace().frontmostApplication()
fname = app.localizedName()
opts = Quartz.kCGWindowListOptionOnScreenOnly | Quartz.kCGWindowListExcludeDesktopElements
wins = Quartz.CGWindowListCopyWindowInfo(opts, Quartz.kCGNullWindowID) or []
cands = [w for w in wins if w.get("kCGWindowLayer", 99) == 0]
front = [w for w in cands if w.get("kCGWindowOwnerName") == fname]
pool = front or cands
if not pool:
    print(json.dumps({"ok": False, "err": "no_window"})); sys.exit(4)
def area(w):
    b = w["kCGWindowBounds"]; return b["Width"] * b["Height"]
w = max(pool, key=area)
print(json.dumps({"ok": True, "id": w["kCGWindowNumber"],
                  "owner": w.get("kCGWindowOwnerName", ""),
                  "title": w.get("kCGWindowName", "")}, ensure_ascii=False))
PYEOF
) 2>/dev/null
fi

if [ -z "$c_json" ]; then
  C=red
  echo "• C 屏幕录制(按窗截图):RED —— 无法枚举前置窗口(uv/pyobjc 环境缺失,见环境行)"
elif printf '%s' "$c_json" | grep -q '"err"'; then
  C=red
  echo "• C 屏幕录制:RED —— 当前无任何带窗口的应用,请先打开一个窗口再跑:$c_json"
else
  cwid=$(printf '%s' "$c_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["id"])')
  cwho=$(printf '%s' "$c_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["owner"])')
  rm -f "$PCAP"
  if screencapture -x -o -l"$cwid" "$PCAP" 2>/dev/null && [ -s "$PCAP" ]; then
    csize=$(stat -f%z "$PCAP" 2>/dev/null || echo 0)
    if [ "$csize" -ge 4096 ]; then
      C=green
      echo "• C 屏幕录制(按窗截图):GREEN —— 已实截 $cwho 窗口 #$cwid(${csize}B):$PCAP"
    else
      C=red
      echo "• C 屏幕录制:RED —— 截图文件过小(${csize}B),疑似降级合成"
    fi
  else
    C=red
    echo "• C 屏幕录制:RED —— screencapture -l 失败(典型指纹:full-screen 只截到壁纸无窗口)"
  fi
fi

if [ "$C" = red ]; then
  echo "  修复:系统设置 → 隐私与安全性 → 屏幕录制,给宿主开权限。"
  echo "        注意:条目可能是【无图标的小写 claude】,别只认大图标;开了必须【完全退出并重启宿主】才生效。"
  echo "        macOS 15 Sequoia 每月会再弹确认,点「允许」续期约 30 天。"
  echo "        重置重来:tccutil reset ScreenRecording(会清掉所有 App 的此权限,慎用)"
fi

# ── D. 功能自检:整屏实截 / 离屏实截 / 真实点击 / 真实拖动(带还原)──
# 权限绿 ≠ 能力能用;长链路 selftest 前先在这里各来一次真的。全绿/跳过才建议跑 selftest。
echo "• D 功能自检(能力实测):"

# D1 整屏实截
D1=red
D1F="$RUN/tmp/preflight_full.png"; rm -f "$D1F"
if screencapture -x "$D1F" 2>/dev/null && [ -s "$D1F" ]; then
  d1sz=$(stat -f%z "$D1F" 2>/dev/null || echo 0)
  if [ "$d1sz" -ge 30000 ]; then
    D1=green; echo "  · D1 整屏实截:GREEN(${d1sz}B):$D1F"
  else
    echo "  · D1 整屏实截:RED —— 文件仅 ${d1sz}B,疑似降级"
  fi
else
  echo "  · D1 整屏实截:RED —— screencapture 失败(同 C 项屏幕录制权限)"
fi

# D2 离屏窗口实截(没有离屏窗口 = SKIP,不算红)
D2=skip
d2_json=$(uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa python3 - <<'PYEOF' 2>/dev/null
import json, sys
import Quartz
wins = Quartz.CGWindowListCopyWindowInfo(
    Quartz.kCGWindowListOptionAll | Quartz.kCGWindowListExcludeDesktopElements,
    Quartz.kCGNullWindowID) or []
def area(w):
    b = w.get("kCGWindowBounds", {})
    return int(b.get("Width", 0)) * int(b.get("Height", 0))
cands = [w for w in wins
         if int(w.get("kCGWindowLayer", 99)) == 0
         and not w.get("kCGWindowIsOnscreen", True)
         and area(w) > 40000]
if not cands:
    print(json.dumps({"none": True})); sys.exit(0)
w = max(cands, key=area)
print(json.dumps({"id": w["kCGWindowNumber"], "owner": w.get("kCGWindowOwnerName", "")},
                 ensure_ascii=False))
PYEOF
)
if printf '%s' "$d2_json" | grep -q '"none"'; then
  echo "  · D2 离屏实截:SKIP(当前无离屏窗口;想验:把某窗口挪去别的空间/最小化到后台再跑)"
else
  d2id=$(printf '%s' "$d2_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["id"])' 2>/dev/null)
  d2ow=$(printf '%s' "$d2_json" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("owner",""))' 2>/dev/null)
  D2F="$RUN/tmp/preflight_off.png"; rm -f "$D2F"
  if [ -n "$d2id" ] && screencapture -x -o -l"$d2id" "$D2F" 2>/dev/null && [ -s "$D2F" ]; then
    D2=green; echo "  · D2 离屏实截:GREEN —— $d2ow 窗口 #$d2id(不在屏上)实截 $(stat -f%z "$D2F")B"
  else
    D2=red; echo "  · D2 离屏实截:RED —— $d2ow 窗口 #$d2id 截取失败"
  fi
fi

# D3 真实点击探针:私有源+魔数点桌面空白处,前台切到访达 = 效果铁证
D3=red
d3_json=$(uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa python3 - <<'PYEOF' 2>/dev/null
import json, time, sys
import Quartz
from AppKit import NSWorkspace
FIELD = getattr(Quartz, "kCGEventSourceUserData", 41)
MAGIC = 0x6D6163746C
src = Quartz.CGEventSourceCreate(-1)
def post(ev):
    Quartz.CGEventSetIntegerValueField(ev, FIELD, MAGIC)
    Quartz.CGEventPost(0, ev)
def rect(w):
    b = w["kCGWindowBounds"]
    return (int(b["X"]), int(b["Y"]), int(b["Width"]), int(b["Height"]))
mb = Quartz.CGDisplayBounds(Quartz.CGMainDisplayID())
mx, my = int(mb.origin.x), int(mb.origin.y)
mw, mh = int(mb.size.width), int(mb.size.height)
wins = Quartz.CGWindowListCopyWindowInfo(
    Quartz.kCGWindowListOptionOnScreenOnly | Quartz.kCGWindowListExcludeDesktopElements,
    Quartz.kCGNullWindowID) or []
rects = [rect(w) for w in wins if int(w.get("kCGWindowLayer", 99)) == 0]
def free(px, py):
    if py < my + 60 or py > my + mh - 150 or px < mx + 30 or px > mx + mw - 30:
        return False  # 让开菜单栏(刘海屏约37px,取60)/Dock/屏幕边缘
    return not any(x - 4 <= px <= x + w2 + 4 and y - 4 <= py <= y + h2 + 4
                   for x, y, w2, h2 in rects)
pt = None
for gy in range(8):
    for gx in range(10):
        cand = (mx + int(mw * (gx + 0.5) / 10), my + 60 + int((mh - 220) * gy / 7))
        if free(*cand):
            pt = cand
            break
    if pt:
        break
if pt is None:
    print(json.dumps({"skip": True})); sys.exit(0)
front0 = NSWorkspace.sharedWorkspace().frontmostApplication()
name0 = front0.localizedName() if front0 else ""
p = Quartz.CGPointMake(pt[0], pt[1])
post(Quartz.CGEventCreateMouseEvent(src, 5, p, 0)); time.sleep(0.08)
post(Quartz.CGEventCreateMouseEvent(src, 1, p, 0)); time.sleep(0.06)
post(Quartz.CGEventCreateMouseEvent(src, 2, p, 0)); time.sleep(0.6)
front1 = NSWorkspace.sharedWorkspace().frontmostApplication()
name1 = front1.localizedName() if front1 else ""
print(json.dumps({"pt": list(pt), "before": name0, "after": name1}, ensure_ascii=False))
PYEOF
)
if printf '%s' "$d3_json" | grep -q '"skip"'; then
  D3=skip; echo "  · D3 真实点击:SKIP(主屏被占满,找不到桌面空白点)"
else
  d3b=$(printf '%s' "$d3_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["before"])' 2>/dev/null)
  d3a=$(printf '%s' "$d3_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["after"])' 2>/dev/null)
  if [ "$d3a" = "访达" ] || [ "$d3a" = "Finder" ]; then
    if [ "$d3b" = "$d3a" ]; then
      D3=green; echo "  · D3 真实点击:GREEN —— 已执行(点击前就在访达,前台切换判据不可分),坐标 $d3_json"
    else
      D3=green; echo "  · D3 真实点击:GREEN —— 效果铁证:前台 $d3b → 访达"
    fi
  else
    D3=red; echo "  · D3 真实点击:RED —— 点击后前台未切到访达($d3_json),事件链路可疑"
  fi
fi

# D4 真实拖动探针:标题栏真拖 60px(Bounds 差值=拖动铁证);还原用 AXPosition 写回(确定性,顺手验 AX 写坐标)
D4=skip
d4_json=$(uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa --with pyobjc-framework-ApplicationServices python3 - <<'PYEOF' 2>/dev/null
import json, time, sys
import Quartz
import ApplicationServices as AS
FIELD = getattr(Quartz, "kCGEventSourceUserData", 41)
MAGIC = 0x6D6163746C
src = Quartz.CGEventSourceCreate(-1)
def post(ev):
    Quartz.CGEventSetIntegerValueField(ev, FIELD, MAGIC)
    Quartz.CGEventPost(0, ev)
def rect(w):
    b = w["kCGWindowBounds"]
    return (int(b["X"]), int(b["Y"]), int(b["Width"]), int(b["Height"]))
wins = Quartz.CGWindowListCopyWindowInfo(
    Quartz.kCGWindowListOptionOnScreenOnly | Quartz.kCGWindowListExcludeDesktopElements,
    Quartz.kCGNullWindowID) or []
cands = [w for w in wins if int(w.get("kCGWindowLayer", 99)) == 0]
PREF = ["访达", "Finder", "备忘录", "Notes", "文本编辑", "TextEdit"]
pick = None
for pref in PREF:
    hit = [w for w in cands if w.get("kCGWindowOwnerName") == pref
           and rect(w)[2] > 300 and rect(w)[3] > 200]
    if hit:
        pick = hit[0]
        break
if pick is None:
    fit = [w for w in sorted(cands, key=lambda w: -rect(w)[2] * rect(w)[3])
           if 300 < rect(w)[2] < 2000 and rect(w)[3] > 200]
    pick = fit[0] if fit else None
if pick is None:
    print(json.dumps({"skip": True})); sys.exit(0)
wid = pick["kCGWindowNumber"]
owner = pick.get("kCGWindowOwnerName", "")
pid = int(pick.get("kCGWindowOwnerPID", 0))
def bounds_now():
    ws = Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionAll,
                                           Quartz.kCGNullWindowID) or []
    for w in ws:
        if w["kCGWindowNumber"] == wid:
            return rect(w)
    return None
b0 = bounds_now()
if not b0:
    print(json.dumps({"skip": True})); sys.exit(0)
x0, y0, w0, h0 = b0
# 找 AX 窗口元素(按位置+尺寸对上号),还原用
ax_app = AS.AXUIElementCreateApplication(pid)
err, axwins = AS.AXUIElementCopyAttributeValue(ax_app, AS.kAXWindowsAttribute, None)
axwin = None
if err == 0 and axwins:
    for aw in axwins:
        ep, es = AS.AXUIElementCopyAttributeValue(aw, AS.kAXPositionAttribute, None)[1], \
                 AS.AXUIElementCopyAttributeValue(aw, AS.kAXSizeAttribute, None)[1]
        if ep is None or es is None:
            continue
        _, pt = AS.AXValueGetValue(ep, AS.kAXValueCGPointType, None)
        _, sz = AS.AXValueGetValue(es, AS.kAXValueCGSizeType, None)
        if abs(int(pt.x) - x0) <= 2 and abs(int(pt.y) - y0) <= 2 \
                and abs(int(sz.width) - w0) <= 2 and abs(int(sz.height) - h0) <= 2:
            axwin = aw
            break
def drag(fx, fy, tx, ty):
    p = Quartz.CGPointMake(fx, fy)
    post(Quartz.CGEventCreateMouseEvent(src, 5, p, 0)); time.sleep(0.1)
    post(Quartz.CGEventCreateMouseEvent(src, 1, p, 0)); time.sleep(0.12)
    for i in range(1, 7):
        q = Quartz.CGPointMake(fx + (tx - fx) * i / 6, fy + (ty - fy) * i / 6)
        post(Quartz.CGEventCreateMouseEvent(src, 6, q, 0))  # LeftMouseDragged
        time.sleep(0.03)
    post(Quartz.CGEventCreateMouseEvent(src, 2, Quartz.CGPointMake(tx, ty), 0))
    time.sleep(0.45)
sx, sy = x0 + w0 // 2, y0 + 9  # 标题栏中点
drag(sx, sy, sx + 60, sy)
b1 = bounds_now()
moved = bool(b1) and abs(b1[0] - x0) >= 25
residual = -1
restored_by = ""
if moved:
    if axwin is not None:
        okset = AS.AXUIElementSetAttributeValue(
            axwin, AS.kAXPositionAttribute,
            AS.AXValueCreate(AS.kAXValueCGPointType, (float(x0), float(y0))))
        time.sleep(0.4)
        b2 = bounds_now() or (x0, y0, w0, h0)
        restored_by = "AXPosition" if okset == 0 else f"AX_err{okset}"
    else:
        restored_by = "no_axwin"
        cx, cy = b1[0], b1[1]
        drag(cx + w0 // 2, cy + 9, cx + (x0 - cx), cy)
        b2 = bounds_now() or (x0, y0, w0, h0)
    residual = abs(b2[0] - x0) + abs(b2[1] - y0)
print(json.dumps({"owner": owner, "wid": wid, "moved": moved,
                  "restored_by": restored_by, "residual": residual,
                  "was": [x0, y0]}, ensure_ascii=False))
PYEOF
)
if printf '%s' "$d4_json" | grep -q '"skip"'; then
  echo "  · D4 真实拖动:SKIP(没有可拖窗口)"
else
  d4m=$(printf '%s' "$d4_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["moved"])' 2>/dev/null)
  d4r=$(printf '%s' "$d4_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["residual"])' 2>/dev/null)
  d4o=$(printf '%s' "$d4_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["owner"])' 2>/dev/null)
  d4w=$(printf '%s' "$d4_json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["restored_by"])' 2>/dev/null)
  if [ "$d4m" = "True" ] && [ "$d4r" != "-1" ] && [ "$d4r" -le 3 ] 2>/dev/null; then
    D4=green; echo "  · D4 真实拖动:GREEN —— $d4o 窗口真拖 60px(Bounds 证得),AXPosition 写回还原(残余 ${d4r}px)"
  else
    D4=red; echo "  · D4 真实拖动:RED —— 拖动或还原未验证($d4_json)"
  fi
fi

# ── verdict ────────────────────────────────────────────────
GO=1
[ "$A" = green ] && [ "$B" = green ] && [ "$C" = green ] && [ "$HAS_UV" = green ] || GO=0
FUNC=1
[ "$D1" = green ] || FUNC=0
[ "$D3" = green ] || [ "$D3" = skip ] || FUNC=0
[ "$D2" = green ] || [ "$D2" = skip ] || FUNC=0
[ "$D4" = green ] || [ "$D4" = skip ] || FUNC=0
FULLGO=0
[ $GO -eq 1 ] && [ $FUNC -eq 1 ] && FULLGO=1
if [ $FULLGO -eq 1 ]; then
  echo "════ verdict: FULL-GO ✔ 三检全绿 + 功能自检全绿,可跑 selftest 长链路 ════"
else
  echo "════ verdict: NO-GO ✘ 按上方修复指引处理后重跑(权限层/功能层都须绿) ════"
fi
echo "{\"preflight\":{\"A_ax_read\":\"$A\",\"B_event_post\":\"$B\",\"C_window_capture\":\"$C\",\"D1_fullscreen\":\"$D1\",\"D2_offscreen\":\"$D2\",\"D3_click\":\"$D3\",\"D4_drag\":\"$D4\",\"env_uv\":\"$HAS_UV\",\"verdict\":\"$([ $FULLGO -eq 1 ] && echo GO || echo NO-GO)\"}}"
exit $([ $FULLGO -eq 1 ] && echo 0 || echo 1)
