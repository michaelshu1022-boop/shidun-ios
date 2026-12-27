//
//  GrugFont.swift
//  小石记 · XiaoShiJi
//
//  手绘字体与语义排版体系（GrugHandSC：小赖字体 Xiaolai-Regular 中文手写体 + Gaegu-Bold Grug 风格拉丁/数字融合子集，SIL OFL 1.1）。
//  浓重圆头签字笔手写质感，中英数字 1:1 贴合 Grug 原版高瘦略歪的手绘笔触。
//  只依赖 SwiftUI 与 CoreText（绝不引入 UIKit），主 App 与小组件共用，完整支持 Dynamic Type 与 Swift 5.9/6 严格并发。
//  字体未注册或资源缺失时自动回退到圆体系统语义字阶，绝不崩溃。
//

import CoreText
import SwiftUI

// MARK: - 语义排版角色

/// 小石记全应用的语义字阶角色（主 App、手绘状态栏与桌面/锁屏小组件共用）。
public enum GrugTextRole: String, CaseIterable, Sendable {
    /// 欢迎页 / 封面超大标题（32pt）。
    case hero
    /// 今日主语录（短/常规句，≤ 22 字，27pt）。
    case statement
    /// 今日主语录紧凑版（长句 > 22 字或窄屏，22pt）。
    case statementCompact
    /// 页面标题（石匣、提醒、设置、详情等，22pt）。
    case title
    /// 小节标题（我的随感、分组标题等，18pt）。
    case sectionTitle
    /// 常规正文与主要操作文案（16pt）。
    case body
    /// 个人随感 / 轻量手写笔记（15pt）。
    case note
    /// 次要说明、日期与辅助提示（13pt）。
    case caption
    /// 分类印记、标签、胶囊按钮与底栏标签（12pt）。
    case label
    /// 极小落款、角标与次级注释（11pt）。
    case micro
    /// 手绘状态栏实时时钟与电量数字（13pt，固定尺寸手绘数字；不使用等宽数字修饰器防止回退系统字体）。
    case statusBar
    /// 桌面小号小组件语录（16pt）。
    case widgetSmall
    /// 桌面中号小组件语录（18pt）。
    case widgetMedium
    /// 桌面大号小组件语录（22pt）。
    case widgetLarge
    /// 锁屏矩形 / 内联小组件语录（13.5pt）。
    case lockScreen

    /// 该字阶对应的排版度量（基准字号、行距、字距）。
    public var metrics: GrugTypographyMetrics {
        switch self {
        case .hero:
            return GrugTypographyMetrics(pointSize: 32, lineSpacing: 10, tracking: 0.5)
        case .statement:
            return GrugTypographyMetrics(pointSize: 27, lineSpacing: 9, tracking: 0.4)
        case .statementCompact:
            return GrugTypographyMetrics(pointSize: 22, lineSpacing: 8, tracking: 0.3)
        case .title:
            return GrugTypographyMetrics(pointSize: 22, lineSpacing: 6, tracking: 0.3)
        case .sectionTitle:
            return GrugTypographyMetrics(pointSize: 18, lineSpacing: 5, tracking: 0.2)
        case .body:
            return GrugTypographyMetrics(pointSize: 16, lineSpacing: 6, tracking: 0.2)
        case .note:
            return GrugTypographyMetrics(pointSize: 15, lineSpacing: 6, tracking: 0.2)
        case .caption:
            return GrugTypographyMetrics(pointSize: 13, lineSpacing: 4, tracking: 0.2)
        case .label:
            return GrugTypographyMetrics(pointSize: 12, lineSpacing: 3, tracking: 0.4)
        case .micro:
            return GrugTypographyMetrics(pointSize: 11, lineSpacing: 2, tracking: 0.3)
        case .statusBar:
            return GrugTypographyMetrics(pointSize: 13, lineSpacing: 0, tracking: 0.2)
        case .widgetSmall:
            return GrugTypographyMetrics(pointSize: 16, lineSpacing: 4, tracking: 0.2)
        case .widgetMedium:
            return GrugTypographyMetrics(pointSize: 18, lineSpacing: 5, tracking: 0.2)
        case .widgetLarge:
            return GrugTypographyMetrics(pointSize: 22, lineSpacing: 6, tracking: 0.3)
        case .lockScreen:
            return GrugTypographyMetrics(pointSize: 13.5, lineSpacing: 3, tracking: 0.15)
        }
    }

    /// 供 Dynamic Type 缩放参考的系统语义文本样式。
    public var relativeTextStyle: Font.TextStyle {
        switch self {
        case .hero:
            return .largeTitle
        case .statement:
            return .title
        case .statementCompact, .title:
            return .title2
        case .sectionTitle, .widgetMedium:
            return .headline
        case .body:
            return .body
        case .note, .widgetSmall:
            return .callout
        case .caption, .statusBar, .lockScreen:
            return .footnote
        case .label:
            return .caption
        case .micro:
            return .caption2
        case .widgetLarge:
            return .title3
        }
    }

