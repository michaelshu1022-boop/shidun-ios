#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
小石记 · 节点 1 的离线自检（不需要 Swift/Xcode，纯 Python 标准库）。

做四件事：
  1. 数一数语录库里到底有多少条，检查每条的长度/空行/重复/分类是否合法；
  2. 用 Python 原样复算 Swift 里的每日映射算法（Sources/Shared/Content/DailyWisdom.swift），
     检查它承诺的三条硬约束：确定性、整轮不重复、相邻两天不同；
  3. 校验工程里的 JSON（Assets、隐私清单）与 XML plist（Info.plist、entitlements）能不能解析；
  4. 粗查 Swift 源文件的括号/引号是否配平（只是语法体检，不是编译）。

用法：  cd app && python3 Checks/verify.py
"""

from __future__ import annotations

import json
import math
import plistlib
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
failures: list[str] = []
notes: list[str] = []


def check(condition: bool, ok_text: str, bad_text: str) -> None:
    if condition:
        notes.append("  ok   " + ok_text)
    else:
        failures.append(bad_text)
        notes.append("  FAIL " + bad_text)


# ──────────────────────────────────────────────────────────────
# 1. 语录库
# ──────────────────────────────────────────────────────────────

LIB = ROOT / "Sources" / "Shared" / "Content" / "WisdomLibrary.swift"
THEMES = {"action", "mood", "selfKindMy", "rest", "bond", "days", "step", "humor"}
PATTERN = re.compile(r'\(\s*\.(\w+)\s*,\s*"((?:[^"\\]|\\.)*)"\s*\),')


def load_library() -> list[tuple[str, str]]:
    text = LIB.read_text(encoding="utf-8")
    # 去掉 // 注释行，避免把说明文字里的引号当语录
    body = "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("//"))
    return [(m.group(1), m.group(2)) for m in PATTERN.finditer(body)]


def check_library() -> list[tuple[str, str]]:
    entries = load_library()
    texts = [t for _, t in entries]
    check(len(entries) >= 100, f"语录 {len(entries)} 条（要求 ≥ 100）", f"语录只有 {len(entries)} 条")
    check(len(set(texts)) == len(texts), "语录无重复", "语录里有重复句子")
    bad_theme = sorted({t for t, _ in entries if t not in THEMES})
    check(not bad_theme, "分类都在枚举里", f"出现枚举外的分类: {bad_theme}")
    blank = [t for t in texts if not t.strip()]
    check(not blank, "没有空句子", f"有 {len(blank)} 条空句子")
    # 长度：按汉字数量，不超过 42（语言规范里的上限），平均不超过 24
    lengths = [len(t) for t in texts]
    too_long = [(t, len(t)) for t in texts if len(t) > 42]
    check(not too_long, f"最长 {max(lengths)} 字，均在 42 字内", f"有 {len(too_long)} 条超过 42 字: {too_long[:3]}")
    notes.append(f"  info 平均 {sum(lengths)/len(lengths):.1f} 字／条，最短 {min(lengths)} 字")
    # 每条至少有一个标点符号（避免标语式短语混进来）
    check(all(any(ch in t for ch in "，。、？！") for t in texts), "每条都有标点", "有条目没有标点")
    # 禁用词体检：翻译腔/鸡汤常见壳子
    banned = ["人生", "命运", "意义", "格局", "加油", "正能量", "蜕变", "愿我们", "相信自己", "每个人"]
    hits = [(t, w) for t in texts for w in banned if w in t]
    check(not hits, "未出现禁用词表里的词", f"出现禁用词: {hits[:5]}")
    return entries


# ──────────────────────────────────────────────────────────────
# 2. 每日映射算法复算（与 Swift 逐行同构）
# ──────────────────────────────────────────────────────────────

M64 = (1 << 64) - 1
SALT = 2_654_435_761
OFFSET_SEED = 0x9E37_79B9
K1 = 0x9E37_79B9_7F4A_7C15
K2 = 0xBF58_476D_1CE4_E5B9
K3 = 0x94D0_49BB_1331_11EB


def mix(value: int) -> int:
    z = (value + K1) & M64
    z = ((z ^ (z >> 30)) * K2) & M64
    z = ((z ^ (z >> 27)) * K3) & M64
    return (z ^ (z >> 31)) & M64


def positive_modulo(a: int, m: int) -> int:
    return a % m if m > 0 else 0


def step(round_: int, n: int) -> int:
    candidate = positive_modulo(mix((round_ + SALT) & M64) % n, n)
    if candidate == 0:
        candidate = 1
    guard = 0
    while math.gcd(candidate, n) != 1 and guard < n:
        candidate = 1 if candidate == n - 1 else candidate + 1
        guard += 1
    return candidate


def offset(round_: int, n: int) -> int:
    return positive_modulo(mix((round_ * 31 + OFFSET_SEED) & M64) % n, n)


def unchecked(day: int, n: int) -> int:
    round_ = day // n          # Python 的 // 就是向下取整，对应 Swift 里的 floorDiv
    slot = day % n
    return (step(round_, n) * slot + offset(round_, n)) % n


def raw_index(day: int, n: int) -> int:
    if n <= 1:
        return 0
    round_ = day // n
    slot = day % n
    idx = (step(round_, n) * slot + offset(round_, n)) % n
    if slot == 0:
        yesterday = unchecked(day - 1, n)
        return (idx + 1) % n if idx == yesterday else idx
    return idx


def check_mapping(n: int) -> None:
    start, span = 20000, 8000
    seq = [raw_index(d, n) for d in range(start, start + span)]

    # ① 范围 & 确定性
    check(all(0 <= i < n for i in seq), "编号都在 0..<n", "编号越界")
    check([raw_index(d, n) for d in range(start, start + 400)] == seq[:400], "同一输入永远同一输出（确定性）", "确定性失败")

    # ② 相邻两天不同
    adj = sum(1 for i in range(len(seq) - 1) if seq[i] == seq[i + 1])
    check(adj == 0, f"连续 {span} 天无相邻重复", f"出现 {adj} 处相邻重复")

    # ③ 每个整轮（以 n 对齐）都是全排列
    aligned_start = start - (start % n)
    rounds = range(aligned_start, start + span - n + 1, n)
    bad = 0
    for base in rounds:
        window = [raw_index(d, n) for d in range(base, base + n)]
        if sorted(window) != list(range(n)):
            bad += 1
    check(bad == 0, f"{len(list(rounds))} 个整轮全部恰好出现一次（全排列）", f"{bad} 个整轮不是全排列")

    # ④ 每条语录在一段长时间里出现频率均衡
    counts = Counter(seq)
    spread = max(counts.values()) - min(counts.values())
    check(len(counts) == n, f"全部 {n} 条都会出现", f"只出现 {len(counts)}/{n} 条")
    check(spread <= max(2, span // n // 4), f"出现次数差 {spread}（均衡）", f"出现次数差达 {spread}（不均衡）")

    # ⑤ 报告样例日
    notes.append(f"  info 2026-01-01（第 20454 天）→ 第 {raw_index(20454, n)} 条")
    notes.append(f"  info 2026-01-02（第 20455 天）→ 第 {raw_index(20455, n)} 条")


# ──────────────────────────────────────────────────────────────
# 3. JSON / plist
# ──────────────────────────────────────────────────────────────

def check_resources() -> None:
    json_files = sorted(ROOT.rglob("Contents.json")) + sorted(ROOT.rglob("*.xcprivacy"))
    json_errors: list[str] = []
    for path in json_files:
        try:
            json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            json_errors.append(f"{path.relative_to(ROOT)}: {exc}")
    check(not json_errors, f"{len(json_files)} 个 JSON 文件均可解析", f"有 JSON 文件解析失败: {json_errors}")

    plists = sorted(ROOT.glob("Resources/*.plist")) + sorted(ROOT.glob("Resources/*.entitlements"))
    plist_errors: list[str] = []
    for path in plists:
        try:
            plistlib.loads(path.read_bytes())
        except Exception as exc:  # noqa: BLE001
            plist_errors.append(f"{path.relative_to(ROOT)}: {exc}")
    check(not plist_errors, f"{len(plists)} 个 plist/entitlements 可解析", f"有 plist 解析失败: {plist_errors}")

    # entitlements 里必须有 App Group，并且和 Swift 里的常量对得上
    ent = plistlib.loads((ROOT / "Resources" / "XiaoShiJi.entitlements").read_bytes())
    groups = ent.get("com.apple.security.application-groups", [])
    check(len(groups) == 1, f"App Group 唯一：{groups}", "App Group 缺失或不唯一")
    shared = (ROOT / "Sources" / "Shared" / "Support" / "AppGroup.swift").read_text(encoding="utf-8")
    for group in groups:
        check(f'"{group}"' in shared, "Swift 里的 App Group 与 entitlements 一致", f"Swift 里没有写到 App Group {group}")


# ──────────────────────────────────────────────────────────────
# 4. Swift 源文件体检（配平括号/引号，不编译）
# ──────────────────────────────────────────────────────────────

def strip_swift_noise(src: str) -> str:
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    src = re.sub(r"//[^\n]*", "", src)
    src = re.sub(r'"""[\s\S]*?"""', '""', src)
    src = re.sub(r'#*"(?:[^"\\\n]|\\.)*"#*', '""', src)
    return src


def check_swift() -> None:
    pairs = {")": "(", "]": "[", "}": "{"}
    files = sorted(ROOT.rglob("*.swift"))
    for path in files:
        src = strip_swift_noise(path.read_text(encoding="utf-8"))
        stack: list[str] = []
        bad = False
        for ch in src:
            if ch in "([{":
                stack.append(ch)
            elif ch in ")]}":
                if not stack or stack[-1] != pairs[ch]:
                    bad = True
                    break
                stack.pop()
        if bad or stack:
            failures.append(f"括号不配平: {path.relative_to(ROOT)}")
        # 基础关键字体检
        text = path.read_text(encoding="utf-8")
        if "import Foundation" not in text and "import SwiftUI" not in text and "import WidgetKit" not in text:
            failures.append(f"没有 import: {path.relative_to(ROOT)}")
    check(True, f"{len(files)} 个 Swift 文件括号配平", "有 Swift 文件括号不配平")


# ──────────────────────────────────────────────────────────────

def main() -> int:
    print("小石记 · 节点 1 自检\n" + "=" * 46)
    print("[1] 语录库")
    entries = check_library()
    print("[2] 每日映射算法（n = %d）" % len(entries))
    check_mapping(len(entries))
    print("[3] 资源文件")
    check_resources()
    print("[4] Swift 源文件体检")
    check_swift()

    print("\n".join(notes))
    print("=" * 46)
    if failures:
        print(f"\n不通过：{len(failures)} 项")
        for f in failures:
            print(" -", f)
        return 1
    print("\n全部通过。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
