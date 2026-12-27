//
//  AppGroup.swift
//  小石记 · XiaoShiJi
//
//  App 与桌面小组件共用的「同一个口袋」：App Group 容器。
//  只有这个常量里的值需要和 Resources/XiaoShiJi.entitlements 保持一致。
//

import Foundation
import OSLog
#if canImport(WidgetKit)
import WidgetKit
#endif

public enum AppGroup {
    /// 与 Resources/XiaoShiJi.entitlements 里的默认 application-groups 保持一致。
    public static let identifier = "group.com.example.xiaoshiji"

    private static let logger = Logger(subsystem: "com.example.xiaoshiji", category: "AppGroup")
    private static let doodleFallbackKey = "xiaoshiji.widgetDoodleFallback.v1"
    private static let photosFallbackKey = "xiaoshiji.widgetPhotosFallback.v1"

    private struct ContainerEntry: Sendable {
        let identifier: String
        let url: URL
    }

    private struct ResolvedGroup: Sendable {
        let candidates: [String]
        let activeIdentifier: String
        let containerURL: URL?
        let accessibleContainers: [ContainerEntry]
    }

    /// 进程生命周期内只解析一次 App Group，避免反复读取 `embedded.mobileprovision` 或执行 `FileManager.containerURL` 系统调用。
    private static let resolved: ResolvedGroup = resolveOnce()

    /// 候选 App Group 列表（按优先级）：
    /// 1. 真机签名包内 `embedded.mobileprovision` 实际授权的 `com.apple.security.application-groups`；
    /// 2. `Info.plist` 中显式配置的 `XiaoShiJiAppGroupIdentifier`；
    /// 3. 默认约定的 `group.com.example.xiaoshiji`（优先于 Bundle ID 推测值，防止模拟器因主 App 与小组件 Bundle ID 前缀/后缀微差而被分配到两个不同容器）；
    /// 4. 基于共享基础 Bundle ID 推导的 `group.<base>` 兜底。
    public static var candidateIdentifiers: [String] {
        resolved.candidates
    }

    /// 实际生效的 App Group 标识（优先返回系统真正授权了共享容器的那一个）。
    public static var activeIdentifier: String {
        resolved.activeIdentifier
    }

    /// 共享的磁盘目录，缓存首次解析结果，不存在时返回 nil。
    public static var containerURL: URL? {
        resolved.containerURL
    }

    /// 所有当前进程可访问的候选共享容器目录（主容器在前），用于小组件读盘时跨历史容器无缝兜底。
    public static var accessibleContainerURLs: [URL] {
        resolved.accessibleContainers.map(\.url)
    }

    /// 当前运行环境是否具备可用的共享 App Group 容器。
    public static var isSharedContainerAvailable: Bool {
        resolved.containerURL != nil
    }

    /// 共享的 UserDefaults（小组件读今日语录、读偏好、兜底读照片与涂鸦都用它）。
    /// 仅在 App Group 容器真正可用时才使用 suiteName，避免无权限时写入被静默丢弃。
    public static var defaults: UserDefaults {
        if resolved.containerURL != nil, let shared = UserDefaults(suiteName: resolved.activeIdentifier) {
            return shared
        }
        return .standard
    }

    private static func resolveOnce() -> ResolvedGroup {
        var list: [String] = []
        func appendUnique(_ raw: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !list.contains(trimmed) else { return }
            list.append(trimmed)
        }

        // 1. 真机签名包：直接读取 embedded.mobileprovision 中的真实 application-groups 授权列表
        for group in provisionedAppGroups() {
            appendUnique(group)
        }

        // 2. 显式 Info.plist 配置项（如团队定制）
        if let configured = Bundle.main.object(forInfoDictionaryKey: "XiaoShiJiAppGroupIdentifier") as? String {
            appendUnique(configured)
        }

        // 3. 工程默认 App Group（与 Resources/XiaoShiJi.entitlements 一致）
        // 必须在 Bundle ID 启发式推导之前：iOS 模拟器对任意字符串都会创建独立目录，
        // 优先使用固定常量可保证主 App 与 Widget Extension 100% 命中同一个共享目录。
        appendUnique(identifier)

        // 4. 兜底：基于共享基础 Bundle ID 推导（仅在真机更换了 Bundle ID 且无法读取描述文件时兜底）
        if let base = baseBundleIdentifier {
            appendUnique("group.\(base)")
            appendUnique("group.\(base).shared")
        }

        let fm = FileManager.default
        var accessible: [ContainerEntry] = []
        var seenPaths = Set<String>()
        for candidate in list {
            if let url = fm.containerURL(forSecurityApplicationGroupIdentifier: candidate) {
                let standardized = url.standardizedFileURL.path
                if seenPaths.insert(standardized).inserted {
                    accessible.append(ContainerEntry(identifier: candidate, url: url))
                }
            }
        }

        let primary = accessible.first
        let activeID = primary?.identifier ?? identifier
        logger.debug("Resolved AppGroup activeIdentifier=\(activeID, privacy: .public) available=\(primary != nil, privacy: .public) accessibleCount=\(accessible.count, privacy: .public)")

        return ResolvedGroup(
            candidates: list,
            activeIdentifier: activeID,
            containerURL: primary?.url,
            accessibleContainers: accessible
        )
    }

