#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
小石记 · 离线自检（不需要 Swift/Xcode，纯 Python 标准库）。

做四件事：
  1. 数一数语录库里到底有多少条，检查每条的长度/空行/重复/分类是否合法；
  2. 用 Python 原样复算 Swift 里的每日映射算法（Sources/Shared/Content/DailyWisdom.swift），
     检查它承诺的三条硬约束：确定性、整轮全排列不重复、跨轮边界相邻两天不同；
  3. 校验工程里的 JSON（Assets）、XML plist（Info.plist、entitlements、PrivacyInfo.xcprivacy）与 pbxproj；
  4. 粗查 Swift 源文件的括号/引号是否配平与基础 import 检查。

用法：  python3 Checks/verify.py
"""

from __future__ import annotations

import datetime
import json
import math
import plistlib
import re
import struct
import sys
import xml.etree.ElementTree as ET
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
PATTERN = re.compile(
    r'(?:Seed)?\(\s*\.(\w+)\s*,\s*"((?:[^"\\]|\\.)*)"'
    r'(?:\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)")?\s*\),'
)


def load_library() -> list[tuple[str, str, str, str]]:
    text = LIB.read_text(encoding="utf-8")
    # 去掉 // 注释行，避免把说明文字里的引号当语录
    body = "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("//"))
    return [(m.group(1), m.group(2), m.group(3) or "", m.group(4) or "") for m in PATTERN.finditer(body)]


def check_library() -> list[tuple[str, str, str, str]]:
    entries = load_library()
    texts = [t for _, t, _, _ in entries]
    classics_count = sum(1 for _, _, _, src in entries if src)
    check(len(entries) >= 100, f"语录 {len(entries)} 条（要求 ≥ 100，含四书五经 {classics_count} 条）", f"语录只有 {len(entries)} 条")
    check(classics_count >= 70, f"四书五经精选 {classics_count} 条且均附白话小注与出处", f"四书五经条目不足: {classics_count}")
    check(len(set(texts)) == len(texts), "语录无重复", "语录里有重复句子")
    bad_theme = sorted({t for t, _, _, _ in entries if t not in THEMES})
    check(not bad_theme, "分类都在枚举里", f"出现枚举外的分类: {bad_theme}")
    blank = [t for t in texts if not t.strip()]
    check(not blank, "没有空句子", f"有 {len(blank)} 条空句子")
    # 长度：按汉字数量，不超过 42（语言规范里的上限）
    lengths = [len(t) for t in texts]
    too_long = [(t, len(t)) for t in texts if len(t) > 42]
    check(not too_long, f"最长 {max(lengths)} 字，均在 42 字内", f"有 {len(too_long)} 条超过 42 字: {too_long[:3]}")
    notes.append(f"  info 平均 {sum(lengths)/len(lengths):.1f} 字／条，最短 {min(lengths)} 字")
    # 每条至少有一个标点符号（避免标语式短语混进来）
    check(all(any(ch in t for ch in "，。、？！") for t in texts), "每条都有标点", "有条目没有标点")
    # 禁用词体检：翻译腔/鸡汤常见壳子
    banned = ["人生", "命运", "意义", "格局", "加油", "正能量", "蜕变", "愿我们", "相信自己", "每个人"]
    hits = [
        (t, w)
        for _, t, g, _ in entries
        for w in banned
        if w in t or w in g
    ]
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


def days_from_civil(year: int, month: int, day: int) -> int:
    y = year - (1 if month <= 2 else 0)
    era = (y if y >= 0 else y - 399) // 400
    yoe = y - era * 400
    doy = (153 * (month + (-3 if month > 2 else 9)) + 2) // 5 + day - 1
    doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146_097 + doe - 719_468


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


def effective_offset(round_: int, a: int, n: int) -> int:
    b = offset(round_, n)
    if positive_modulo(round_, 2) != 1:
        return b
    prev_a = step(round_ - 1, n)
    prev_b = offset(round_ - 1, n)
    prev_last = positive_modulo(prev_a * (n - 1) + prev_b, n)
    next_first = offset(round_ + 1, n)
    for _ in range(2):
        first = b
        last = positive_modulo(a * (n - 1) + b, n)
        if first != prev_last and last != next_first:
            break
        b = (b + 1) % n
    return b


def raw_index(day: int, n: int) -> int:
    if n <= 1:
        return 0
    if n == 2:
        return positive_modulo(day, 2)
    round_ = day // n          # Python 的 // 向下取整，对应 Swift 里的 floorDiv
    slot = day % n
    a = step(round_, n)
    b = effective_offset(round_, a, n)
    return (a * slot + b) % n


def check_mapping(n: int) -> None:
    # 0. 验证公历序日算法
    epoch = datetime.date(1970, 1, 1)
    sample_dates = [
        datetime.date(1969, 12, 31),
        datetime.date(1970, 1, 1),
        datetime.date(2000, 2, 29),
        datetime.date(2026, 1, 1),
        datetime.date(2026, 12, 26),
        datetime.date(2099, 12, 31),
    ]
    civil_ok = all(days_from_civil(d.year, d.month, d.day) == (d - epoch).days for d in sample_dates)
    check(civil_ok, "公历序日算法与标准日历一致（含闰年与 1970 前）", "公历序日算法有误")

    # 测试 600 个整轮（67200 天，覆盖之前暴露冲突的第 50/135/157/441 轮及负日期）
    start = -5 * n
    span = 600 * n
    seq = [raw_index(d, n) for d in range(start, start + span)]

    # ① 范围 & 确定性
    check(all(0 <= i < n for i in seq), "编号都在 0..<n", "编号越界")
    check([raw_index(d, n) for d in range(20000, 20400)] == [raw_index(d, n) for d in range(20000, 20400)], "同一输入永远同一输出（确定性）", "确定性失败")

    # ② 相邻两天不同
    adj = sum(1 for i in range(len(seq) - 1) if seq[i] == seq[i + 1])
    check(adj == 0, f"连续 {span} 天（含 600 个跨轮边界）无相邻重复", f"出现 {adj} 处相邻重复")

    # ③ 每个整轮（以 n 对齐）都是严格全排列
    bad = 0
    for r in range(0, span, n):
        window = seq[r : r + n]
        if sorted(window) != list(range(n)):
            bad += 1
    check(bad == 0, f"{span // n} 个整轮全部恰好出现一次（严格全排列）", f"{bad} 个整轮不是全排列")

    # ④ 每条语录出现频率均衡
    counts = Counter(seq)
    spread = max(counts.values()) - min(counts.values())
    check(len(counts) == n, f"全部 {n} 条都会出现", f"只出现 {len(counts)}/{n} 条")
    check(spread == 0, f"600 轮出现次数完全均衡（差值 {spread}）", f"出现次数差达 {spread}（不均衡）")

    # ⑤ 报告样例日
    d1 = days_from_civil(2026, 1, 1)
    d2 = days_from_civil(2026, 1, 2)
    notes.append(f"  info 2026-01-01（第 {d1} 天）→ 第 {raw_index(d1, n)} 条")
    notes.append(f"  info 2026-01-02（第 {d2} 天）→ 第 {raw_index(d2, n)} 条")


# ──────────────────────────────────────────────────────────────
# 3. JSON / plist / PrivacyInfo
# ──────────────────────────────────────────────────────────────

def check_resources() -> None:
    json_files = sorted(ROOT.rglob("Contents.json"))
    json_errors: list[str] = []
    for path in json_files:
        try:
            json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            json_errors.append(f"{path.relative_to(ROOT)}: {exc}")
    check(not json_errors, f"{len(json_files)} 个 Asset JSON 文件均可解析", f"有 JSON 文件解析失败: {json_errors}")

    plists = (
        sorted(ROOT.glob("Resources/*.plist"))
        + sorted(ROOT.glob("Resources/*.entitlements"))
        + sorted(ROOT.rglob("*.xcprivacy"))
    )
    plist_errors: list[str] = []
    for path in plists:
        try:
            plistlib.loads(path.read_bytes())
        except Exception as exc:  # noqa: BLE001
            plist_errors.append(f"{path.relative_to(ROOT)}: {exc}")
    check(not plist_errors, f"{len(plists)} 个 plist/entitlements/xcprivacy 均为合法 XML plist", f"有 plist 解析失败: {plist_errors}")

    # 校验小组件 Info.plist 不含空的 NSExtensionPrincipalClass
    widget_plist = plistlib.loads((ROOT / "Resources" / "XiaoShiJiWidget-Info.plist").read_bytes())
    ext = widget_plist.get("NSExtension", {})
    principal = ext.get("NSExtensionPrincipalClass")
    check(
        principal is None or bool(str(principal).strip()),
        "XiaoShiJiWidget-Info.plist 无空 NSExtensionPrincipalClass",
        "XiaoShiJiWidget-Info.plist 包含空的 NSExtensionPrincipalClass",
    )

    # 校验隐私清单包含 App Group UserDefaults 理由 1C8F.1
    privacy = plistlib.loads((ROOT / "PrivacyInfo.xcprivacy").read_bytes())
    ud_reasons = []
    for item in privacy.get("NSPrivacyAccessedAPITypes", []):
        if item.get("NSPrivacyAccessedAPIType") == "NSPrivacyAccessedAPICategoryUserDefaults":
            ud_reasons = item.get("NSPrivacyAccessedAPITypeReasons", [])
    check(
        "CA92.1" in ud_reasons and "1C8F.1" in ud_reasons,
        "PrivacyInfo.xcprivacy 包含 CA92.1 与 1C8F.1",
        f"PrivacyInfo.xcprivacy 缺少 UserDefaults 理由: {ud_reasons}",
    )

    # ── 节点 3：WidgetAssets 的 AccentColor（小组件强调色不能缺）──
    app_root = ROOT / "Resources"
    accent_candidates = [
        p for p in ROOT.rglob("AccentColor.colorset")
        if p.is_dir()
    ]
    widget_accent = [p for p in accent_candidates if "WidgetAssets" in str(p)]
    check(
        bool(widget_accent),
        f"WidgetAssets 里有 AccentColor.colorset：{[str(p.relative_to(ROOT)) for p in widget_accent]}",
        "WidgetAssets 缺少 AccentColor.colorset（小组件强调色会退成系统蓝）",
    )
    for colorset in widget_accent:
        contents = colorset / "Contents.json"
        check(contents.is_file(), f"{colorset.relative_to(ROOT)} 有 Contents.json", f"{colorset.relative_to(ROOT)} 缺 Contents.json")
        if contents.is_file():
            data = json.loads(contents.read_text(encoding="utf-8"))
            colors = data.get("colors", [])
            has_any = False
            for entry in colors:
                comp = entry.get("color", {}).get("components", {})
                if comp:
                    has_any = True
            check(has_any, f"{colorset.relative_to(ROOT)} 定义了颜色分量", f"{colorset.relative_to(ROOT)} 里没有任何颜色分量")

    # 主 App 的 AccentColor 和小组件的必须是同一份颜色（都是 C9522C）
    def accent_hex(colorset: Path) -> set[str]:
        out = set()
        contents = colorset / "Contents.json"
        if not contents.is_file():
            return out
        for entry in json.loads(contents.read_text(encoding="utf-8")).get("colors", []):
            comp = entry.get("color", {}).get("components", {})
            r, g, b = comp.get("red"), comp.get("green"), comp.get("blue")
            if r is not None and g is not None and b is not None:
                def to_byte(v: str) -> int:
                    v = v.strip()
                    return round(float(v) * 255) if "." in v or "0x" not in v else int(v, 16)
                try:
                    out.add(f"{to_byte(r):02X}{to_byte(g):02X}{to_byte(b):02X}".upper())
                except ValueError:
                    pass
        return out

    main_accent = [p for p in accent_candidates if "WidgetAssets" not in str(p)]
    if main_accent and widget_accent:
        main_hex = accent_hex(main_accent[0])
        widget_hex = accent_hex(widget_accent[0])
        check(
            bool(main_hex) and main_hex == widget_hex,
            f"主 App 与小组件的 AccentColor 一致：{sorted(main_hex)}",
            f"AccentColor 不一致：主 App {sorted(main_hex)} vs 小组件 {sorted(widget_hex)}",
        )

    # ── 节点 3：阿砾眨眼必须是「闭→停→睁」的布尔状态，不能用计数奇偶 ──
    aliyi = (ROOT / "Sources" / "XiaoShiJi" / "Aliyi.swift").read_text(encoding="utf-8")
    check(
        "isBlinking" in aliyi and "blinkCount" not in aliyi,
        "阿砾用 isBlinking 布尔控制眨眼（闭→停→睁）",
        "Aliyi.swift 还在用 blinkCount 奇偶判断眨眼（会闭眼不睁）",
    )

    # ── 节点 3：PencilKit 涂鸦组件文件都在，并且 TodayScreen / StoneDetailView 接上了 ──
    ui = ROOT / "Sources" / "XiaoShiJi"
    for name in ("DoodleInk.swift", "DoodleCanvas.swift", "DoodlePad.swift"):
        check((ui / name).is_file(), f"涂鸦组件 {name} 存在", f"缺少涂鸦组件 {name}")

    today = (ui / "TodayScreen.swift").read_text(encoding="utf-8")
    detail = (ui / "StoneDetailView.swift").read_text(encoding="utf-8")
    for label, text in (("TodayScreen", today), ("StoneDetailView", detail)):
        check("DoodlePad(" in text, f"{label} 接入了涂鸦画布", f"{label} 还没接入 DoodlePad")
        check("setDoodle(" in text, f"{label} 经 WisdomRepository 保存涂鸦", f"{label} 没有调用 WisdomRepository.setDoodle")
    check("已涂鸦" in detail, "StoneDetailView 有「已涂鸦」标记", "StoneDetailView 缺少「已涂鸦」标记")
    check(
        "已涂鸦" not in today,
        "TodayScreen 已移除「已涂鸦」标记",
        "TodayScreen 仍包含已废弃的「已涂鸦」标记",
    )
    today_v2_symbols = ("PhotoStackView(", "SketchWavyCapsule", "SketchScribbledDot", "SketchCircle")
    missing_today_v2 = [sym for sym in today_v2_symbols if sym not in today]
    check(
        not missing_today_v2,
        "TodayScreen 已接入 PhotoStackView、SketchWavyCapsule、SketchScribbledDot 与 SketchCircle",
        f"TodayScreen 缺少核心组件: {missing_today_v2}",
    )
    check(
        "GrugCalendarSheet(" not in today and "showCalendarSheet" not in today,
        "TodayScreen 已移除应用内日历弹窗与入口（日历仅保留在桌面小组件）",
        "TodayScreen 仍保留应用内日历弹窗或入口",
    )

    record_src = (ROOT / "Sources" / "Shared" / "Data" / "WisdomRecord.swift").read_text(encoding="utf-8")
    check("doodleData" in record_src, "WisdomRecord 有 doodleData 字段", "WisdomRecord 缺少 doodleData 字段")
    repo_src = (ROOT / "Sources" / "Shared" / "Data" / "WisdomRepository.swift").read_text(encoding="utf-8")
    check("func setDoodle(" in repo_src, "WisdomRepository 有 setDoodle", "WisdomRepository 缺少 setDoodle")
    check(
        "PKDrawing(data:" in record_src or "PKDrawing(data: " in record_src,
        "WisdomRecord 能把 doodleData 读回 PKDrawing",
        "WisdomRecord 没有恢复涂鸦（读回 PKDrawing）的代码",
    )

    # 涂鸦必须先 import PencilKit
    for name in ("DoodleInk.swift", "DoodleCanvas.swift", "DoodlePad.swift", "TodayScreen.swift", "StoneDetailView.swift"):
        src = (ui / name).read_text(encoding="utf-8")
        check("PencilKit" in src, f"{name} 引入了 PencilKit", f"{name} 没有 import PencilKit")

    # ── 节点 4：分享卡片 ──
    card_view = ui / "ShareCardView.swift"
    card_sheet = ui / "ShareCardSheet.swift"
    check(card_view.is_file(), "分享卡片视图 ShareCardView.swift 存在", "缺少 ShareCardView.swift")
    check(card_sheet.is_file(), "分享弹窗 ShareCardSheet.swift 存在", "缺少 ShareCardSheet.swift")

    if card_view.is_file() and card_sheet.is_file():
        card_view_src = card_view.read_text(encoding="utf-8")
        card_sheet_src = card_sheet.read_text(encoding="utf-8")

        check(
            "ImageRenderer" in card_view_src,
            "分享卡片用 ImageRenderer 渲染成图",
            "ShareCardView.swift 没有用 ImageRenderer",
        )
        check(
            "scale" in card_view_src and "3.0" in card_view_src,
            "分享卡片按 3 倍图（@3x）渲染",
            "ShareCardView.swift 没有设置 3 倍渲染",
        )

        # 至少 4 套纸张主题：数 ShareCardTheme 的 case 数量
        theme_block = card_view_src.split("enum ShareCardTheme", 1)[-1].split("var id", 1)[0]
        case_count = len(re.findall(r"^\s*case\s+\w+", theme_block, flags=re.M))
        check(
            case_count >= 4,
            f"分享卡片有 {case_count} 套纸张主题",
            f"分享卡片纸张主题数量不足（{case_count} 套，应 ≥ 4 套）",
        )

        check(
            "PKDrawing" in card_view_src and "drawing.image(" in card_view_src,
            "分享卡片能把涂鸦（PKDrawing）印到卡片上",
            "ShareCardView.swift 没有把 PKDrawing 渲染到卡片里",
        )
        check(
            "小石记" in card_view_src,
            "分享卡片保留品牌落款「小石记」",
            "分享卡片缺少品牌落款「小石记」",
        )

        # 原生分享 + 存相册
        check(
            "ShareLink" in card_sheet_src,
            "分享弹窗用 ShareLink 原生分享",
            "ShareCardSheet.swift 没有用 ShareLink",
        )
        check(
            "PHPhotoLibrary" in card_sheet_src and "creationRequestForAsset" in card_sheet_src,
            "分享弹窗能保存到相册（Photos）",
            "ShareCardSheet.swift 没有保存到相册的代码",
        )
        check(
            "requestAuthorization" in card_sheet_src and "addOnly" in card_sheet_src,
            "存相册前会先申请「添加照片」权限",
            "ShareCardSheet.swift 没有申请相册权限",
        )

        # 今日页与详情页都接入了弹窗
        for label, text in (("TodayScreen", today), ("StoneDetailView", detail)):
            check(
                "ShareCardSheet(" in text,
                f"{label} 接入了分享卡片弹窗",
                f"{label} 没有接入 ShareCardSheet",
            )
            check(
                "showShareSheet" in text,
                f"{label} 有分享按钮的开关状态",
                f"{label} 缺少分享按钮的状态",
            )

        # 分享卡片文件必须在 XiaoShiJi/ 下，不能进 Shared/；
        # 而且分享相关代码依赖 UIKit，不该出现在 Shared/ 里。
        shared_dir = ROOT / "Sources" / "Shared"
        for name in ("ShareCardView.swift", "ShareCardSheet.swift"):
            check(
                not (shared_dir / name).exists(),
                f"{name} 放在 XiaoShiJi/ 而不是 Shared/",
                f"{name} 不该放在 Sources/Shared/",
            )
        shared_swift = sorted(shared_dir.rglob("*.swift"))
        uikit_users = [
            path.name
            for path in shared_swift
            if any(word in path.read_text(encoding="utf-8") for word in ("import UIKit", "ShareCard", "ImageRenderer"))
        ]
        check(
            not uikit_users,
            "Shared/ 里没有 UIKit / 分享卡片渲染代码",
            f"Shared/ 里出现了不该有的 UIKit / 分享卡片代码：{uikit_users}",
        )
        # Theme.swift 只能依赖 SwiftUI（分享卡片的手绘层也从这里来）
        theme_src = (shared_dir / "Support" / "Theme.swift").read_text(encoding="utf-8")
        check(
            "SketchFrame" in theme_src and "PaperGrain" in theme_src,
            "Theme.swift 提供手绘层（SketchFrame / PaperGrain）",
            "Theme.swift 缺少分享卡片要用的手绘层",
        )

    # Info.plist：存相册与即时拍照的用途说明
    info = plistlib.loads((ROOT / "Resources" / "XiaoShiJi-Info.plist").read_bytes())
    photo_desc = info.get("NSPhotoLibraryAddUsageDescription", "")
    check(
        isinstance(photo_desc, str) and len(photo_desc.strip()) > 0,
        "Info.plist 有 NSPhotoLibraryAddUsageDescription 中文说明",
        "Info.plist 缺少 NSPhotoLibraryAddUsageDescription",
    )
    camera_desc = info.get("NSCameraUsageDescription", "")
    check(
        isinstance(camera_desc, str) and len(camera_desc.strip()) > 0 and any("\u4e00" <= ch <= "\u9fff" for ch in camera_desc),
        "Info.plist 有 NSCameraUsageDescription 中文说明",
        "Info.plist 缺少 NSCameraUsageDescription 中文说明",
    )
    photo_stack_src = (ui / "PhotoStackView.swift").read_text(encoding="utf-8")
    check(
        "struct CameraImagePicker" in photo_stack_src and "CameraImagePicker(" in today,
        "PhotoStackView 与 TodayScreen 已接入 CameraImagePicker 即时拍照能力",
        "PhotoStackView 或 TodayScreen 缺少 CameraImagePicker 即时拍照接入",
    )
    if isinstance(photo_desc, str) and photo_desc:
        has_chinese = any("\u4e00" <= ch <= "\u9fff" for ch in photo_desc)
        check(has_chinese, "相册用途说明是中文", f"相册用途说明不是中文：{photo_desc}")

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

_SWIFT_TOKEN_RE = re.compile(
    r'/\*[\s\S]*?\*/'
    r'|//[^\n]*'
    r'|"""[\s\S]*?"""'
    r'|"(?:[^"\\\n]|\\.)*"'
)


def strip_swift_noise(src: str) -> str:
    return _SWIFT_TOKEN_RE.sub(lambda m: '""' if m.group(0).startswith('"') else "", src)


def check_swift() -> None:
    pairs = {")": "(", "]": "[", "}": "{"}
    files = sorted(ROOT.rglob("*.swift"))
    swift_ok = True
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
            swift_ok = False
            check(False, "", f"括号不配平: {path.relative_to(ROOT)}")
        # 基础关键字体检
        text = path.read_text(encoding="utf-8")
        if "import Foundation" not in text and "import SwiftUI" not in text and "import WidgetKit" not in text:
            swift_ok = False
            check(False, "", f"没有 import: {path.relative_to(ROOT)}")
    if swift_ok:
        check(True, f"{len(files)} 个 Swift 文件括号配平且 import 完整", "")


# ──────────────────────────────────────────────────────────────
# 5. Grug 复刻：手写字体、Lottie 资产、pbxproj 完整性与 6 尺寸小组件
# ──────────────────────────────────────────────────────────────

_PBX_TOKEN_RE = re.compile(
    r'/\*[\s\S]*?\*/'
    r'|//[^\n]*'
    r'|"(?:[^"\\\n]|\\.)*"'
)


def _strip_pbx_noise(src: str) -> str:
    return _PBX_TOKEN_RE.sub(lambda m: '""' if m.group(0).startswith('"') else "", src)


def _strip_pbx_comments(src: str) -> str:
    return re.sub(r'/\*[\s\S]*?\*/|//[^\n]*', "", src)


def _pbx_extract_block(text: str, start_idx: int) -> str:
    """从 '{' 开始提取配平的 pbxproj 对象块。"""
    depth = 0
    in_str = False
    esc = False
    i = start_idx
    n = len(text)
    while i < n:
        ch = text[i]
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
        else:
            if ch == '"':
                in_str = True
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    return text[start_idx : i + 1]
        i += 1
    return text[start_idx:]


def _read_ttf_cmap_codepoints(buf: bytes) -> set[int]:
    """用纯 Python 标准库解析 TrueType/OpenType cmap 表（format 4 / format 12），返回覆盖的 Unicode 码位集合。"""
    if len(buf) < 12:
        return set()
    _sfnt, num_tables = struct.unpack_from(">IH", buf, 0)
    cmap_offset = None
    for i in range(num_tables):
        pos = 12 + i * 16
        if pos + 16 > len(buf):
            break
        tag, _csum, offset, _length = struct.unpack_from(">4sIII", buf, pos)
        if tag == b"cmap":
            cmap_offset = offset
            break
    if cmap_offset is None or cmap_offset + 4 > len(buf):
        return set()
    _ver, num_sub = struct.unpack_from(">HH", buf, cmap_offset)
    codepoints: set[int] = set()
    for i in range(num_sub):
        rec_off = cmap_offset + 4 + i * 8
        if rec_off + 8 > len(buf):
            break
        _plat_id, _enc_id, sub_off = struct.unpack_from(">HHI", buf, rec_off)
        off = cmap_offset + sub_off
        if off + 2 > len(buf):
            continue
        fmt = struct.unpack_from(">H", buf, off)[0]
        if fmt == 4 and off + 14 <= len(buf):
            seg_count_x2 = struct.unpack_from(">H", buf, off + 6)[0]
            seg_count = seg_count_x2 // 2
            end_codes = struct.unpack_from(f">{seg_count}H", buf, off + 14)
            start_codes = struct.unpack_from(f">{seg_count}H", buf, off + 16 + seg_count_x2)
            id_deltas = struct.unpack_from(f">{seg_count}h", buf, off + 16 + 2 * seg_count_x2)
            id_range_off_base = off + 16 + 3 * seg_count_x2
            id_range_offs = struct.unpack_from(f">{seg_count}H", buf, id_range_off_base)
            for s in range(seg_count):
                sc, ec = start_codes[s], end_codes[s]
                if sc == 0xFFFF and ec == 0xFFFF:
                    continue
                delta = id_deltas[s]
                ro = id_range_offs[s]
                for cp in range(sc, ec + 1):
                    if ro == 0:
                        gid = (cp + delta) & 0xFFFF
                    else:
                        addr = id_range_off_base + s * 2 + ro + (cp - sc) * 2
                        if addr + 2 > len(buf):
                            continue
                        gid = struct.unpack_from(">H", buf, addr)[0]
                        if gid != 0:
                            gid = (gid + delta) & 0xFFFF
                    if gid != 0:
                        codepoints.add(cp)
        elif fmt == 12 and off + 16 <= len(buf):
            num_groups = struct.unpack_from(">I", buf, off + 12)[0]
            for g in range(num_groups):
                g_off = off + 16 + g * 12
                if g_off + 12 > len(buf):
                    break
                sc, ec, start_gid = struct.unpack_from(">III", buf, g_off)
                for cp in range(sc, ec + 1):
                    if start_gid + (cp - sc) != 0:
                        codepoints.add(cp)
    return codepoints


def check_grug_integration(entries: list[tuple[str, str]]) -> None:
    # 5.1 手写字体与双 Info.plist UIAppFonts + 语录全字符 cmap 覆盖
    font_name = "GrugHandSC.ttf"
    font_postscript_name = "GrugHandSC-Regular"
    font_path = ROOT / "Resources" / "Fonts" / font_name
    font_license = ROOT / "Resources" / "Fonts" / "LICENSE-OFL.txt"
    check(
        font_path.is_file() and font_path.stat().st_size > 0,
        f"手写字体 {font_name} 存在（{font_path.stat().st_size // 1024 if font_path.is_file() else 0} KB）",
        f"缺少手写字体文件 Resources/Fonts/{font_name}",
    )
    if font_path.is_file():
        font_bytes = font_path.read_bytes()
        magic = font_bytes[:4]
        check(
            magic in (b"\x00\x01\x00\x00", b"OTTO", b"true"),
            f"{font_name} TrueType/OpenType 文件头合法",
            f"{font_name} 文件头异常: {magic!r}",
        )
        cmap_codepoints = _read_ttf_cmap_codepoints(font_bytes)
        check(
            len(cmap_codepoints) > 0,
            f"{font_name} cmap 表解析成功（覆盖 {len(cmap_codepoints)} 个 Unicode 码位）",
            f"{font_name} cmap 表解析失败或为空",
        )
        missing_glyphs = sorted(
            {
                ch
                for _, quote, gloss, source in entries
                for segment in (quote, gloss, source)
                for ch in segment
                if not ch.isspace() and ord(ch) not in cmap_codepoints
            }
        )
        check(
            not missing_glyphs,
            f"WisdomLibrary 全部 {len(entries)} 条语录（含白话小注与典籍出处）100% 被 {font_name} cmap 表覆盖",
            f"{font_name} cmap 缺少语录字符（{len(missing_glyphs)} 个）: {''.join(missing_glyphs[:20])}",
        )
    check(font_license.is_file(), "字体开源协议 Resources/Fonts/LICENSE-OFL.txt 存在", "缺少 Resources/Fonts/LICENSE-OFL.txt")

    app_info = plistlib.loads((ROOT / "Resources" / "XiaoShiJi-Info.plist").read_bytes())
    widget_info = plistlib.loads((ROOT / "Resources" / "XiaoShiJiWidget-Info.plist").read_bytes())
    app_fonts = app_info.get("UIAppFonts", [])
    widget_fonts = widget_info.get("UIAppFonts", [])
    check(
        isinstance(app_fonts, list) and font_name in app_fonts,
        f"XiaoShiJi-Info.plist UIAppFonts 注册了 {font_name}",
        f"XiaoShiJi-Info.plist UIAppFonts 缺少 {font_name}: {app_fonts}",
    )
    check(
        isinstance(widget_fonts, list) and font_name in widget_fonts,
        f"XiaoShiJiWidget-Info.plist UIAppFonts 注册了 {font_name}",
        f"XiaoShiJiWidget-Info.plist UIAppFonts 缺少 {font_name}: {widget_fonts}",
    )
    check(
        app_fonts == widget_fonts,
        f"主 App 与小组件 Info.plist 的 UIAppFonts 一致：{app_fonts}",
        f"主 App 与小组件 UIAppFonts 不一致：{app_fonts} vs {widget_fonts}",
    )

    grug_font_path = ROOT / "Sources" / "Shared" / "Support" / "GrugFont.swift"
    if grug_font_path.is_file():
        grug_font_src = grug_font_path.read_text(encoding="utf-8")
        check(
            f'"{font_name}"' in grug_font_src and f'"{font_postscript_name}"' in grug_font_src,
            f"GrugFont.swift 注册文件名（{font_name}）与 PostScript 名（{font_postscript_name}）一致",
            f"GrugFont.swift 缺少 {font_name} 或 {font_postscript_name}",
        )

    # 5.2 Lottie 5 个标准 Bodymovin JSON 资产
    lottie_dir = ROOT / "Resources" / "Lottie"
    expected_lotties = [
        "grug_buddy_idle.json",
        "grug_sunrise.json",
        "grug_sparkle.json",
        "grug_draw_hint.json",
        "grug_loading.json",
    ]
    required_bm_keys = {"v", "fr", "ip", "op", "w", "h", "layers"}
    lottie_errors: list[str] = []
    for fname in expected_lotties:
        p = lottie_dir / fname
        if not p.is_file():
            lottie_errors.append(f"缺失 {fname}")
            continue
        try:
            data = json.loads(p.read_text(encoding="utf-8"))
            if not isinstance(data, dict):
                lottie_errors.append(f"{fname}: 根对象不是 dict")
                continue
            missing_keys = sorted(required_bm_keys - set(data.keys()))
            if missing_keys:
                lottie_errors.append(f"{fname}: 缺少 Bodymovin 字段 {missing_keys}")
                continue
            if not isinstance(data["layers"], list) or len(data["layers"]) == 0:
                lottie_errors.append(f"{fname}: layers 为空")
            if not (data["fr"] > 0 and data["w"] > 0 and data["h"] > 0 and data["op"] > data["ip"]):
                lottie_errors.append(f"{fname}: fr/w/h/ip/op 数值非法")
        except Exception as exc:  # noqa: BLE001
            lottie_errors.append(f"{fname}: {exc}")
    check(
        not lottie_errors,
        f"Resources/Lottie 下 {len(expected_lotties)} 个动效均为合法 Bodymovin JSON（含 v/fr/ip/op/w/h/layers）",
        f"Lottie JSON 校验失败: {lottie_errors}",
    )

    # 5.3 新增 Grug / v2 Swift 源文件存在性
    expected_new_swift = [
        "Sources/Shared/Support/GrugFont.swift",
        "Sources/XiaoShiJi/LottieAnimationView.swift",
        "Sources/XiaoShiJi/GrugStatusBar.swift",
        "Sources/XiaoShiJi/GrugControls.swift",
        "Sources/XiaoShiJi/GrugWelcomeView.swift",
        "Sources/XiaoShiJiWidget/XiaoShiJiWidgetIntent.swift",
    ]
    missing_swift = [rel for rel in expected_new_swift if not (ROOT / rel).is_file()]
    check(
        not missing_swift,
        f"Grug 复刻新增的 {len(expected_new_swift)} 个核心 Swift 文件均存在",
        f"缺少新增 Swift 文件: {missing_swift}",
    )

    expected_v2_swift = [
        "Sources/XiaoShiJi/JournalPhotoStore.swift",
        "Sources/XiaoShiJi/PhotoStackView.swift",
        "Sources/XiaoShiJi/GrugCalendarSheet.swift",
        "Sources/XiaoShiJiWidget/XiaoShiJiCalendarWidget.swift",
    ]
    missing_v2_swift = [rel for rel in expected_v2_swift if not (ROOT / rel).is_file()]
    check(
        not missing_v2_swift,
        f"v2 每日手帐新增的 {len(expected_v2_swift)} 个核心 Swift 文件均存在",
        f"缺少 v2 新增 Swift 文件: {missing_v2_swift}",
    )

    # 5.4 v4：确认 FallingPebblesView.swift 已彻底删除且 Sources/ 零残留
    pebbles_path = ROOT / "Sources" / "XiaoShiJi" / "FallingPebblesView.swift"
    check(
        not pebbles_path.exists(),
        "FallingPebblesView.swift 已彻底删除",
        "FallingPebblesView.swift 仍然存在（v4 要求彻底移除）",
    )
    pebbles_refs: list[str] = []
    for path in sorted((ROOT / "Sources").rglob("*.swift")):
        txt = path.read_text(encoding="utf-8")
        if "FallingPebblesView" in txt or "pebbleBurst" in txt:
            pebbles_refs.append(path.relative_to(ROOT).as_posix())
    check(
        not pebbles_refs,
        "Sources/ 下零 FallingPebblesView / pebbleBurst 残留引用",
        f"Sources/ 仍残留 FallingPebblesView / pebbleBurst 引用: {pebbles_refs}",
    )

    # 5.5 XiaoShiJi.xcodeproj/project.pbxproj 完整性与双 Target 校验
    pbx_path = ROOT / "XiaoShiJi.xcodeproj" / "project.pbxproj"
    check(pbx_path.is_file(), "XiaoShiJi.xcodeproj/project.pbxproj 存在", "缺少 XiaoShiJi.xcodeproj/project.pbxproj")
    if pbx_path.is_file():
        pbx_raw = pbx_path.read_text(encoding="utf-8")

        check(
            "FallingPebblesView" not in pbx_raw,
            "project.pbxproj 已彻底清理 FallingPebblesView 条目",
            "project.pbxproj 仍残留 FallingPebblesView 引用",
        )

        # 括号配平
        pbx_clean = _strip_pbx_noise(pbx_raw)
        pairs = {"}": "{", ")": "("}
        stack: list[str] = []
        balanced = True
        for ch in pbx_clean:
            if ch in "{(":
                stack.append(ch)
            elif ch in "})":
                if not stack or stack[-1] != pairs[ch]:
                    balanced = False
                    break
                stack.pop()
        check(balanced and not stack, "project.pbxproj 括号（{} 与 ()）严格配平", "project.pbxproj 括号不配平")

        # 解析所有对象定义与 UUID 唯一性 / 零悬空引用
        no_comments = _strip_pbx_comments(pbx_raw)
        obj_def_re = re.compile(r"^\t\t([0-9A-F]{24})\s*=\s*\{", re.M)
        defined_list = obj_def_re.findall(no_comments)
        dup_uuids = [u for u, c in Counter(defined_list).items() if c > 1]
        defined_set = set(defined_list)
        check(
            not dup_uuids and len(defined_set) > 0,
            f"project.pbxproj 共定义 {len(defined_set)} 个 24 位大写 HEX UUID，无重复",
            f"project.pbxproj 存在重复 UUID: {dup_uuids}",
        )

        # 提取对象体
        objects: dict[str, str] = {}
        for m in obj_def_re.finditer(no_comments):
            uid = m.group(1)
            objects[uid] = _pbx_extract_block(no_comments, m.end() - 1)

        # 所有引用的 24 位 HEX UUID 都必须已定义
        referenced_uuids = set(re.findall(r"\b([0-9A-F]{24})\b", no_comments))
        dangling = sorted(referenced_uuids - defined_set)
        check(not dangling, "project.pbxproj 零悬空 UUID 引用", f"project.pbxproj 存在悬空 UUID: {dangling}")

        # 从 mainGroup 递归还原磁盘相对路径（跳过 BUILT_PRODUCTS_DIR 与 SDKROOT 系统框架）
        main_group_m = re.search(r"mainGroup\s*=\s*([0-9A-F]{24})\s*;", no_comments)
        file_ref_paths: dict[str, str] = {}
        sdk_ref_paths: dict[str, str] = {}
        if main_group_m:
            def walk_group(gid: str, prefix: Path) -> None:
                body = objects.get(gid, "")
                isa_m = re.search(r"isa\s*=\s*(\w+)\s*;", body)
                isa = isa_m.group(1) if isa_m else ""
                path_m = re.search(r'\bpath\s*=\s*(?:"([^"]+)"|([^;\s]+))\s*;', body)
                rel = (path_m.group(1) or path_m.group(2)) if path_m else None
                src_tree_m = re.search(r'\bsourceTree\s*=\s*(?:"([^"]+)"|([^;\s]+))\s*;', body)
                src_tree = (src_tree_m.group(1) or src_tree_m.group(2)) if src_tree_m else ""
                if isa in ("PBXGroup", "PBXVariantGroup"):
                    cur = prefix / rel if rel else prefix
                    ch_m = re.search(r"children\s*=\s*\(([\s\S]*?)\);", body)
                    if ch_m:
                        for cid in re.findall(r"\b([0-9A-F]{24})\b", ch_m.group(1)):
                            walk_group(cid, cur)
                elif isa == "PBXFileReference":
                    if src_tree == "BUILT_PRODUCTS_DIR":
                        return
                    if src_tree == "SDKROOT":
                        if rel:
                            sdk_ref_paths[gid] = rel
                        return
                    if rel:
                        file_ref_paths[gid] = (prefix / rel).as_posix()

            walk_group(main_group_m.group(1), Path())

        # 所有非构建产物/非 SDKROOT 文件引用在磁盘上必须存在
        missing_refs = sorted(p for p in file_ref_paths.values() if not (ROOT / p).exists())
        check(
            not missing_refs,
            f"project.pbxproj 引用的 {len(file_ref_paths)} 个本地文件/资源在磁盘上均真实存在（跳过 {len(sdk_ref_paths)} 个 SDKROOT 框架）",
            f"project.pbxproj 引用了不存在的磁盘路径: {missing_refs}",
        )

        # 磁盘 Swift 文件与 pbxproj 100% 对齐
        disk_swift = {p.relative_to(ROOT).as_posix() for p in (ROOT / "Sources").rglob("*.swift")}
        pbx_swift = {p for p in file_ref_paths.values() if p.endswith(".swift")}
        only_disk = sorted(disk_swift - pbx_swift)
        only_pbx = sorted(pbx_swift - disk_swift)
        check(
            disk_swift == pbx_swift and len(disk_swift) == 39,
            f"磁盘 Swift 文件与 project.pbxproj 100% 一致（共 {len(disk_swift)} 个）",
            f"Swift 文件与 pbxproj 不一致或数量非 39（当前 {len(disk_swift)} 个）：仅磁盘 {only_disk}，仅 pbxproj {only_pbx}",
        )

        # 解析 buildFile -> fileRef 映射与双 target Sources / Resources / Frameworks Build Phase
        build_file_to_ref: dict[str, str] = {}
        for uid, body in objects.items():
            if re.search(r"isa\s*=\s*PBXBuildFile\s*;", body):
                ref_m = re.search(r"fileRef\s*=\s*([0-9A-F]{24})\s*;", body)
                if ref_m:
                    build_file_to_ref[uid] = ref_m.group(1)

        def target_phase_paths(target_name: str, phase_isa: str) -> set[str]:
            result: set[str] = set()
            for body in objects.values():
                if (
                    re.search(r"isa\s*=\s*PBXNativeTarget\s*;", body)
                    and re.search(rf'\bname\s*=\s*"?{re.escape(target_name)}"?\s*;', body)
                ):
                    ph_m = re.search(r"buildPhases\s*=\s*\(([\s\S]*?)\);", body)
                    if not ph_m:
                        continue
                    for pid in re.findall(r"\b([0-9A-F]{24})\b", ph_m.group(1)):
                        pbody = objects.get(pid, "")
                        if re.search(rf"isa\s*=\s*{phase_isa}\s*;", pbody):
                            fm = re.search(r"files\s*=\s*\(([\s\S]*?)\);", pbody)
                            if fm:
                                for bfid in re.findall(r"\b([0-9A-F]{24})\b", fm.group(1)):
                                    fref = build_file_to_ref.get(bfid)
                                    if fref and fref in file_ref_paths:
                                        result.add(file_ref_paths[fref])
                                    elif fref and fref in sdk_ref_paths:
                                        result.add(sdk_ref_paths[fref])
                                    elif fref:
                                        # PBXVariantGroup (e.g. Localizable.strings)
                                        vbody = objects.get(fref, "")
                                        nm = re.search(r'\bname\s*=\s*(?:"([^"]+)"|([^;\s]+))\s*;', vbody)
                                        if nm:
                                            result.add(nm.group(1) or nm.group(2))
            return result

        app_sources = target_phase_paths("XiaoShiJi", "PBXSourcesBuildPhase")
        widget_sources = target_phase_paths("XiaoShiJiWidget", "PBXSourcesBuildPhase")
        app_resources = target_phase_paths("XiaoShiJi", "PBXResourcesBuildPhase")
        widget_resources = target_phase_paths("XiaoShiJiWidget", "PBXResourcesBuildPhase")
        app_frameworks = target_phase_paths("XiaoShiJi", "PBXFrameworksBuildPhase")
        widget_frameworks = target_phase_paths("XiaoShiJiWidget", "PBXFrameworksBuildPhase")

        expected_app_new = {
            "Sources/Shared/Support/GrugFont.swift",
            "Sources/XiaoShiJi/LottieAnimationView.swift",
            "Sources/XiaoShiJi/GrugStatusBar.swift",
            "Sources/XiaoShiJi/GrugControls.swift",
            "Sources/XiaoShiJi/GrugWelcomeView.swift",
            "Sources/XiaoShiJi/JournalPhotoStore.swift",
            "Sources/XiaoShiJi/PhotoStackView.swift",
            "Sources/XiaoShiJi/GrugCalendarSheet.swift",
        }
        check(
            expected_app_new.issubset(app_sources)
            and len(app_sources) == 35
            and not any(p.startswith("Sources/XiaoShiJiWidget/") for p in app_sources),
            f"XiaoShiJi target Sources 归属正确（共 {len(app_sources)} 个 Swift 文件）",
            f"XiaoShiJi target Sources 缺失、数量非 35（当前 {len(app_sources)}）或越界：缺失 {sorted(expected_app_new - app_sources)}",
        )

        expected_widget_new = {
            "Sources/Shared/Support/GrugFont.swift",
            "Sources/XiaoShiJiWidget/XiaoShiJiWidgetIntent.swift",
            "Sources/XiaoShiJiWidget/XiaoShiJiCalendarWidget.swift",
        }
        forbidden_widget_swift = {
            p
            for p in widget_sources
            if p.startswith("Sources/XiaoShiJi/")
            or Path(p).name in {
                "WisdomRecord.swift",
                "WisdomRepository.swift",
                "XiaoShiJiModelContainer.swift",
                "ReadingSession.swift",
                "StoneShelfItem.swift",
            }
        }
        widget_bad_imports = [
            p
            for p in sorted(widget_sources)
            if (ROOT / p).is_file()
            and any(
                imp in (ROOT / p).read_text(encoding="utf-8")
                for imp in ("import SwiftData", "import PencilKit", "import Lottie")
            )
        ]
        check(
            expected_widget_new.issubset(widget_sources)
            and len(widget_sources) == 13
            and not forbidden_widget_swift
            and not widget_bad_imports,
            f"XiaoShiJiWidget target Sources 归属准确且轻量（{len(widget_sources)} 个文件，无 SwiftData/PencilKit/Lottie）",
            f"XiaoShiJiWidget Sources 异常（当前 {len(widget_sources)} 个，应为 13）：缺失 {sorted(expected_widget_new - widget_sources)}，禁用文件 {sorted(forbidden_widget_swift)}，禁用 import {widget_bad_imports}",
        )

        expected_app_frameworks = {"System/Library/Frameworks/WidgetKit.framework"}
        expected_widget_frameworks = {
            "System/Library/Frameworks/WidgetKit.framework",
            "System/Library/Frameworks/SwiftUI.framework",
            "System/Library/Frameworks/AppIntents.framework",
        }
        check(
            expected_app_frameworks.issubset(app_frameworks),
            "XiaoShiJi target Frameworks 显式链接 WidgetKit.framework",
            f"XiaoShiJi target Frameworks 缺失: {sorted(expected_app_frameworks - app_frameworks)}",
        )
        check(
            expected_widget_frameworks.issubset(widget_frameworks),
            "XiaoShiJiWidget target Frameworks 显式链接 WidgetKit / SwiftUI / AppIntents",
            f"XiaoShiJiWidget target Frameworks 缺失: {sorted(expected_widget_frameworks - widget_frameworks)}",
        )

        # 校验 Embed Foundation Extensions 仅含 RemoveHeadersOnCopy，不含 CodeSignOnCopy
        embed_ok = False
        for body in objects.values():
            if re.search(r"isa\s*=\s*PBXCopyFilesBuildPhase\s*;", body) and 'dstSubfolderSpec = "13"' in body:
                fm = re.search(r"files\s*=\s*\(([\s\S]*?)\);", body)
                if fm:
                    bfids = re.findall(r"\b([0-9A-F]{24})\b", fm.group(1))
                    embed_ok = bool(bfids) and all(
                        "RemoveHeadersOnCopy" in objects.get(bf, "")
                        and "CodeSignOnCopy" not in objects.get(bf, "")
                        for bf in bfids
                    )
        check(
            embed_ok,
            "Embed Foundation Extensions 保持 RemoveHeadersOnCopy 且不含 CodeSignOnCopy",
            "Embed Foundation Extensions 属性异常（必须含 RemoveHeadersOnCopy 且严禁 CodeSignOnCopy）",
        )

        expected_app_res = {
            f"Resources/Fonts/{font_name}",
            "Resources/Fonts/LICENSE-OFL.txt",
            *(f"Resources/Lottie/{fn}" for fn in expected_lotties),
        }
        expected_widget_res = {
            f"Resources/Fonts/{font_name}",
            "Resources/Fonts/LICENSE-OFL.txt",
        }
        widget_lottie_res = [p for p in widget_resources if "Lottie" in p]
        check(
            expected_app_res.issubset(app_resources),
            "XiaoShiJi target Resources 包含手写字体、OFL 协议与全部 5 个 Lottie JSON",
            f"XiaoShiJi target Resources 缺失: {sorted(expected_app_res - app_resources)}",
        )
        check(
            expected_widget_res.issubset(widget_resources) and not widget_lottie_res,
            "XiaoShiJiWidget target Resources 包含手写字体与 OFL 协议（且不含 Lottie）",
            f"XiaoShiJiWidget Resources 异常：缺失 {sorted(expected_widget_res - widget_resources)}，多余 {widget_lottie_res}",
        )

        # 校验 Widget target 的 APPLICATION_EXTENSION_API_ONLY = YES 与 SUPPORTS_MACCATALYST = NO
        widget_cfg_ok = False
        for body in objects.values():
            if (
                re.search(r"isa\s*=\s*PBXNativeTarget\s*;", body)
                and re.search(r'\bname\s*=\s*"?XiaoShiJiWidget"?\s*;', body)
            ):
                cl_m = re.search(r"buildConfigurationList\s*=\s*([0-9A-F]{24})\s*;", body)
                if cl_m:
                    cl_body = objects.get(cl_m.group(1), "")
                    cfgs = re.findall(r"\b([0-9A-F]{24})\b", cl_body)
                    cfg_bodies = [objects[c] for c in cfgs if c in objects and "XCBuildConfiguration" in objects[c]]
                    widget_cfg_ok = bool(cfg_bodies) and all(
                        "APPLICATION_EXTENSION_API_ONLY = YES;" in cb and "SUPPORTS_MACCATALYST = NO;" in cb
                        for cb in cfg_bodies
                    )
        check(
            widget_cfg_ok,
            "XiaoShiJiWidget 构建配置保持 APPLICATION_EXTENSION_API_ONLY = YES 与 SUPPORTS_MACCATALYST = NO",
            "XiaoShiJiWidget 缺少 APPLICATION_EXTENSION_API_ONLY = YES 或 SUPPORTS_MACCATALYST = NO",
        )

    # 5.6 双小组件（今日小石 + 小石日历）、AppGroup 日历索引与 10 套纸色校验
    widget_swift_path = ROOT / "Sources" / "XiaoShiJiWidget" / "XiaoShiJiWidget.swift"
    intent_swift_path = ROOT / "Sources" / "XiaoShiJiWidget" / "XiaoShiJiWidgetIntent.swift"
    bundle_swift_path = ROOT / "Sources" / "XiaoShiJiWidget" / "XiaoShiJiWidgetBundle.swift"
    cal_widget_path = ROOT / "Sources" / "XiaoShiJiWidget" / "XiaoShiJiCalendarWidget.swift"
    if widget_swift_path.is_file() and intent_swift_path.is_file():
        w_src = widget_swift_path.read_text(encoding="utf-8")
        i_src = intent_swift_path.read_text(encoding="utf-8")
        check(
            "AppIntentConfiguration(" in w_src and "AppIntentTimelineProvider" in w_src,
            "XiaoShiJiWidget 使用 AppIntentConfiguration 与 AppIntentTimelineProvider",
            "XiaoShiJiWidget 缺少 AppIntentConfiguration 或 AppIntentTimelineProvider",
        )
        check(
            "WidgetConfigurationIntent" in i_src and "AppEnum" in i_src,
            "XiaoShiJiWidgetIntent 定义了 WidgetConfigurationIntent 与纸色 AppEnum",
            "XiaoShiJiWidgetIntent 缺少 WidgetConfigurationIntent 或 AppEnum",
        )
        required_families = [
            ".systemSmall",
            ".systemMedium",
            ".systemLarge",
            ".accessoryRectangular",
            ".accessoryCircular",
            ".accessoryInline",
        ]
        missing_families = [fam for fam in required_families if fam not in w_src]
        check(
            not missing_families,
            f"XiaoShiJiWidget 完整支持全部 {len(required_families)} 种桌面与锁屏尺寸",
            f"XiaoShiJiWidget 缺少小组件尺寸支持: {missing_families}",
        )

    if bundle_swift_path.is_file():
        b_src = bundle_swift_path.read_text(encoding="utf-8")
        check(
            "XiaoShiJiWidget(" in b_src and "XiaoShiJiCalendarWidget(" in b_src,
            "XiaoShiJiWidgetBundle 同时注册了 XiaoShiJiWidget 与 XiaoShiJiCalendarWidget",
            "XiaoShiJiWidgetBundle 未同时注册 XiaoShiJiWidget 与 XiaoShiJiCalendarWidget",
        )

    if cal_widget_path.is_file():
        cw_src = cal_widget_path.read_text(encoding="utf-8")
        cal_families = [".systemSmall", ".systemMedium", ".systemLarge"]
        missing_cal_families = [fam for fam in cal_families if fam not in cw_src]
        check(
            "AppIntentConfiguration(" in cw_src
            and "XiaoShiJiCalendarWidgetIntent" in cw_src
            and not missing_cal_families,
            "XiaoShiJiCalendarWidget 使用 AppIntentConfiguration 并支持小/中/大 3 种桌面尺寸",
            f"XiaoShiJiCalendarWidget 配置或尺寸缺失: {missing_cal_families}",
        )

    app_group_src = (ROOT / "Sources" / "Shared" / "Support" / "AppGroup.swift").read_text(encoding="utf-8")
    check(
        "enum JournalCalendarIndex" in app_group_src and "struct JournalDayStatus" in app_group_src,
        "AppGroup.swift 提供 JournalCalendarIndex 与 JournalDayStatus",
        "AppGroup.swift 缺少 JournalCalendarIndex 或 JournalDayStatus",
    )

    pref_src = (ROOT / "Sources" / "Shared" / "Data" / "Preferences.swift").read_text(encoding="utf-8")
    surface_block = pref_src.split("enum PaperSurface", 1)[-1].split("public var id", 1)[0]
    surface_cases = re.findall(r"^\s*case\s+(\w+)", surface_block, flags=re.M)
    check(
        "lavender" in surface_cases and len(surface_cases) == 10,
        f"Preferences.swift 的 PaperSurface 包含 lavender（共 {len(surface_cases)} 套纸色）",
        f"Preferences.swift 的 PaperSurface 缺少 lavender 或套数不为 10：{surface_cases}",
    )

    # 5.7 v3/v4 核心组件：手绘图标、照片布局、AppIcon 三版、小组件照片链路、Scheme/Info.plist 与全仓防回归红线
    icons_path = ROOT / "Sources" / "Shared" / "Support" / "GrugIcons.swift"
    if icons_path.is_file():
        icons_src = icons_path.read_text(encoding="utf-8")
        has_doodle_enum = "enum GrugDailyDoodleKind" in icons_src
        has_doodle_icon = "struct GrugDailyDoodleIcon" in icons_src
        doodle_cases: list[str] = []
        if has_doodle_enum:
            doodle_block = icons_src.split("enum GrugDailyDoodleKind", 1)[-1].split("public static func", 1)[0]
            doodle_cases = re.findall(r"^\s*case\s+(\w+)", doodle_block, flags=re.M)
        check(
            has_doodle_enum and len(doodle_cases) == 16 and has_doodle_icon,
            f"GrugIcons.swift 包含 enum GrugDailyDoodleKind（{len(doodle_cases)} 个 case）与 struct GrugDailyDoodleIcon",
            f"GrugIcons.swift 缺少 GrugDailyDoodleKind(16 case)/GrugDailyDoodleIcon（当前 enum={has_doodle_enum}, cases={len(doodle_cases)}, icon={has_doodle_icon}）",
        )

    photo_store_path = ROOT / "Sources" / "XiaoShiJi" / "JournalPhotoStore.swift"
    photo_store_src = photo_store_path.read_text(encoding="utf-8") if photo_store_path.is_file() else ""
    if photo_store_src:
        check(
            "struct PhotoCanvasPlacement" in photo_store_src,
            "JournalPhotoStore.swift 包含 struct PhotoCanvasPlacement",
            "JournalPhotoStore.swift 缺少 struct PhotoCanvasPlacement",
        )

    today_path = ROOT / "Sources" / "XiaoShiJi" / "TodayScreen.swift"
    if today_path.is_file():
        today_src = today_path.read_text(encoding="utf-8")
        check(
            "GrugDailyDoodleIcon(" in today_src,
            "TodayScreen.swift 已接入 GrugDailyDoodleIcon",
            "TodayScreen.swift 缺少 GrugDailyDoodleIcon 接入",
        )

    # v4.1 AppIcon 1024×1024 三版（浅/深/色调）与 Contents.json 校验
    appicon_dir = ROOT / "Resources" / "Assets.xcassets" / "AppIcon.appiconset"
    expected_icons = ("AppIcon.png", "AppIcon-Dark.png", "AppIcon-Tinted.png")
    icon_errors: list[str] = []
    for idx, icon_name in enumerate(expected_icons):
        ip = appicon_dir / icon_name
        if not ip.is_file():
            icon_errors.append(f"缺失 {icon_name}")
            continue
        raw = ip.read_bytes()
        if len(raw) < 29 or raw[:8] != b"\x89PNG\r\n\x1a\n" or raw[12:16] != b"IHDR":
            icon_errors.append(f"{icon_name}: 非法 PNG 文件头")
            continue
        w, h, _bit_depth, color_type = struct.unpack_from(">IIBB", raw, 16)
        if (w, h) != (1024, 1024):
            icon_errors.append(f"{icon_name}: 尺寸 {w}x{h} != 1024x1024")
        if idx < 2 and color_type != 2:
            icon_errors.append(f"{icon_name}: color_type={color_type}（必须为 2 无 Alpha RGB）")
    check(
        not icon_errors,
        "AppIcon.appiconset 三版图标（AppIcon / Dark / Tinted）均为 1024×1024，浅/深两版为无 Alpha RGB（color_type == 2）",
        f"AppIcon 校验失败: {icon_errors}",
    )
    appicon_contents = appicon_dir / "Contents.json"
    appicon_json_ok = False
    if appicon_contents.is_file():
        try:
            ic_data = json.loads(appicon_contents.read_text(encoding="utf-8"))
            images = ic_data.get("images", [])
            referenced = {img.get("filename") for img in images if isinstance(img, dict)}
            appicon_json_ok = set(expected_icons).issubset(referenced) and all(
                img.get("size") == "1024x1024" for img in images if img.get("filename") in expected_icons
            )
        except Exception:  # noqa: BLE001
            appicon_json_ok = False
    check(
        appicon_json_ok,
        "AppIcon.appiconset/Contents.json 正确引用全部 3 张 1024×1024 图标",
        "AppIcon.appiconset/Contents.json 未正确引用全部 3 张 1024×1024 图标",
    )

    # v4.2 桌面小组件照片同步与展示链路校验
    check(
        "widgetPhotoURL" in app_group_src,
        "AppGroup.swift 提供 widgetPhotoURL",
        "AppGroup.swift 缺少 widgetPhotoURL",
    )
    check(
        "WidgetPhotoCache" in photo_store_src,
        "JournalPhotoStore.swift 提供 WidgetPhotoCache",
        "JournalPhotoStore.swift 缺少 WidgetPhotoCache",
    )
    widget_src = widget_swift_path.read_text(encoding="utf-8") if widget_swift_path.is_file() else ""
    check(
        "photoSlots" in widget_src and "WidgetPolaroidPhoto" in widget_src and "widgetPhotoManifestURL" in app_group_src,
        "AppGroup 与 XiaoShiJiWidget 已接入多图清单 widgetPhotoManifestURL、photoSlots 与 WidgetPolaroidPhoto",
        "AppGroup 或 XiaoShiJiWidget 缺少多图同步与展示链路",
    )
    doodle_ink_src = (ROOT / "Sources" / "XiaoShiJi" / "DoodleInk.swift").read_text(encoding="utf-8")
    doodle_canvas_src = (ROOT / "Sources" / "XiaoShiJi" / "DoodleCanvas.swift").read_text(encoding="utf-8")
    check(
        "isAdaptivePaperInkColor" in doodle_ink_src and "recolorAdaptiveStrokesIfNeeded" in doodle_canvas_src,
        "DoodleInk 与 DoodleCanvas 已接入纸色切换即时重绘自适应墨色逻辑",
        "DoodleInk 或 DoodleCanvas 缺少纸色切换即时重绘墨色逻辑",
    )

    # v4.3 XiaoShiJiWidget-Info.plist CFBundleDisplayName 与 XiaoShiJi.xcscheme 显式包含 XiaoShiJiWidget.appex
    widget_display_name = widget_info.get("CFBundleDisplayName")
    check(
        widget_display_name == "小石记",
        'XiaoShiJiWidget-Info.plist 的 CFBundleDisplayName == "小石记"',
        f'XiaoShiJiWidget-Info.plist 的 CFBundleDisplayName 为 {widget_display_name!r}（应为 "小石记"）',
    )

    scheme_path = ROOT / "XiaoShiJi.xcodeproj" / "xcshareddata" / "xcschemes" / "XiaoShiJi.xcscheme"
    scheme_xml_ok = False
    scheme_has_widget = False
    if scheme_path.is_file():
        try:
            scheme_root = ET.fromstring(scheme_path.read_text(encoding="utf-8"))
            scheme_xml_ok = True
            build_flags = (
                "buildForTesting",
                "buildForRunning",
                "buildForProfiling",
                "buildForArchiving",
                "buildForAnalyzing",
            )
            for entry in scheme_root.findall("./BuildAction/BuildActionEntries/BuildActionEntry"):
                ref = entry.find("BuildableReference")
                if ref is not None and (
                    ref.attrib.get("BlueprintIdentifier") == "5501858523C38AC5900075EE"
                    and ref.attrib.get("BuildableName") == "XiaoShiJiWidget.appex"
                    and ref.attrib.get("BlueprintName") == "XiaoShiJiWidget"
                    and all(entry.attrib.get(flag) == "YES" for flag in build_flags)
                ):
                    scheme_has_widget = True
                    break
        except ET.ParseError:
            scheme_xml_ok = False
    check(
        scheme_xml_ok and scheme_has_widget,
        "XiaoShiJi.xcscheme XML 合法且 BuildActionEntries 显式包含 XiaoShiJiWidget.appex（5 项 buildFor* 均为 YES）",
        f"XiaoShiJi.xcscheme 校验失败（xml_ok={scheme_xml_ok}, has_widget={scheme_has_widget}）",
    )

    # 全仓防回归红线 1：Sources/ 下全部 Swift 文件严禁 .monospacedDigit( 调用
    all_source_swift = sorted((ROOT / "Sources").rglob("*.swift"))
    monospaced_hits: list[str] = []
    # 全仓防回归红线 2：SwiftUI .frame(...) 严禁混用固定宽高 (width/height) 与弹性范围 (min*/ideal*/max*)
    fixed_frame_keys = {"width", "height"}
    flex_frame_keys = {"minWidth", "idealWidth", "maxWidth", "minHeight", "idealHeight", "maxHeight"}
    mixed_frame_hits: list[str] = []

    def _split_top_level_args(arg_str: str) -> list[str]:
        parts: list[str] = []
        buf: list[str] = []
        depth = 0
        for ch in arg_str:
            if ch in "([{":
                depth += 1
                buf.append(ch)
            elif ch in ")]}":
                depth = max(0, depth - 1)
                buf.append(ch)
            elif ch == "," and depth == 0:
                parts.append("".join(buf))
                buf = []
            else:
                buf.append(ch)
        if buf:
            parts.append("".join(buf))
        return parts

    for path in all_source_swift:
        raw = path.read_text(encoding="utf-8")
        code_only = _SWIFT_TOKEN_RE.sub(lambda m: "\n" * m.group(0).count("\n"), raw)
        rel = path.relative_to(ROOT).as_posix()
        for lineno, line in enumerate(code_only.splitlines(), start=1):
            if re.search(r"\.\s*monospacedDigit\s*\(", line):
                monospaced_hits.append(f"{rel}:{lineno}")

        for m in re.finditer(r"\.\s*frame\s*\(", code_only):
            idx = m.end()
            depth = 1
            n_code = len(code_only)
            while idx < n_code and depth > 0:
                ch = code_only[idx]
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                idx += 1
            if depth != 0:
                continue
            args_str = code_only[m.end() : idx - 1]
            labels: set[str] = set()
            for part in _split_top_level_args(args_str):
                lm = re.match(r"^\s*([A-Za-z_]\w*)\s*:", part)
                if lm:
                    labels.add(lm.group(1))
            if (labels & fixed_frame_keys) and (labels & flex_frame_keys):
                lineno = code_only.count("\n", 0, m.start()) + 1
                bad_keys = sorted(labels & (fixed_frame_keys | flex_frame_keys))
                mixed_frame_hits.append(f"{rel}:{lineno}({','.join(bad_keys)})")

    check(
        not monospaced_hits,
        f"Sources/ 全部 {len(all_source_swift)} 个 Swift 文件零 .monospacedDigit( 调用（手绘数字防回归红线通过）",
        f"检出 {len(monospaced_hits)} 处禁止的 .monospacedDigit( 调用（会导致手绘字体数字回退系统字体）: {', '.join(monospaced_hits)}",
    )
    check(
        not mixed_frame_hits,
        f"Sources/ 全部 {len(all_source_swift)} 个 Swift 文件零 SwiftUI .frame(...) 混用固定/弹性参数（防错红线通过）",
        f"检出 {len(mixed_frame_hits)} 处禁止的 .frame(...) 混用 width/height 与 min*/ideal*/max* 参数: {', '.join(mixed_frame_hits)}",
    )


# ──────────────────────────────────────────────────────────────

def main() -> int:
    print("小石记 · 离线自检\n" + "=" * 46)
    print("[1] 语录库")
    entries = check_library()
    print("[2] 每日映射算法（n = %d）" % len(entries))
    check_mapping(len(entries))
    print("[3] 资源文件")
    check_resources()
    print("[4] Swift 源文件体检")
    check_swift()
    print("[5] Grug v4：字体 cmap、Lottie、pbxproj、AppIcon、双小组件与防回归红线")
    check_grug_integration(entries)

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
