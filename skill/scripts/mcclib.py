#!/usr/bin/env python3
"""mcclib — icloud-macctl 脚本共享库:JSON 信封契约 + 运行区路径 + 坐标约定。

信封契约(stdout,机器可判):
    {"ok": true,  "cmd": "...", "data": {...}, "error": null}
    {"ok": false, "cmd": "...", "data": null|{...},
     "error": {"code": "...", "message": "...", "hint": "..."}}

人类阅读的过程说明一律走 stderr;stdout 只放信封。
坐标约定:除特别注明,一律 CG 全局坐标(原点=主显示器左上角,x 向右 y 向下;
其他显示器表现为负值)。
"""

import json
import re
import socket
import sys
import time
from pathlib import Path

SKILL_DIR = Path(__file__).resolve().parent      # scripts/ 所在处
RUN_DIR = Path.home() / "🤖AgentFileLocal" / "skillruns" / "icloud-macctl"
SHOTS_DIR = RUN_DIR / "shots"
SNAP_DIR = RUN_DIR / "snapshots"

# 多机共用本技能:落盘产物默认名一律带设备名,便于归档时一眼分清来源
DEVICE = re.sub(r"[^A-Za-z0-9._-]", "", socket.gethostname().split(".")[0]) or "mac"


def _emit(payload: dict) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def ok(cmd: str, data) -> None:
    _emit({"ok": True, "cmd": cmd, "data": data, "error": None})


def fail(cmd: str, code: str, message: str, hint: str | None = None,
         extra: dict | None = None) -> None:
    err: dict = {"code": code, "message": message}
    if hint:
        err["hint"] = hint
    if extra:
        err.update(extra)
    _emit({"ok": False, "cmd": cmd, "data": None, "error": err})


def die(cmd: str, code: str, message: str, hint: str | None = None,
        extra: dict | None = None) -> None:
    fail(cmd, code, message, hint, extra)
    sys.exit(1)


def note(msg: str) -> None:
    sys.stderr.write(msg + "\n")


def stamp() -> str:
    return time.strftime("%Y%m%d-%H%M%S")


def ensure_dirs() -> None:
    for d in (SHOTS_DIR, SNAP_DIR):
        d.mkdir(parents=True, exist_ok=True)
