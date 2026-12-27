//
//  JournalPhotoStore.swift
//  小石记 · XiaoShiJi
//
//  每日手帐拍立得照片的本地磁盘存储、内存缓存与自由排布持久化。
//  - 照片按日编号分目录存放于 Application Support/JournalPhotos/day-<dayNumber>/<UUID>.jpg，
//    保存时自动规范方向并降采样至最长边 ≤ 1400pt、JPEG 0.82 压缩，
//    读取时经 NSCache 内存缓存，避免滑动底部日历栏时重复解码造成卡顿；
//  - 每日照片物理画布排布（散落坐标、倾角、磁吸堆叠组与层级）以独立 JSON
//    存储于 Application Support/JournalPhotos/day-<dayNumber>/layout.json，不改动 SwiftData 表结构。
//

import Foundation
import UIKit
#if canImport(WidgetKit)
import WidgetKit
#endif

/// 单张拍立得照片在每日手帐物理画布上的归一化排布状态。
public struct PhotoCanvasPlacement: Codable, Hashable, Sendable {
    public var filename: String
    /// 相对舞台中心的归一化偏移（-0.42 ... 0.42），适配不同 iPhone 屏幕尺寸
    public var normX: Double
    public var normY: Double
    /// 倾角（度）
    public var angle: Double
    /// 堆叠组 ID（同一 stackGroupID 表示磁吸在同一叠里；独立 ID 表示散落态）
    public var stackGroupID: String
    public var zOrder: Int

    public init(
        filename: String,
        normX: Double = 0,
        normY: Double = 0,
        angle: Double = 0,
        stackGroupID: String,
        zOrder: Int = 0
    ) {
        self.filename = filename
        self.normX = normX
        self.normY = normY
        self.angle = angle
        self.stackGroupID = stackGroupID
        self.zOrder = zOrder
    }
}

@MainActor
public enum JournalPhotoStore {

    private static let rootDirectoryName = "JournalPhotos"
    private static let layoutFilename = "layout.json"
    private static let maxLongSide: CGFloat = 1400
    private static let jpegCompressionQuality: CGFloat = 0.82
    private static let maxNormalizedOffset: Double = 0.42

    private static let cache: NSCache<NSString, UIImage> = {
        let store = NSCache<NSString, UIImage>()
        store.countLimit = 48
        return store
    }()

    private static var layoutCache: [Int: [PhotoCanvasPlacement]] = [:]