    /// 从签名包内 `embedded.mobileprovision` 提取实际签入的 `com.apple.security.application-groups`。
    /// 模拟器构建不含描述文件，会直接返回空数组。
    private static func provisionedAppGroups() -> [String] {
        guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let rawData = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return []
        }

        let startMarker = Data("<plist".utf8)
        let endMarker = Data("</plist>".utf8)
        guard let startRange = rawData.range(of: startMarker),
              let endRange = rawData.range(of: endMarker, in: startRange.lowerBound..<rawData.endIndex) else {
            return []
        }

        let plistData = rawData.subdata(in: startRange.lowerBound..<endRange.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else {
            return []
        }

        return groups.compactMap { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
    }

    /// 主 App 与 Widget Extension 共享的基础 Bundle ID：
    /// 若当前为 `.appex` 扩展进程，自动剥离末段组件（兼容 `.widget`、`.XiaoShiJiWidget`、`.WidgetExtension` 等任意命名）。
    private static var baseBundleIdentifier: String? {
        guard let raw = Bundle.main.bundleIdentifier, !raw.isEmpty else { return nil }
        if Bundle.main.bundlePath.hasSuffix(".appex"),
           let lastDot = raw.lastIndex(of: ".") {
            let prefix = String(raw[..<lastDot])
            if !prefix.isEmpty {
                return prefix
            }
        }
        let lower = raw.lowercased()
        let suffixes = [".xiaoshijiwidget", ".widgetextension", ".widget"]
        for suffix in suffixes {
            if lower.hasSuffix(suffix) {
                let endIdx = raw.index(raw.endIndex, offsetBy: -suffix.count)
                let base = String(raw[..<endIdx])
                if !base.isEmpty { return base }
            }
        }
        return raw
    }

    /// 共享给桌面小组件展示的今日涂鸦轻量 PNG 路径（不把 SwiftData/PencilKit 拖进小组件）。
    public static func widgetDoodleURL(dayNumber: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return widgetDoodleURL(dayNumber: dayNumber, in: base)
    }

    public static func widgetDoodleURL(dayNumber: Int, in base: URL) -> URL {
        base
            .appendingPathComponent("WidgetDoodles", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber).png")
    }

    /// 查找指定日期已存在的涂鸦 PNG（优先主容器，缺失时回退检查其余可访问候选容器）。
    public static func existingWidgetDoodleURL(dayNumber: Int) -> URL? {
        let fm = FileManager.default
        for entry in resolved.accessibleContainers {
            let candidate = widgetDoodleURL(dayNumber: dayNumber, in: entry.url)
            if fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    /// 桌面小组件单日最多展示的照片张数（兼顾多图拼贴与 WidgetKit 低内存安全）。
    public static let maxWidgetPhotosPerDay: Int = 4

    /// 共享给桌面小组件展示的当日照片轻量 JPEG 路径（兼容旧版单图路径）。
    public static func widgetPhotoURL(dayNumber: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return widgetPhotoURL(dayNumber: dayNumber, in: base)
    }

    public static func widgetPhotoURL(dayNumber: Int, in base: URL) -> URL {
        base
            .appendingPathComponent("WidgetPhotos", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber).jpg")
    }

    /// 共享给桌面小组件展示的当日多图轻量 JPEG 路径（最长边 ≤ 340px，单张 ≤ 45KB）。
    public static func widgetPhotoURL(dayNumber: Int, index: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return widgetPhotoURL(dayNumber: dayNumber, index: index, in: base)
    }

    public static func widgetPhotoURL(dayNumber: Int, index: Int, in base: URL) -> URL {
        base
            .appendingPathComponent("WidgetPhotos", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber)-\(index).jpg")
    }

    /// 共享给桌面小组件的当日多图排布清单路径（记录总张数与每张照片的归一化位置/倾角/散落态）。
    public static func widgetPhotoManifestURL(dayNumber: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return widgetPhotoManifestURL(dayNumber: dayNumber, in: base)
    }

    public static func widgetPhotoManifestURL(dayNumber: Int, in base: URL) -> URL {
        base
            .appendingPathComponent("WidgetPhotos", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber)-manifest.json")
    }

    // MARK: - UserDefaults 双通道兜底（防止真机文件保护属性导致 chronod 读盘失败）

    private static let doodleColorModeKey = "xiaoshiji.widgetDoodleColorMode.v1"
    private static let doodleCanvasRectKey = "xiaoshiji.widgetDoodleCanvasRect.v1"
    private static let lastStageSizeKey = "xiaoshiji.widgetLastStageSize.v1"

    private struct WidgetDoodleColorModePayload: Codable, Sendable {
        let dayNumber: Int
        let hasCustomColors: Bool
    }

    private struct WidgetDoodleCanvasRectPayload: Codable, Sendable {
        let dayNumber: Int
        let rect: WidgetDoodleCanvasRect
    }

    private struct WidgetStageSizePayload: Codable, Sendable {
        let width: Double
        let height: Double
    }

    private struct WidgetDoodleFallbackPayload: Codable, Sendable {
        let dayNumber: Int
        let pngData: Data
        let hasCustomColors: Bool?
        let canvasRect: WidgetDoodleCanvasRect?
    }

    private struct WidgetPhotosFallbackPayload: Codable, Sendable {
        let dayNumber: Int
        let manifest: WidgetPhotoManifest
        let imagesByIndex: [Int: Data]
    }

    /// 持久化主屏最近一次实际创作舞台尺寸（pt），确保涂鸦与照片在小组件里拥有 1:1 对齐的原始坐标系。
    public static func saveLastStageSize(width: Double, height: Double) {
        guard width.isFinite, height.isFinite, width > 40, height > 40 else { return }
        guard resolved.containerURL != nil else { return }
        let payload = WidgetStageSizePayload(width: width, height: height)
        if let encoded = try? JSONEncoder().encode(payload) {
            defaults.set(encoded, forKey: lastStageSizeKey)
        }
    }

    /// 读取最近一次主屏创作舞台尺寸（pt）。
    public static func loadLastStageSize() -> (width: Double, height: Double)? {
        for store in readableDefaultsSuites() {
            if let raw = store.data(forKey: lastStageSizeKey),
               let payload = try? JSONDecoder().decode(WidgetStageSizePayload.self, from: raw),
               payload.width.isFinite, payload.height.isFinite,
               payload.width > 40, payload.height > 40 {
                return (payload.width, payload.height)
            }
        }
        return nil
    }

    /// 记录当日涂鸦是否包含用户主动挑选的彩墨笔画（用于桌面小组件决定原色渲染还是随纸面模板着色）。
    public static func setWidgetDoodleHasCustomColors(_ hasCustomColors: Bool, dayNumber: Int) {
        guard resolved.containerURL != nil else { return }
        let payload = WidgetDoodleColorModePayload(dayNumber: dayNumber, hasCustomColors: hasCustomColors)
        if let encoded = try? JSONEncoder().encode(payload) {
            defaults.set(encoded, forKey: doodleColorModeKey)
        }
    }

    /// 读取指定日期的涂鸦是否包含彩墨笔画。
    public static func widgetDoodleHasCustomColors(dayNumber: Int) -> Bool {
        for store in readableDefaultsSuites() {
            if let raw = store.data(forKey: doodleColorModeKey),
               let payload = try? JSONDecoder().decode(WidgetDoodleColorModePayload.self, from: raw),
               payload.dayNumber == dayNumber {
                return payload.hasCustomColors
            }
            if let raw = store.data(forKey: doodleFallbackKey),
               let payload = try? JSONDecoder().decode(WidgetDoodleFallbackPayload.self, from: raw),
               payload.dayNumber == dayNumber,
               let flag = payload.hasCustomColors {
                return flag
            }
        }
        return false
    }

    /// 记录或清空当日涂鸦在主屏统一画布中的精确坐标矩形，供小组件 1:1 还原涂鸦与拍立得照片的相对位置。
    public static func setWidgetDoodleCanvasRect(_ rect: WidgetDoodleCanvasRect?, dayNumber: Int) {
        guard resolved.containerURL != nil else { return }
        let store = defaults
        if let rect, rect.isValid {
            let payload = WidgetDoodleCanvasRectPayload(dayNumber: dayNumber, rect: rect)
            if let encoded = try? JSONEncoder().encode(payload) {
                store.set(encoded, forKey: doodleCanvasRectKey)
            }
        } else if let existingRaw = store.data(forKey: doodleCanvasRectKey),
                  let existing = try? JSONDecoder().decode(WidgetDoodleCanvasRectPayload.self, from: existingRaw),
                  existing.dayNumber == dayNumber {
            store.removeObject(forKey: doodleCanvasRectKey)
        }
    }

    /// 读取指定日期涂鸦在主屏统一画布中的精确坐标矩形。
    public static func widgetDoodleCanvasRect(dayNumber: Int) -> WidgetDoodleCanvasRect? {
        for store in readableDefaultsSuites() {
            if let raw = store.data(forKey: doodleCanvasRectKey),
               let payload = try? JSONDecoder().decode(WidgetDoodleCanvasRectPayload.self, from: raw),
               payload.dayNumber == dayNumber,
               payload.rect.isValid {
                return payload.rect
            }
            if let raw = store.data(forKey: doodleFallbackKey),
               let payload = try? JSONDecoder().decode(WidgetDoodleFallbackPayload.self, from: raw),
               payload.dayNumber == dayNumber,
               let rect = payload.canvasRect,
               rect.isValid {
                return rect
            }
        }
        return nil
    }

    /// 写入或清空当日涂鸦 PNG 的共享 UserDefaults 兜底副本（仅保留最新一天，体积约 10–35KB）。
    public static func saveWidgetDoodleFallback(
        _ pngData: Data?,
        dayNumber: Int,
        hasCustomColors: Bool = false,
        canvasRect: WidgetDoodleCanvasRect? = nil
    ) {
        guard resolved.containerURL != nil else { return }
        let store = defaults
        if let pngData, !pngData.isEmpty {
            let payload = WidgetDoodleFallbackPayload(
                dayNumber: dayNumber,
                pngData: pngData,
                hasCustomColors: hasCustomColors,
                canvasRect: canvasRect
            )
            if let encoded = try? JSONEncoder().encode(payload) {
                store.set(encoded, forKey: doodleFallbackKey)
            }
        } else if let existingData = store.data(forKey: doodleFallbackKey),
                  let existing = try? JSONDecoder().decode(WidgetDoodleFallbackPayload.self, from: existingData),
                  existing.dayNumber == dayNumber {
            store.removeObject(forKey: doodleFallbackKey)
        }
    }

    /// 读取指定日期的涂鸦 PNG 兜底副本（优先主共享容器对应的 suite，未命中时兜底查其余可访问 suite）。
    public static func loadWidgetDoodleFallback(dayNumber: Int) -> Data? {
        for store in readableDefaultsSuites() {
            if let raw = store.data(forKey: doodleFallbackKey),
               let payload = try? JSONDecoder().decode(WidgetDoodleFallbackPayload.self, from: raw),
               payload.dayNumber == dayNumber {
                return payload.pngData
            }
        }
        return nil
    }

    /// 写入或清空当日多图（清单 + JPEG 字节）的共享 UserDefaults 兜底副本（仅保留最新一天，总量 ≤ 180KB）。
    public static func saveWidgetPhotosFallback(
        manifest: WidgetPhotoManifest?,
        imagesByIndex: [Int: Data],
        dayNumber: Int
    ) {
        guard resolved.containerURL != nil else { return }
        let store = defaults
        if let manifest, !manifest.items.isEmpty, !imagesByIndex.isEmpty {
            let payload = WidgetPhotosFallbackPayload(
                dayNumber: dayNumber,
                manifest: manifest,
                imagesByIndex: imagesByIndex
            )
            if let encoded = try? JSONEncoder().encode(payload) {
                store.set(encoded, forKey: photosFallbackKey)
            }
        } else if let existingData = store.data(forKey: photosFallbackKey),
                  let existing = try? JSONDecoder().decode(WidgetPhotosFallbackPayload.self, from: existingData),
                  existing.dayNumber == dayNumber {
            store.removeObject(forKey: photosFallbackKey)
        }
    }

    /// 仅更新已存多图兜底副本中的排布清单（用于拖拽/散落/收拢后同步）。
    public static func updateWidgetPhotosFallbackManifest(_ manifest: WidgetPhotoManifest, dayNumber: Int) {
        guard resolved.containerURL != nil else { return }
        let store = defaults
        guard let raw = store.data(forKey: photosFallbackKey),
              let existing = try? JSONDecoder().decode(WidgetPhotosFallbackPayload.self, from: raw),
              existing.dayNumber == dayNumber else {
            return
        }
        let updated = WidgetPhotosFallbackPayload(
            dayNumber: dayNumber,
            manifest: manifest,
            imagesByIndex: existing.imagesByIndex
        )
        if let encoded = try? JSONEncoder().encode(updated) {
            store.set(encoded, forKey: photosFallbackKey)
        }
    }

    /// 读取指定日期的多图兜底副本（清单 + 槽位索引对应的 JPEG 字节）。
    public static func loadWidgetPhotosFallback(dayNumber: Int) -> (manifest: WidgetPhotoManifest, imagesByIndex: [Int: Data])? {
        for store in readableDefaultsSuites() {
            if let raw = store.data(forKey: photosFallbackKey),
               let payload = try? JSONDecoder().decode(WidgetPhotosFallbackPayload.self, from: raw),
               payload.dayNumber == dayNumber {
                return (payload.manifest, payload.imagesByIndex)
            }
        }
        return nil
    }

    private static func readableDefaultsSuites() -> [UserDefaults] {
        guard !resolved.accessibleContainers.isEmpty else {
            return [.standard]
        }
        var suites: [UserDefaults] = []
        suites.reserveCapacity(resolved.accessibleContainers.count)
        for entry in resolved.accessibleContainers {
            if let suite = UserDefaults(suiteName: entry.identifier) {
                suites.append(suite)
            }
        }
        return suites.isEmpty ? [.standard] : suites
    }
}

// MARK: - 小组件时间线合并刷新调度器（防止连续高频 reload 触发 chronod 限流）

#if canImport(WidgetKit)
@MainActor
public enum WidgetReloadScheduler {

    private static var pendingTask: Task<Void, Never>?

    /// 调度一次桌面与锁屏小组件时间线刷新：
    /// - `immediate == false`：合并 180ms 内的多次数据改动，仅触发一次 `reloadAllTimelines()`，避免主线程抖动与 chronod 预算节流；
    /// - `immediate == true`：立刻取消防抖并执行一次完整刷新（适用于照片/涂鸦落盘完成后或切后台前）。
    public static func scheduleReload(immediate: Bool = false) {
        pendingTask?.cancel()
        pendingTask = nil

        if immediate {
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        pendingTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            pendingTask = nil
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
#endif

/// 桌面小组件涂鸦在主屏统一创作舞台中的精确坐标矩形（零 UIKit 依赖），
/// 用于将涂鸦与拍立得照片按 1:1 原始相对空间关系投影到小组件中。
public struct WidgetDoodleCanvasRect: Codable, Hashable, Sendable {
    public var canvasWidth: Double
    public var canvasHeight: Double
    public var minX: Double
    public var minY: Double
    public var width: Double
    public var height: Double

    public var isValid: Bool {
        canvasWidth.isFinite && canvasHeight.isFinite
            && minX.isFinite && minY.isFinite
            && width.isFinite && height.isFinite
            && canvasWidth > 40 && canvasHeight > 40
            && width > 0.5 && height > 0.5
    }

    public init(
        canvasWidth: Double,
        canvasHeight: Double,
        minX: Double,
        minY: Double,
        width: Double,
        height: Double
    ) {
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        self.minX = minX
        self.minY = minY
        self.width = width
        self.height = height
    }
}

/// 桌面小组件单张照片的轻量排布元数据（零 UIKit 依赖）。
public struct WidgetPhotoSlotMeta: Codable, Hashable, Sendable {
    public var index: Int
    public var filename: String?
    public var normX: Double
    public var normY: Double
    public var angle: Double
    public var isScattered: Bool
    public var stackGroupID: String?

    public init(
        index: Int,
        filename: String? = nil,
        normX: Double = 0,
        normY: Double = 0,
        angle: Double = 0,
        isScattered: Bool = false,
        stackGroupID: String? = nil
    ) {
        self.index = index
        self.filename = filename
        self.normX = normX
        self.normY = normY
        self.angle = angle
        self.isScattered = isScattered
        self.stackGroupID = stackGroupID
    }
}

/// 桌面小组件单日多图排布清单（对应 `WidgetPhotos/day-<N>-manifest.json`）。
public struct WidgetPhotoManifest: Codable, Hashable, Sendable {
    public var totalCount: Int
    public var items: [WidgetPhotoSlotMeta]

    public init(totalCount: Int, items: [WidgetPhotoSlotMeta]) {
        self.totalCount = totalCount
        self.items = items
    }
}

/// 某一天的轻量记录状态快照（供主 App 底部日历栏与桌面日历小组件共享，零 SwiftData 依赖）。
public struct JournalDayStatus: Codable, Hashable, Sendable {
    public var hasNote: Bool
    public var hasDoodle: Bool
    public var photoCount: Int

    public var hasAnyContent: Bool {
        hasNote || hasDoodle || photoCount > 0
    }

    public init(hasNote: Bool = false, hasDoodle: Bool = false, photoCount: Int = 0) {
        self.hasNote = hasNote
        self.hasDoodle = hasDoodle
        self.photoCount = photoCount
    }
}

/// 轻量日历状态索引：主 App 每次改动笔记/涂鸦/照片后同步写入 JSON，
/// 同时落盘至 App Group 的 `calendar-index.json` 与 `AppGroup.defaults`，
/// 内置字节级去重缓存避免无变化时重复写盘，保证真机小组件与模拟器均能零依赖读取。
public enum JournalCalendarIndex {
    private static let fileName = "calendar-index.json"
    private static let defaultsKey = "xiaoshiji.calendarIndex.v1"

    private final class WriteCache: @unchecked Sendable {
        private let lock = NSLock()
        private var lastWrittenData: Data?

        func shouldSkipWrite(for data: Data, fileURL: URL?) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard lastWrittenData == data else { return false }
            if let fileURL, !FileManager.default.fileExists(atPath: fileURL.path) {
                return false
            }
            return true
        }

        func recordWritten(_ data: Data) {
            lock.lock()
            lastWrittenData = data
            lock.unlock()
        }
    }

    private static let writeCache = WriteCache()

    private static var indexFileURL: URL? {
        AppGroup.containerURL?.appendingPathComponent(fileName, isDirectory: false)
    }

    public static func load() -> [Int: JournalDayStatus] {
        for base in AppGroup.accessibleContainerURLs {
            let fileURL = base.appendingPathComponent(fileName, isDirectory: false)
            if let data = try? Data(contentsOf: fileURL),
               let decoded = decodeIndex(from: data) {
                return decoded
            }
        }

        if let data = AppGroup.defaults.data(forKey: defaultsKey),
           let decoded = decodeIndex(from: data) {
            return decoded
        }

        return [:]
    }

    /// 写入轻量日历索引；返回 `true` 表示内容确有变化并已落盘，`false` 表示与上次写入完全一致已跳过 I/O。
    @discardableResult
    public static func save(_ map: [Int: JournalDayStatus]) -> Bool {
        var stringKeyed: [String: JournalDayStatus] = [:]
        stringKeyed.reserveCapacity(map.count)
        for (day, status) in map {
            stringKeyed[String(day)] = status
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(stringKeyed) else { return false }

        let fileURL = indexFileURL
        if writeCache.shouldSkipWrite(for: data, fileURL: fileURL) {
            return false
        }

        AppGroup.defaults.set(data, forKey: defaultsKey)

        if let fileURL {
            let parent = fileURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            try? data.write(to: fileURL, options: [.atomic, .noFileProtection])
        }
        writeCache.recordWritten(data)
        return true
    }

    private static func decodeIndex(from data: Data) -> [Int: JournalDayStatus]? {
        let decoder = JSONDecoder()
        if let stringKeyed = try? decoder.decode([String: JournalDayStatus].self, from: data) {
            var result: [Int: JournalDayStatus] = [:]
            result.reserveCapacity(stringKeyed.count)
            for (key, value) in stringKeyed {
                if let dayNumber = Int(key) {
                    result[dayNumber] = value
                }
            }
            return result
        }

        if let intKeyed = try? decoder.decode([Int: JournalDayStatus].self, from: data) {
            return intKeyed
        }

        return nil
    }
}
