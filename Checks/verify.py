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
        check("已涂鸦" in text, f"{label} 有「已涂鸦」标记", f"{label} 缺少「已涂鸦」标记")
        check("setDoodle(" in text, f"{label} 经 WisdomRepository 保存涂鸦", f"{label} 没有调用 WisdomRepository.setDoodle")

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

        # 3~4 套纸张主题：数 ShareCardTheme 的 case 数量
        theme_block = card_view_src.split("enum ShareCardTheme", 1)[-1].split("var id", 1)[0]
        case_count = len(re.findall(r"^\s*case\s+\w+", theme_block, flags=re.M))
        check(
            3 <= case_count <= 4,
            f"分享卡片有 {case_count} 套纸张主题",
            f"分享卡片纸张主题数量不对（{case_count} 套，应为 3~4 套）",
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

    # Info.plist：存相册的用途说明
    info = plistlib.loads((ROOT / "Resources" / "XiaoShiJi-Info.plist").read_bytes())
    photo_desc = info.get("NSPhotoLibraryAddUsageDescription", "")
    check(
        isinstance(photo_desc, str) and len(photo_desc.strip()) > 0,
        "Info.plist 有 NSPhotoLibraryAddUsageDescription 中文说明",
        "Info.plist 缺少 NSPhotoLibraryAddUsageDescription",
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