    /// 将图片二进制降采样（最长边 ≤ 1400pt）并以 JPEG 0.82 写入磁盘。
    /// - Returns: 生成的文件名（`<UUID>.jpg`）；若解码或写盘失败返回 `nil`。
    public static func save(imageData: Data, dayNumber: Int) -> String? {
        guard let original = UIImage(data: imageData) else { return nil }
        guard let prepared = downsampleIfNeeded(original, maxLongSide: maxLongSide),
              let jpegData = prepared.jpegData(compressionQuality: jpegCompressionQuality),
              let directoryURL = dayDirectoryURL(dayNumber: dayNumber) else {
            return nil
        }

        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let filename = "\(UUID().uuidString).jpg"
            let fileURL = directoryURL.appendingPathComponent(filename, isDirectory: false)
            try jpegData.write(to: fileURL, options: .atomic)
            cache.setObject(prepared, forKey: cacheKey(filename: filename, dayNumber: dayNumber))
            return filename
        } catch {
            return nil
        }
    }

    /// 读取指定日期的某张手帐照片（优先命中 NSCache 内存缓存）。
    public static func loadImage(filename: String, dayNumber: Int) -> UIImage? {
        guard let safeName = sanitizedFilename(filename) else { return nil }
        let key = cacheKey(filename: safeName, dayNumber: dayNumber)
        if let cached = cache.object(forKey: key) {
            return cached
        }

        guard let fileURL = photoFileURL(filename: safeName, dayNumber: dayNumber),
              let data = try? Data(contentsOf: fileURL),
              let image = UIImage(data: data) else {
            return nil
        }

        cache.setObject(image, forKey: key)
        return image
    }

    /// 同步删除磁盘文件、清理对应内存缓存，并从当日 `layout.json` 中移除对应排布项。
    public static func delete(filename: String, dayNumber: Int) {
        guard let safeName = sanitizedFilename(filename) else { return }
        cache.removeObject(forKey: cacheKey(filename: safeName, dayNumber: dayNumber))

        if let fileURL = photoFileURL(filename: safeName, dayNumber: dayNumber) {
            let fileManager = FileManager.default
            if fileManager.fileExists(atPath: fileURL.path) {
                try? fileManager.removeItem(at: fileURL)
            }
        }

        removeLayoutEntry(filename: safeName, rawFilename: filename, dayNumber: dayNumber)
    }

    // MARK: - 每日照片物理画布排布持久化（layout.json）

    /// 读取指定日期的照片画布排布记录；若尚未保存过排布则返回空数组。
    public static func loadLayout(dayNumber: Int) -> [PhotoCanvasPlacement] {
        if let cached = layoutCache[dayNumber] {
            return cached
        }

        guard let fileURL = layoutFileURL(dayNumber: dayNumber),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([PhotoCanvasPlacement].self, from: data) else {
            return []
        }

        let sanitized = decoded.map(sanitizePlacement)
        layoutCache[dayNumber] = sanitized
        return sanitized
    }

    /// 持久化指定日期的照片画布排布至 `Application Support/JournalPhotos/day-<dayNumber>/layout.json`。
    public static func saveLayout(_ placements: [PhotoCanvasPlacement], dayNumber: Int) {
        let sanitized = placements.map(sanitizePlacement)
        layoutCache[dayNumber] = sanitized

        guard let directoryURL = dayDirectoryURL(dayNumber: dayNumber),
              let fileURL = layoutFileURL(dayNumber: dayNumber) else {
            return
        }

        let fileManager = FileManager.default
        if sanitized.isEmpty {
            if fileManager.fileExists(atPath: fileURL.path) {
                try? fileManager.removeItem(at: fileURL)
            }
            return
        }

        do {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(sanitized)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // 排布写盘失败不影响主照片读写流程
        }
    }

    // MARK: - 内部工具

    private static func removeLayoutEntry(filename safeName: String, rawFilename: String, dayNumber: Int) {
        let existing: [PhotoCanvasPlacement]
        if let cached = layoutCache[dayNumber] {
            existing = cached
        } else if let fileURL = layoutFileURL(dayNumber: dayNumber),
                  FileManager.default.fileExists(atPath: fileURL.path) {
            existing = loadLayout(dayNumber: dayNumber)
        } else {
            return
        }

        let filtered = existing.filter { placement in
            placement.filename != safeName && placement.filename != rawFilename
        }
        guard filtered.count != existing.count else { return }
        saveLayout(filtered, dayNumber: dayNumber)
    }

    private static func sanitizePlacement(_ placement: PhotoCanvasPlacement) -> PhotoCanvasPlacement {
        var copy = placement
        copy.normX = clampNormalized(placement.normX)
        copy.normY = clampNormalized(placement.normY)
        copy.angle = placement.angle.isFinite ? placement.angle : 0
        if copy.stackGroupID.isEmpty {
            copy.stackGroupID = "solo-\(copy.filename)"
        }
        return copy
    }

    private static func clampNormalized(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(maxNormalizedOffset, max(-maxNormalizedOffset, value))
    }

    private static func dayDirectoryURL(dayNumber: Int) -> URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupport
            .appendingPathComponent(rootDirectoryName, isDirectory: true)
            .appendingPathComponent("day-\(dayNumber)", isDirectory: true)
    }

    private static func photoFileURL(filename: String, dayNumber: Int) -> URL? {
        dayDirectoryURL(dayNumber: dayNumber)?.appendingPathComponent(filename, isDirectory: false)
    }

    private static func layoutFileURL(dayNumber: Int) -> URL? {
        dayDirectoryURL(dayNumber: dayNumber)?.appendingPathComponent(layoutFilename, isDirectory: false)
    }

    private static func sanitizedFilename(_ filename: String) -> String? {
        let base = URL(fileURLWithPath: filename).lastPathComponent
        guard !base.isEmpty, base != ".", base != ".." else { return nil }
        return base
    }

    private static func cacheKey(filename: String, dayNumber: Int) -> NSString {
        "day-\(dayNumber)/\(filename)" as NSString
    }

    fileprivate static func downsampleIfNeeded(_ image: UIImage, maxLongSide: CGFloat) -> UIImage? {
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }

        let longSide = max(pixelWidth, pixelHeight)
        let targetSize: CGSize
        if longSide > maxLongSide {
            let ratio = maxLongSide / longSide
            targetSize = CGSize(
                width: max(1, floor(pixelWidth * ratio)),
                height: max(1, floor(pixelHeight * ratio))
            )
        } else {
            targetSize = CGSize(width: max(1, floor(pixelWidth)), height: max(1, floor(pixelHeight)))
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: targetSize))
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