    /// 基准字号（pt）。
    public var pointSize: CGFloat { metrics.pointSize }

    /// 推荐行距（pt）。
    public var lineSpacing: CGFloat { metrics.lineSpacing }

    /// 推荐字距（pt）。
    public var tracking: CGFloat { metrics.tracking }

    /// 该角色对应的 SwiftUI 字体（自动支持 Dynamic Type，缺失时安全回退）。
    public var font: Font {
        GrugFont.font(for: self)
    }
}

/// 单个字阶的排版参数（值类型，并发安全）。
public struct GrugTypographyMetrics: Hashable, Sendable {
    public let pointSize: CGFloat
    public let lineSpacing: CGFloat
    public let tracking: CGFloat

    public init(pointSize: CGFloat, lineSpacing: CGFloat, tracking: CGFloat) {
        self.pointSize = pointSize
        self.lineSpacing = lineSpacing
        self.tracking = tracking
    }
}

// MARK: - GrugFont 主入口

/// 小石记手绘字体系统（采用 computed `static var` 兼容 Xcode 15.4 / Swift 5.9-6 严格并发检查）。
public enum GrugFont {

    // MARK: 字体注册元数据

    /// 字体真实 PostScript Name（取自 TTF `name` 表 NameID 6，用于 `Font.custom`）。
    public static let postScriptName: String = "GrugHandSC-Regular"

    /// 字体家族名称（取自 TTF `name` 表 NameID 1）。
    public static let familyName: String = "GrugHandSC"

    /// 字体资源基名（不含扩展名）。
    public static let fontResourceName: String = "GrugHandSC"

    /// 字体资源扩展名。
    public static let fontResourceExtension: String = "ttf"

    /// 字体完整文件名。
    public static let fontFileName: String = "GrugHandSC.ttf"

    /// 供主 App 与小组件 Info.plist `UIAppFonts` 注册使用的字体文件名列表。
    public static let registeredFontFileNames: [String] = [
        "GrugHandSC.ttf"
    ]

    /// 语录切换紧凑字号的字数阈值（超过 22 字使用 `statementCompact`）。
    public static let statementCompactThreshold: Int = 22

    /// 在 `Bundle.main` 中按 `""` / `"Fonts"` / `"Resources/Fonts"` 顺序查找手绘字体文件 URL。
    private static var bundledFontURL: URL? {
        if let url = Bundle.main.url(forResource: fontResourceName, withExtension: fontResourceExtension) {
            return url
        }
        if let url = Bundle.main.url(
            forResource: fontResourceName,
            withExtension: fontResourceExtension,
            subdirectory: "Fonts"
        ) {
            return url
        }
        if let url = Bundle.main.url(
            forResource: fontResourceName,
            withExtension: fontResourceExtension,
            subdirectory: "Resources/Fonts"
        ) {
            return url
        }
        return nil
    }

    /// 通过 `static let`（底层 `dispatch_once`）保证进程内线程安全且仅执行一次 CoreText 注册。
    private static let _registered: Bool = {
        guard let url = bundledFontURL else {
            return false
        }
        // Info.plist 若已通过 UIAppFonts 完成注册，跳过重复调用以消除控制台 GSFont 警告。
        let descriptor = CTFontDescriptorCreateWithNameAndSize(postScriptName as CFString, 12)
        let mandatoryAttributes = Set([kCTFontNameAttribute as String]) as CFSet
        if CTFontDescriptorCreateMatchingFontDescriptor(descriptor, mandatoryAttributes) != nil {
            return true
        }
        _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return true
    }()

    /// 确保手绘字体已在当前进程（主 App、Widget 扩展或 Xcode Preview）向 CoreText 注册（线程安全、幂等）。
    public static func registerIfNeeded() {
        _ = _registered
    }

    /// 检查当前运行目标的 Bundle 中是否已打包手绘字体资源（兼容扁平拷贝与 `Fonts/` 目录引用）。
    public static var isFontResourceBundled: Bool {
        bundledFontURL != nil
    }

    // MARK: 通用构造方法

    /// 构造支持 Dynamic Type 的手绘字体；若资源未打入 Bundle，优雅回退至圆体系统语义字阶。
    public static func custom(
        size: CGFloat,
        relativeTo textStyle: Font.TextStyle = .body
    ) -> Font {
        registerIfNeeded()
        guard isFontResourceBundled else {
            return Font.system(textStyle, design: .rounded)
        }
        return Font.custom(postScriptName, size: size, relativeTo: textStyle)
    }

