#!/bin/bash
# 冒烟红绿灯(每片必跑):构建→架构守护→启动→机械检查→退出;绝不触发真锁;守卫测完还原用户配置,绝不篡改用户状态
set -u
cd "$(dirname "$0")/.."
LOG="$HOME/Library/Logs/macStill/app.log"

fail() { echo "SMOKE-RED: $1"; exit 1; }

./build.sh > /tmp/macstill-build.log 2>&1 || { tail -20 /tmp/macstill-build.log; fail "构建失败"; }
ls dist/macStill.app/Contents/Resources/assets/splash.gif dist/macStill.app/Contents/Resources/assets/logo.png dist/macStill.app/Contents/Resources/assets/support-wechat.png >/dev/null 2>&1 || fail "启动页/关于页素材未进 Bundle"
echo "[1/5] 构建绿灯(含素材进包)"

if [ "$(find Sources -name '*.swift' | wc -l | tr -d ' ')" -gt 8 ]; then
  ./scripts/check_deps.sh > /dev/null || fail "架构守护红灯(跑 scripts/check_deps.sh 看详情)"
fi
echo "[2/5] 架构守护绿灯"

pkill -x macStill 2>/dev/null && sleep 1
rm -f "$LOG"
open "$PWD/dist/macStill.app" || fail "open 拉起失败(走 LaunchServices,兼容无 Aqua 引导的 shell)"
sleep 3
pgrep -x macStill >/dev/null || fail "进程未存活"
echo "[3/5] 进程存活"

tail -50 "$LOG" 2>/dev/null | grep -q "IPC listening" || fail "IPC 未监听"
tail -50 "$LOG" 2>/dev/null | grep -q "tap mounted\|授权等待中\|tap 挂载失败" || fail "日志无 tap 状态行"
OUT="$("$PWD/dist/macstill" status 2>&1)"
echo "$OUT" | grep -q '"ok" : true\|"ok":true' || fail "CLI status 失败: $OUT"
G1="$("$PWD/dist/macstill" unlock 2>&1)"
echo "$G1" | grep -q 'not-locked' || fail "未锁时 unlock 应报 not-locked: $G1"
G2="$("$PWD/dist/macstill" lock --mode fakemode 2>&1)"
# 守卫用无效 mode 保证永不真锁:无凭据时报 password-required/bad-mode;若已设常驻密码,空密码会过密码关(新特性)但仍在 mode 关被拒
echo "$G2" | grep -q 'password-required\|bad-mode' || fail "无凭据 lock 守卫异常(可能真锁风险): $G2"
# ---- 守卫前快照用户配置,测完经 IPC 还原(2026-12-26 修:旧守卫停在测试值,每次冒烟顶掉用户开关/默认样式,清空常驻密码哈希) ----
cfg="$HOME/Library/Application Support/macStill/config.json"
SNAP=$(python3 - "$cfg" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
b=lambda k,x=False: "true" if d.get(k,x) else "false"
print("\t".join([b("passwordRequired"),b("badgeEnabled"),b("unlockWordEnabled"),
    b("defaultModeEnabled"),b("hotkeyEnabled"),b("standingPassword"),
    d.get("escapeClickButton","right"),str(d.get("escapeKeyCount",3)),str(d.get("escapeClickCount",3)),
    d.get("lockMessage","勿动 · 机器锁定中"),
    d.get("defaultMode","normal")]))
PY
)
IFS=$'\t' read -r PR0 BW0 UWE0 DME0 HK0 SP0 ECB0 EKC0 ECC0 LM0 DM0 <<<"$SNAP"
OWU=$("$PWD/dist/macstill" config get unlock-word 2>/dev/null | grep -o '"value":"[^"]*"' | cut -d'"' -f4)
[ -n "$OWU" ] || OWU=mac

"$PWD/dist/macstill" config set unlock-word mac >/dev/null
G3="$("$PWD/dist/macstill" config get unlock-word 2>&1)"
echo "$G3" | grep -q '"value":"mac"' || fail "config unlock-word 回读失败: $G3"
"$PWD/dist/macstill" config set password-required off >/dev/null
echo "$("$PWD/dist/macstill" config get password-required 2>&1)" | grep -q '"value":false' || fail "password-required off 回读失败"
"$PWD/dist/macstill" config set password-required on >/dev/null
echo "$("$PWD/dist/macstill" config get password-required 2>&1)" | grep -q '"value":true' || fail "password-required on 回读失败"
if [ "$SP0" = "true" ]; then
  echo "    (常驻密码已设置:跳过设/清测试,防抹掉用户哈希)"
else
  printf 'smoke-stand' | "$PWD/dist/macstill" config set standing-password --password-stdin >/dev/null
  echo "$("$PWD/dist/macstill" config get standing-password 2>&1)" | grep -q '"value":true' || fail "常驻密码设置失败"
  "$PWD/dist/macstill" config clear standing-password >/dev/null
  echo "$("$PWD/dist/macstill" config get standing-password 2>&1)" | grep -q '"value":false' || fail "常驻密码清除失败"
