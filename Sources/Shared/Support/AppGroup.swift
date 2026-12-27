//
//  AppGroup.swift
//  小石记 · XiaoShiJi
//
//  App 与桌面小组件共用的「同一个口袋」：App Group 容器。
//  只有这个常量里的值需要和 Resources/XiaoShiJi.entitlements 保持一致。
//

import Foundation

public enum AppGroup {
    /// 与 Resources/XiaoShiJi.entitlements 里的默认 application-groups 保持一致。
    public static let identifier = "group.com.example.xiaoshiji"

    private static let doodleFallbackKey = "xiaoshiji.widgetDoodleFallback.v1"
    private static let photosFallbackKey = "xiaoshiji.widgetPhotosFallback.v1"

    /// 候选 App Group 列表：自动兼容开发者在 Xcode 真机签名时自定义的 Bundle ID 对应 `group.<bundleID>` 与默认 `group.com.example.xiaoshiji`。
    public static var candidateIdentifiers: [String] {
        var list: [String] = []
        if let configured = Bundle.main.object(forInfoDictionaryKey: "XiaoShiJiAppGroupIdentifier") as? String {
            let trimmed = configured.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                list.append(trimmed)
            }
        }
        if let base = baseBundleIdentifier {
            let derived = "group.\(base)"
            if !list.contains(derived) {
                list.append(derived)
            }
            let derivedShared = "group.\(base).shared"
            if !list.contains(derivedShared) {
                list.append(derivedShared)
            }
        }
        if !list.contains(identifier) {
            list.append(identifier)
        }
        return list
    }

    /// 实际生效的 App Group 标识（优先返回系统真正授权了共享容器的那一个）。
    public static var activeIdentifier: String {
        let fm = FileManager.default
        for candidate in candidateIdentifiers {
            if fm.containerURL(forSecurityApplicationGroupIdentifier: candidate) != nil {
                return candidate
            }
        }
        return identifier
    }

    /// 共享的磁盘目录，自动遍历候选 App Group，不存在时返回 nil。
    public static var containerURL: URL? {
        let fm = FileManager.default
        for candidate in candidateIdentifiers {
            if let url = fm.containerURL(forSecurityApplicationGroupIdentifier: candidate) {
                return url
            }
        }
        return nil
    }

    /// 共享的 UserDefaults（小组件读今日语录、读偏好、兜底读照片与涂鸦都用它）。
    /// 仅在 App Group 容器真正可用时才使用 suiteName，避免无权限时写入被静默丢弃。
    public static var defaults: UserDefaults {
        if containerURL != nil, let shared = UserDefaults(suiteName: activeIdentifier) {
            return shared
        }
        return .standard
    }

    /// 主 App 与 Widget Extension 共享的基础 Bundle ID（在小组件进程里自动剥离 `.widget` / `.XiaoShiJiWidget` 后缀）。
    private static var baseBundleIdentifier: String? {
        guard let raw = Bundle.main.bundleIdentifier, !raw.isEmpty else { return nil }
        let lower = raw.lowercased()
        let suffixes = [".xiaoshijiwidget", ".widget"]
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
        return base
            .appendingPathComponent("WidgetDoodles", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber).png")
    }

    /// 桌面小组件单日最多展示的照片张数（兼顾多图拼贴与 WidgetKit 低内存安全）。
    public static let maxWidgetPhotosPerDay: Int = 4

    /// 共享给桌面小组件展示的当日照片轻量 JPEG 路径（兼容旧版单图路径）。
    public static func widgetPhotoURL(dayNumber: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return base
            .appendingPathComponent("WidgetPhotos", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber).jpg")
    }

    /// 共享给桌面小组件展示的当日多图轻量 JPEG 路径（最长边 ≤ 340px，单张 ≤ 45KB）。
    public static func widgetPhotoURL(dayNumber: Int, index: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return base
            .appendingPathComponent("WidgetPhotos", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber)-\(index).jpg")
    }

    /// 共享给桌面小组件的当日多图排布清单路径（记录总张数与每张照片的归一化位置/倾角/散落态）。
    public static func widgetPhotoManifestURL(dayNumber: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return base
            .appendingPathComponent("WidgetPhotos", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber)-manifest.json")
    }

    // MARK: - UserDefaults 双通道兜底（防止真机文件保护属性导致 chronod 读盘失败）

    private struct WidgetDoodleFallbackPayload: Codable, Sendable {
        let dayNumber: Int
        let pngData: Data
    }

    private struct WidgetPhotosFallbackPayload: Codable, Sendable {
        let dayNumber: Int
        let manifest: WidgetPhotoManifest
        let imagesByIndex: [Int: Data]
    }

    /// 写入或清空当日涂鸦 PNG 的共享 UserDefaults 兜底副本（仅保留最新一天，体积约 15–50KB）。
    public static func saveWidgetDoodleFallback(_ pngData: Data?, dayNumber: Int) {
        guard containerURL != nil else { return }
        if let pngData, !pngData.isEmpty {
            let payload = WidgetDoodleFallbackPayload(dayNumber: dayNumber, pngData: pngData)
            if let encoded = try? JSONEncoder().encode(payload) {
                defaults.set(encoded, forKey: doodleFallbackKey)
            }
        } else if let existingData = defaults.data(forKey: doodleFallbackKey),
                  let existing = try? JSONDecoder().decode(WidgetDoodleFallbackPayload.self, from: existingData),
                  existing.dayNumber == dayNumber {
            defaults.removeObject(forKey: doodleFallbackKey)
        }
    }

    /// 读取指定日期的涂鸦 PNG 兜底副本。
    public static func loadWidgetDoodleFallback(dayNumber: Int) -> Data? {
        guard let raw = defaults.data(forKey: doodleFallbackKey),
              let payload = try? JSONDecoder().decode(WidgetDoodleFallbackPayload.self, from: raw),
              payload.dayNumber == dayNumber else {
            return nil
        }
        return payload.pngData
    }

    /// 写入或清空当日多图（清单 + JPEG 字节）的共享 UserDefaults 兜底副本（仅保留最新一天，总量 ≤ 180KB）。
    public static func saveWidgetPhotosFallback(
        manifest: WidgetPhotoManifest?,
        imagesByIndex: [Int: Data],
        dayNumber: Int
    ) {
        guard containerURL != nil else { return }
        if let manifest, !manifest.items.isEmpty, !imagesByIndex.isEmpty {
            let payload = WidgetPhotosFallbackPayload(
                dayNumber: dayNumber,
                manifest: manifest,
                imagesByIndex: imagesByIndex
            )
            if let encoded = try? JSONEncoder().encode(payload) {
                defaults.set(encoded, forKey: photosFallbackKey)
            }
        } else if let existingData = defaults.data(forKey: photosFallbackKey),
                  let existing = try? JSONDecoder().decode(WidgetPhotosFallbackPayload.self, from: existingData),
                  existing.dayNumber == dayNumber {
            defaults.removeObject(forKey: photosFallbackKey)
        }
    }

    /// 仅更新已存多图兜底副本中的排布清单（用于拖拽/散落/收拢后同步）。
    public static func updateWidgetPhotosFallbackManifest(_ manifest: WidgetPhotoManifest, dayNumber: Int) {
        guard containerURL != nil,
              let raw = defaults.data(forKey: photosFallbackKey),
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
            defaults.set(encoded, forKey: photosFallbackKey)
        }
    }

    /// 读取指定日期的多图兜底副本（清单 + 槽位索引对应的 JPEG 字节）。
    public static func loadWidgetPhotosFallback(dayNumber: Int) -> (manifest: WidgetPhotoManifest, imagesByIndex: [Int: Data])? {
        guard let raw = defaults.data(forKey: photosFallbackKey),
              let payload = try? JSONDecoder().decode(WidgetPhotosFallbackPayload.self, from: raw),
              payload.dayNumber == dayNumber else {
            return nil
        }
        return (payload.manifest, payload.imagesByIndex)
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

    public init(
        index: Int,
        filename: String? = nil,
        normX: Double = 0,
        normY: Double = 0,
        angle: Double = 0,
        isScattered: Bool = false
    ) {
        self.index = index
        self.filename = filename
        self.normX = normX
        self.normY = normY
        self.angle = angle
        self.isScattered = isScattered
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
/// 保证真机小组件与未签名模拟器均能零依赖读取。
public enum JournalCalendarIndex {
    private static let fileName = "calendar-index.json"
    private static let defaultsKey = "xiaoshiji.calendarIndex.v1"

    private static var indexFileURL: URL? {
        AppGroup.containerURL?.appendingPathComponent(fileName, isDirectory: false)
    }

    public static func load() -> [Int: JournalDayStatus] {
        if let fileURL = indexFileURL,
           let data = try? Data(contentsOf: fileURL),
           let decoded = decodeIndex(from: data) {
            return decoded
        }

        if let data = AppGroup.defaults.data(forKey: defaultsKey),
           let decoded = decodeIndex(from: data) {
            return decoded
        }

        return [:]
    }

    public static func save(_ map: [Int: JournalDayStatus]) {
        var stringKeyed: [String: JournalDayStatus] = [:]
        stringKeyed.reserveCapacity(map.count)
        for (day, status) in map {
            stringKeyed[String(day)] = status
        }

        guard let data = try? JSONEncoder().encode(stringKeyed) else { return }

        AppGroup.defaults.set(data, forKey: defaultsKey)

        if let fileURL = indexFileURL {
            let parent = fileURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            try? data.write(to: fileURL, options: [.atomic, .noFileProtection])
        }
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