    /// 构造固定尺寸的手绘字体（适用于状态栏、圆形锁屏小组件等严格受限区域）；缺失时安全回退。
    public static func fixed(size: CGFloat) -> Font {
        registerIfNeeded()
        guard isFontResourceBundled else {
            return Font.system(size: size, weight: .regular, design: .rounded)
        }
        return Font.custom(postScriptName, fixedSize: size)
    }

    /// 按语义角色构造字体（严禁对自定义字体叠加等宽数字修饰器，避免 SwiftUI 静默回退至 SF Pro）。
    public static func font(for role: GrugTextRole) -> Font {
        switch role {
        case .statusBar:
            return fixed(size: role.pointSize)
        default:
            return custom(size: role.pointSize, relativeTo: role.relativeTextStyle)
        }
    }

    /// 查询语义角色的排版度量。
    public static func metrics(for role: GrugTextRole) -> GrugTypographyMetrics {
        role.metrics
    }

    /// 查询语义角色的推荐行距（pt）。
    public static func lineSpacing(for role: GrugTextRole) -> CGFloat {
        role.lineSpacing
    }

    /// 查询语义角色的推荐字距（pt）。
    public static func tracking(for role: GrugTextRole) -> CGFloat {
        role.tracking
    }

    /// 根据语录字数自动选择合适的语录字阶角色（≤ 22 字用 `.statement`，否则 `.statementCompact`）。
    public static func statementRole(for text: String) -> GrugTextRole {
        text.count <= statementCompactThreshold ? .statement : .statementCompact
    }

    /// 根据语录字数自动返回合适的主语录字体。
    public static func statementFont(for text: String) -> Font {
        font(for: statementRole(for: text))
    }

    // MARK: 完整语义字体层级（computed static var，零并发警告）

    /// 欢迎页 / 封面超大标题（32pt，相对 `.largeTitle` 缩放）。
    public static var hero: Font { font(for: .hero) }

    /// 今日主语录（27pt，相对 `.title` 缩放）。
    public static var statement: Font { font(for: .statement) }

    /// 今日主语录紧凑版（22pt，相对 `.title2` 缩放）。
    public static var statementCompact: Font { font(for: .statementCompact) }

    /// 页面标题（22pt，相对 `.title2` 缩放）。
    public static var title: Font { font(for: .title) }

    /// 小节标题（18pt，相对 `.headline` 缩放）。
    public static var sectionTitle: Font { font(for: .sectionTitle) }

    /// 常规正文（16pt，相对 `.body` 缩放）。
    public static var body: Font { font(for: .body) }

    /// 个人随感 / 笔记（15pt，相对 `.callout` 缩放）。
    public static var note: Font { font(for: .note) }

    /// 次要说明 / 日期（13pt，相对 `.footnote` 缩放）。
    public static var caption: Font { font(for: .caption) }

    /// 印记 / 分类标签 / 胶囊按钮（12pt，相对 `.caption` 缩放）。
    public static var label: Font { font(for: .label) }

    /// 极小角标 / 落款（11pt，相对 `.caption2` 缩放）。
    public static var micro: Font { font(for: .micro) }

    /// 手绘状态栏时钟与电量（13pt，固定尺寸手绘数字）。
    public static var statusBar: Font { font(for: .statusBar) }

    /// 桌面小号小组件语录（16pt，相对 `.callout` 缩放）。
    public static var widgetSmall: Font { font(for: .widgetSmall) }

    /// 桌面中号小组件语录（18pt，相对 `.headline` 缩放）。
    public static var widgetMedium: Font { font(for: .widgetMedium) }

    /// 桌面大号小组件语录（22pt，相对 `.title3` 缩放）。
    public static var widgetLarge: Font { font(for: .widgetLarge) }

    /// 锁屏小组件语录（13.5pt，相对 `.footnote` 缩放）。
    public static var lockScreen: Font { font(for: .lockScreen) }
}

// MARK: - View 排版辅助修饰器

/// 一次性应用手绘字阶、行距与字距的轻量修饰器。
public struct GrugTextStyleModifier: ViewModifier {

    public let role: GrugTextRole

    public init(role: GrugTextRole) {
        self.role = role
    }

    public func body(content: Content) -> some View {
        let metrics = role.metrics
        content
            .font(role.font)
            .lineSpacing(metrics.lineSpacing)
            .tracking(metrics.tracking)
    }
}

public extension View {

    /// 应用完整的 Grug 手绘语义排版（字体 + 行距 + 字距），自动支持 Dynamic Type。
    func grugText(_ role: GrugTextRole) -> some View {
        modifier(GrugTextStyleModifier(role: role))
    }

    /// 根据语录长度自动应用 `.statement` 或 `.statementCompact` 的完整手绘排版。
    func grugStatement(for text: String) -> some View {
        modifier(GrugTextStyleModifier(role: GrugFont.statementRole(for: text)))
    }
}
