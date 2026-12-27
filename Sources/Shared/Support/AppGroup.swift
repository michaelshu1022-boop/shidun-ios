//
//  AppGroup.swift
//  小石记 · XiaoShiJi
//
//  App 与桌面小组件共用的「同一个口袋」：App Group 容器。
//  只有这个常量里的值需要和 Resources/XiaoShiJi.entitlements 保持一致。
//

import Foundation

public enum AppGroup {
    /// 与 Resources/XiaoShiJi.entitlements 里的 application-groups 必须一致。
    public static let identifier = "group.com.example.xiaoshiji"

    /// 共享的磁盘目录，不存在时返回 nil（未配置 App Group 时的保守退化）。
    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }

    /// 共享的 UserDefaults（小组件读今日语录、读偏好都用它）。
    /// 仅在 App Group 容器真正可用时才使用 suiteName，避免无权限时写入被静默丢弃。
    public static var defaults: UserDefaults {
        if containerURL != nil, let shared = UserDefaults(suiteName: identifier) {
            return shared
        }
        return .standard
    }

    /// 共享给大号桌面小组件展示的今日涂鸦轻量 PNG 路径（不把 SwiftData/PencilKit 拖进小组件）。
    public static func widgetDoodleURL(dayNumber: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return base
            .appendingPathComponent("WidgetDoodles", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber).png")
    }

    /// 共享给桌面小组件展示的当日照片轻量 JPEG 路径（最长边 ≤ 480px，保证小组件低内存安全）。
    public static func widgetPhotoURL(dayNumber: Int) -> URL? {
        guard let base = containerURL else { return nil }
        return base
            .appendingPathComponent("WidgetPhotos", isDirectory: true)
            .appendingPathComponent("day-\(dayNumber).jpg")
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
            try? data.write(to: fileURL, options: .atomic)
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

