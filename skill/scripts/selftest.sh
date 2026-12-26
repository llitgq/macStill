#!/bin/bash
# selftest — icloud-macctl 沙箱闭环自测(机器判分)
# 链路:文本编辑(TextEdit)开新文档 → ax_tree 快照 → act click 落焦
#       → act type 注入中文+英文 → AX 独立通道读回比对 → STALE_REF 防呆实测 → 环境还原
# 前置:先跑 preflight.sh,verdict=GO 才值得进本链路(权限/功能半通会白跑)
# 退出码:0=全绿,1=任一环节失败;末行 SELFTEST {...} 机器可判
set -uo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
RUN="$HOME/🤖AgentFileLocal/skillruns/icloud-macctl"
mkdir -p "$RUN/tmp"
export SKILL_SCRIPTS="$DIR"
UQ="uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa --with pyobjc-framework-ApplicationServices python3"
fail=0
step() { echo "── $1 ──"; }
die() { echo "SELFTEST {\"verdict\":\"NO\",\"failed_at\":\"$1\"}"; exit 1; }

marker="$(date +%H%M%S)macctl自检中文OK"

# 0. TextEdit 环境记录与开新文档
step "0 开沙箱(TextEdit 新文档)"
te_running=$(osascript -e 'if application "TextEdit" is running then return "yes" else return "no"' 2>/dev/null || echo no)
osascript -e 'tell application "TextEdit" to activate' \
          -e 'tell application "TextEdit" to make new document with properties {text:""}' >/dev/null 2>&1 \
  || die "TextEdit_open"
sleep 1.0

# 1. 快照找文本区
step "1 ax_tree 快照"
snap_out=$($UQ "$DIR/ax_tree.py" --app TextEdit 2>/dev/null) || die "ax_tree"
snap_id=$(printf '%s' "$snap_out" | python3 -c 'import sys,json;print(json.load(sys.stdin)["data"]["snapshot_id"])' 2>/dev/null) || die "ax_tree_parse"
ta_ref=$(printf '%s' "$snap_out" | python3 -c '
import sys, json
d = json.load(sys.stdin)["data"]
ta = [r for r, e in d["elements"].items() if e["role"] == "AXTextArea"]
print(ta[0] if ta else "")' 2>/dev/null) || true
[ -n "$ta_ref" ] || die "no_textarea"
printf '%s' "$snap_out" | python3 -c '
import json, sys
d = json.load(sys.stdin)
json.dump(d["data"], open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)' \
  "$RUN/tmp/selftest_snap.json" || die "snap_save"
echo "   snapshot=$snap_id 文本区=$ta_ref"

# 2. click 落焦
step "2 act click(落焦)"
$UQ "$DIR/act.py" --snapshot "$snap_id" --ref "$ta_ref" click >/dev/null 2>&1 || die "click"
sleep 0.5

# 3. type 注入中文+英文+数字
step "3 act type(私有源 Unicode 注入)"
$UQ "$DIR/act.py" --snapshot "$snap_id" --ref "$ta_ref" type --text "$marker abc123" >/dev/null 2>&1 || die "type"
sleep 0.6

# 4. AX 读回比对(不经 CGEvent,独立通道)
step "4 AX 读回比对"
readback=$($UQ - "$RUN/tmp/selftest_snap.json" "$ta_ref" <<'PYEOF' 2>/dev/null
import json, sys, os
sys.path.insert(0, os.environ["SKILL_SCRIPTS"])
import ApplicationServices as AS
from ax_tree import ax_str
snap = json.load(open(sys.argv[1], encoding="utf-8"))
rec = snap["elements"][sys.argv[2]]
el = AS.AXUIElementCreateApplication(snap["app"]["pid"])
for st in rec["path"]:
    err, kids = AS.AXUIElementCopyAttributeValue(el, st["a"], None)
    if err != 0 or not kids or st["i"] >= len(kids):
        print("STALE"); sys.exit(0)
    el = kids[st["i"]]
print(ax_str(el, AS.kAXValueAttribute))
PYEOF
) || die "readback_run"
echo "   读到: $readback"
case "$readback" in
  *"$marker"*) echo "   ✔ 注入内容经 AX 独立通道读回一致" ;;
  STALE) die "readback_stale" ;;
  *) fail=1; echo "   ✘ 读回不一致(期望含: $marker)" ;;
esac

# 5. STALE_REF 防呆实测:结构性变化(全关文档,AXTextArea 消失)旧 ref 必须被拒。
#    注:同形替换(关一个开一个一模一样的空文档)在路径级防呆下不可分,那道防线是 --verify 读回。
step "5 STALE_REF 防呆(结构变化)"
osascript -e 'tell application "TextEdit" to close every document saving no' >/dev/null 2>&1
sleep 0.8
stale_out=$($UQ "$DIR/act.py" --snapshot "$snap_id" --ref "$ta_ref" click 2>/dev/null || true)
case "$stale_out" in
  *'"ok": false'*) echo "   ✔ 旧 ref 被拒:$stale_out" ;;
  "") die "stale_probe_run" ;;
  *) fail=1; echo "   ✘ 旧 ref 未被拒(stale_out=$stale_out)" ;;
esac

# 6. 环境还原
step "6 还原"
osascript -e 'tell application "TextEdit" to close every document saving no' >/dev/null 2>&1
if [ "$te_running" = "no" ]; then
  osascript -e 'tell application "TextEdit" to quit' >/dev/null 2>&1
  echo "   TextEdit 本未运行,已退出"
else
  echo "   TextEdit 原本在跑,文档已无保存关闭"
fi

[ $fail -eq 0 ] && echo "SELFTEST {\"verdict\":\"GO\",\"snapshot\":\"$snap_id\",\"marker\":\"$marker\"}" && exit 0
echo "SELFTEST {\"verdict\":\"NO\",\"snapshot\":\"$snap_id\"}"
exit 1
