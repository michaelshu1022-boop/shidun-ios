//
//  Wisdom.swift
//  小石记 · XiaoShiJi
//
//  一条语录与它所属的那个粗分类。
//  这里只放「形状」，内容在同目录的 WisdomLibrary.swift。
//

import Foundation

/// 语录的粗分类。只用来在「石匣」里做筛选，不参与每日映射。
public enum WisdomTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case action
    case mood
    case selfKindMy = "self"
    case rest
    case bond
    case days
    case step
    case humor

    public var id: String { rawValue }

    /// 给人看的中文名。
    public var title: String {
        switch self {
        case .action: return "动手"
        case .mood: return "心气"
        case .selfKindMy: return "待己"
        case .rest: return "歇息"
        case .bond: return "相处"
        case .days: return "日子"
        case .step: return "慢进"
        case .humor: return "自嘲"
        }
    }
}

/// 一条语录。`id` 与它在语录库里的位置一致（0 开始），用于稳定映射与本地存储关联。
public struct Wisdom: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let text: String
    public let theme: WisdomTheme
    /// 面向日常阅读的暖心白话小注（四书五经条目附带，生活小句可为 `nil`）。
    public let gloss: String?
    /// 典籍出处（如 `《论语》`、`《大学》`、`《诗经》`；生活小句为 `nil`）。
    public let source: String?

    public init(
        id: Int,
        text: String,
        theme: WisdomTheme,
        gloss: String? = nil,
        source: String? = nil
    ) {
        self.id = id
        self.text = text
        self.theme = theme
        self.gloss = gloss
        self.source = source
    }

    /// 兜底用：语录库为空（不应发生）时也不让界面崩。
    public static let placeholder = Wisdom(
        id: -1,
        text: "苟日新，日日新，又日新。",
        theme: .action,
        gloss: "每天比昨天清爽一点，日子就活起来了。",
        source: "《大学》"
    )
}
