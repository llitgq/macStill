#!/bin/bash
# 冒烟红绿灯(每片必跑):构建→架构守护→启动→机械检查→退出;绝不触发真锁
set -u
cd "$(dirname "$0")/.."
LOG="$HOME/Library/Logs/macStill/app.log"

fail() { echo "SMOKE-RED: $1"; exit 1; }

./build.sh > /tmp/macstill-build.log 2>&1 || { tail -20 /tmp/macstill-build.log; fail "构建失败"; }
echo "[1/5] 构建绿灯"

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
G2="$("$PWD/dist/macstill" lock --mode dim 2>&1)"
echo "$G2" | grep -q 'password-required' || fail "无密码 lock 应报 password-required: $G2"
"$PWD/dist/macstill" config set unlock-word mac >/dev/null
G3="$("$PWD/dist/macstill" config get unlock-word 2>&1)"
echo "$G3" | grep -q '"value":"mac"' || fail "config unlock-word 回读失败: $G3"
"$PWD/dist/macstill" config set password-required off >/dev/null
echo "$("$PWD/dist/macstill" config get password-required 2>&1)" | grep -q '"value":false' || fail "password-required off 回读失败"
"$PWD/dist/macstill" config set password-required on >/dev/null
echo "$("$PWD/dist/macstill" config get password-required 2>&1)" | grep -q '"value":true' || fail "password-required on 回读失败"
printf 'smoke-stand' | "$PWD/dist/macstill" config set standing-password --password-stdin >/dev/null
echo "$("$PWD/dist/macstill" config get standing-password 2>&1)" | grep -q '"value":true' || fail "常驻密码设置失败"
"$PWD/dist/macstill" config clear standing-password >/dev/null
echo "$("$PWD/dist/macstill" config get standing-password 2>&1)" | grep -q '"value":false' || fail "常驻密码清除失败"
"$PWD/dist/macstill" config set escape-click-button left >/dev/null
echo "$("$PWD/dist/macstill" config get escape-click 2>&1)" | grep -q '"button":"left"' || fail "escape-click-button 回读失败"
"$PWD/dist/macstill" config set escape-click-button right >/dev/null
"$PWD/dist/macstill" config set lock-message smoke测试文字 >/dev/null
echo "$("$PWD/dist/macstill" config get lock-message 2>&1)" | grep -q '"value":"smoke测试文字"' || fail "lock-message 回读失败"
"$PWD/dist/macstill" config set lock-message "" >/dev/null
echo "$("$PWD/dist/macstill" config get lock-message 2>&1)" | grep -q '"value":""' || fail "lock-message 清空失败"
GP="$("$PWD/dist/macstill" peek 2>&1)"
echo "$GP" | grep -q 'not-locked' || fail "未锁时 peek 应报 not-locked: $GP"
"$PWD/dist/macstill" selftest --what tapdisable >/dev/null
sleep 4
tail -30 "$LOG" 2>/dev/null | grep -q "心跳:tap 已重新启用" || fail "心跳重挂未生效(见日志)"
echo "[4/5] IPC+CLI+锁链守卫+自愈绿灯(永不真锁)"

pkill -TERM -x macStill 2>/dev/null
sleep 1
pgrep -x macStill >/dev/null && fail "退出失败(残留进程)"
echo "[5/5] 退出干净"
echo "SMOKE-GREEN"