// MARK: - 桌面小组件轻量照片缓存

/// 将某天手帐照片降采样为轻量 JPEG（最长边 ≤ 480px、体积 < 80KB）写入 App Group，
/// 供桌面中号与大号小组件安全低内存展示（避免触发 WidgetKit 内存上限）。
@MainActor
public enum WidgetPhotoCache {

    private static let maxLongSide: CGFloat = 480
    private static let preferredJPEGQuality: CGFloat = 0.80
    private static let maxFileBytes: Int = 80 * 1024
    private static let maxRetainedDays: Int = 7

    /// 将某天最新的照片（首张有效照片的高质缩略图，最长边 ≤ 480px JPEG）写入 App Group 共享目录并刷新小组件时间线；无照片时删除缓存文件。
    public static func sync(filenames: [String], dayNumber: Int) {
        guard let url = AppGroup.widgetPhotoURL(dayNumber: dayNumber) else {
            reloadWidgets()
            return
        }

        let fm = FileManager.default
        guard let coverImage = firstAvailableImage(from: filenames, dayNumber: dayNumber),
              let thumbnail = JournalPhotoStore.downsampleIfNeeded(coverImage, maxLongSide: maxLongSide),
              let jpegData = compressedJPEGData(for: thumbnail) else {
            if fm.fileExists(atPath: url.path) {
                try? fm.removeItem(at: url)
            }
            reloadWidgets()
            return
        }

        let dir = url.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try? jpegData.write(to: url, options: .atomic)
        pruneOldFiles(in: dir, keeping: url.lastPathComponent)
        reloadWidgets()
    }

    private static func firstAvailableImage(from filenames: [String], dayNumber: Int) -> UIImage? {
        for name in filenames {
            if let image = JournalPhotoStore.loadImage(filename: name, dayNumber: dayNumber) {
                return image
            }
        }
        return nil
    }

    private static func compressedJPEGData(for image: UIImage) -> Data? {
        if let primary = image.jpegData(compressionQuality: preferredJPEGQuality),
           primary.count <= maxFileBytes {
            return primary
        }
        let fallbacks: [CGFloat] = [0.68, 0.56, 0.45]
        for quality in fallbacks {
            if let candidate = image.jpegData(compressionQuality: quality),
               candidate.count <= maxFileBytes {
                return candidate
            }
        }
        return image.jpegData(compressionQuality: 0.45)
    }

    private static func pruneOldFiles(in dir: URL, keeping currentName: String) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let others = files
            .filter { $0.lastPathComponent != currentName }
            .sorted { lhs, rhs in
                let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return lhsDate > rhsDate
            }

        if others.count > maxRetainedDays {
            for stale in others.dropFirst(maxRetainedDays) {
                try? fm.removeItem(at: stale)
            }
        }
    }

    private static func reloadWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
