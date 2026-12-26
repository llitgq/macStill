#!/usr/bin/env python3
"""vision_ocr — macOS Vision 本地 OCR(继承自 control-mac 实战版,信封化)。

用法:
    uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa \
        --with pyobjc-framework-Vision python3 "$(dirname "$0")/vision_ocr.py" \
        --image <图片路径> [--word 关键词]

data 返回:words[](像素坐标,bottom-left 归一化框已翻转为 top-left)与 center。
注意:此处坐标是图片像素坐标;配合 window_shot 的 to_global 才是屏幕全局坐标。
"""

import argparse
import sys
import Vision
from Foundation import NSURL
import mcclib

CMD = "ocr"


def main() -> None:
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--image", required=True)
    ap.add_argument("--word")
    args = ap.parse_args()

    url = NSURL.fileURLWithPath_(args.image)
    handler = Vision.VNImageRequestHandler.alloc().initWithURL_options_(url, None)
    req = Vision.VNRecognizeTextRequest.alloc().init()
    req.setRecognitionLanguages_(["zh-Hans", "en-US"])
    req.setRecognitionLevel_(Vision.VNRequestTextRecognitionLevelAccurate)
    req.setUsesLanguageCorrection_(True)
    ok, err = handler.performRequests_error_([req], None)
    if not ok:
        mcclib.die(CMD, "OCR_FAILED", f"Vision 请求失败:{err}")

    img_w = None
    img_h = None
    words = []
    for obs in req.results() or []:
        cand = obs.topCandidates_(1)[0]
        text_val = cand.string
        if callable(text_val):  # pyobjc 3.x: string/confidence 均为方法
            text_val = text_val()
        text = str(text_val)
        if args.word and args.word.lower() not in text.lower():
            continue
        conf = cand.confidence
        if callable(conf):  # pyobjc 3.x: 部分属性以方法形式暴露
            conf = conf()
        b = obs.boundingBox()  # 归一化,原点在左下
        x, y, w, h = b.origin.x, b.origin.y, b.size.width, b.size.height
        # 先用比例,循环外再统一乘尺寸
        words.append({"text": text, "ratio": [x, y, w, h],
                      "confidence": float(conf)})
    # 读图片真实像素尺寸(用 Vision 无直接尺寸,借 boundingBox 反推不可靠,改用 sips)
    import subprocess
    r = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", args.image],
                       capture_output=True, text=True)
    for line in r.stdout.splitlines():
        if "pixelWidth" in line:
            img_w = int(line.rsplit(":", 1)[1])
        elif "pixelHeight" in line:
            img_h = int(line.rsplit(":", 1)[1])
    if not img_w or not img_h:
        mcclib.die(CMD, "SIPS_FAILED", f"无法读取像素尺寸:{r.stderr.strip()}")

    out = []
    for wd in words:
        rx, ry, rw, rh = wd.pop("ratio")
        px, py = rx * img_w, (1.0 - ry - rh) * img_h
        pw, ph = rw * img_w, rh * img_h
        wd["box"] = [round(px), round(py), round(pw), round(ph)]
        wd["center"] = [round(px + pw / 2), round(py + ph / 2)]
        out.append(wd)

    mcclib.ok(CMD, {
        "path": args.image,
        "image": {"w": img_w, "h": img_h},
        "words": out,
        "count": len(out),
        "filter": args.word,
    })


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001 —— 信封化兜底
        mcclib.die(CMD, "OCR_FAILED", str(e))