fi
"$PWD/dist/macstill" config set escape-click-button left >/dev/null
echo "$("$PWD/dist/macstill" config get escape-click 2>&1)" | grep -q '"button":"left"' || fail "escape-click-button 回读失败"
"$PWD/dist/macstill" config set escape-click-button right >/dev/null
"$PWD/dist/macstill" config set escape-key-count 5 >/dev/null
echo "$("$PWD/dist/macstill" config get escape-key-count 2>&1)" | grep -q '"value":5' || fail "escape-key-count 回读失败"
"$PWD/dist/macstill" config set escape-click-count 5 >/dev/null
echo "$("$PWD/dist/macstill" config get escape-click-count 2>&1)" | grep -q '"value":5' || fail "escape-click-count 回读失败"
"$PWD/dist/macstill" config set lock-message smoke测试文字 >/dev/null
echo "$("$PWD/dist/macstill" config get lock-message 2>&1)" | grep -q '"value":"smoke测试文字"' || fail "lock-message 回读失败"
"$PWD/dist/macstill" config set lock-message "" >/dev/null
echo "$("$PWD/dist/macstill" config get lock-message 2>&1)" | grep -q '"value":""' || fail "lock-message 清空失败"
"$PWD/dist/macstill" config set lock-message "勿动 · 机器锁定中" >/dev/null
echo "$("$PWD/dist/macstill" config get lock-message 2>&1)" | grep -q '"value":"勿动 · 机器锁定中"' || fail "lock-message 默认文案还原失败"
"$PWD/dist/macstill" config set default-mode black >/dev/null
echo "$("$PWD/dist/macstill" config get default-mode 2>&1)" | grep -q '"value":"black"' || fail "default-mode 回读失败"
"$PWD/dist/macstill" config set default-mode dim >/dev/null
"$PWD/dist/macstill" config set badge off >/dev/null
echo "$("$PWD/dist/macstill" config get badge 2>&1)" | grep -q '"value":false' || fail "badge off 回读失败"
"$PWD/dist/macstill" config set badge on >/dev/null
echo "$("$PWD/dist/macstill" config get autostart 2>&1)" | grep -qE '"value":(true|false)' || fail "autostart 回读失败"
"$PWD/dist/macstill" config set unlock-word-enabled off >/dev/null
echo "$("$PWD/dist/macstill" config get unlock-word-enabled 2>&1)" | grep -q '"value":false' || fail "unlock-word-enabled off 回读失败"
"$PWD/dist/macstill" config set unlock-word-enabled on >/dev/null
"$PWD/dist/macstill" config set default-mode-enabled off >/dev/null
echo "$("$PWD/dist/macstill" config get default-mode-enabled 2>&1)" | grep -q '"value":false' || fail "default-mode-enabled off 回读失败"
"$PWD/dist/macstill" config set default-mode-enabled on >/dev/null
"$PWD/dist/macstill" config set hotkey off >/dev/null
echo "$("$PWD/dist/macstill" config get hotkey 2>&1)" | grep -q '"enabled":false' || fail "hotkey off 回读失败"
"$PWD/dist/macstill" config set hotkey on >/dev/null

# ---- 还原用户配置(布尔只认 on/off,做映射) ----
b2s() { [ "$1" = true ] && echo on || echo off; }
"$PWD/dist/macstill" config set password-required "$(b2s "$PR0")" >/dev/null
"$PWD/dist/macstill" config set badge "$(b2s "$BW0")" >/dev/null
"$PWD/dist/macstill" config set unlock-word-enabled "$(b2s "$UWE0")" >/dev/null
"$PWD/dist/macstill" config set default-mode-enabled "$(b2s "$DME0")" >/dev/null
"$PWD/dist/macstill" config set hotkey "$(b2s "$HK0")" >/dev/null
"$PWD/dist/macstill" config set escape-click-button "$ECB0" >/dev/null
"$PWD/dist/macstill" config set escape-key-count "$EKC0" >/dev/null
"$PWD/dist/macstill" config set escape-click-count "$ECC0" >/dev/null
"$PWD/dist/macstill" config set lock-message "$LM0" >/dev/null
"$PWD/dist/macstill" config set default-mode "$DM0" >/dev/null
"$PWD/dist/macstill" config set unlock-word "$OWU" >/dev/null
GP="$("$PWD/dist/macstill" peek 2>&1)"
echo "$GP" | grep -q 'not-locked' || fail "未锁时 peek 应报 not-locked: $GP"
"$PWD/dist/macstill" selftest --what tapdisable >/dev/null
sleep 4
tail -30 "$LOG" 2>/dev/null | grep -q "心跳:tap 已重新启用" || fail "心跳重挂未生效(见日志)"
# ---- M6 闸门:启动页启停日志(3s 进度条+2s 停留,此刻必已走完)+ GitHubSweeper 缓存联编 ----
grep -q "启动页:开始播放" "$LOG" || fail "启动页未启动(无日志行)"
grep -q "启动页:动画走完已收尾" "$LOG" || fail "启动页动画未走完收尾"
SWEEP_JSON="$HOME/Library/Application Support/GitHubSweeper/llitgq/projects.json"
if [ -f "$SWEEP_JSON" ]; then
  python3 -c "import json,sys; d=json.load(open(sys.argv[1])); assert isinstance(d.get('projects'), list)" "$SWEEP_JSON" || fail "GitHubSweeper 缓存损坏"
else
  echo "    (GitHubSweeper 缓存不存在:首扫后台进行中,跳过缓存检查)"
fi
echo "[4/5] IPC+CLI+锁链守卫+自愈+启动页绿灯(永不真锁)"

pkill -TERM -x macStill 2>/dev/null
sleep 1
pgrep -x macStill >/dev/null && fail "退出失败(残留进程)"
echo "[5/5] 退出干净"
echo "SMOKE-GREEN"
