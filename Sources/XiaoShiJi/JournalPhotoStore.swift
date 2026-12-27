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
import ImageIO
import OSLog
import UIKit
import UniformTypeIdentifiers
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

// MARK: - 串行后台小组件导出队列（不阻塞主线程，且切后台时自动申请执行保护）

enum WidgetExportQueue {
    private static let queue = DispatchQueue(
        label: "com.example.xiaoshiji.widgetExport",
        qos: .utility
    )

    @MainActor
    private final class BackgroundTaskToken: Sendable {
        private var identifier: UIBackgroundTaskIdentifier = .invalid

        init(name: String) {
            start(name: name)
        }

        private func start(name: String) {
            identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
                Task { @MainActor in
                    self?.end()
                }
            }
        }

        func end() {
            guard identifier != .invalid else { return }
            let id = identifier
            identifier = .invalid
            UIApplication.shared.endBackgroundTask(id)
        }
    }

    @MainActor
    static func enqueue(
        name: String = "XiaoShiJiWidgetExport",
        reloadImmediate: Bool = true,
        work: @escaping @Sendable () -> Void
    ) {
        let token = BackgroundTaskToken(name: name)
        queue.async {
            work()
            Task { @MainActor in
                #if canImport(WidgetKit)
                WidgetReloadScheduler.scheduleReload(immediate: reloadImmediate)
                #endif
                token.end()
            }
        }
    }
}

// MARK: - 纯 ImageIO 后台安全降采样与编解码工具

enum ImageIOProcessor {
    /// 直接从二进制流按目标最长边生成缩略图 CGImage（绝不把 48MP 原图完整解压进内存）。
    static func downsampleCGImage(from data: Data, maxLongSide: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return thumbnailCGImage(from: source, maxLongSide: maxLongSide)
    }

    /// 直接从磁盘文件按目标最长边生成缩略图 CGImage（零 UIImage 完整解码开销）。
    static func downsampleCGImage(from url: URL, maxLongSide: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return thumbnailCGImage(from: source, maxLongSide: maxLongSide)
    }

    private static func thumbnailCGImage(from source: CGImageSource, maxLongSide: CGFloat) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(maxLongSide.rounded())),
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// 将含透明通道的图片铺底到白纸上再编码 JPEG，避免 PNG 截图出现黑底。
    static func flattenAlphaIfNeeded(_ cgImage: CGImage) -> CGImage {
        switch cgImage.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return cgImage
        default:
            break
        }
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else { return cgImage }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return cgImage
        }
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage() ?? cgImage
    }

    /// 纯 ImageIO 线程安全 JPEG 编码。
    static func encodeJPEG(_ cgImage: CGImage, quality: CGFloat) -> Data? {
        let opaque = flattenAlphaIfNeeded(cgImage)
        let buffer = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            buffer as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        CGImageDestinationAddImage(dest, opaque, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return buffer as Data
    }

    /// 纯 ImageIO 线程安全透明 PNG 编码（供涂鸦导出使用）。
    static func encodePNG(_ cgImage: CGImage) -> Data? {
        let buffer = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            buffer as CFMutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return buffer as Data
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
        store.totalCostLimit = 64 * 1024 * 1024
        return store
    }()

    private static var layoutCache: [Int: [PhotoCanvasPlacement]] = [:]

    /// 异步将图片二进制经 ImageIO 硬件降采样（最长边 ≤ 1400px）并以 JPEG 0.82 写入磁盘，全程不阻塞主线程。
    public static func saveAsync(imageData: Data, dayNumber: Int) async -> String? {
        guard let directoryURL = dayDirectoryURL(dayNumber: dayNumber) else { return nil }
        let longSide = maxLongSide
        let quality = jpegCompressionQuality

        let result: (filename: String, cgImage: CGImage)? = await Task.detached(priority: .userInitiated) {
            guard let cgImage = ImageIOProcessor.downsampleCGImage(from: imageData, maxLongSide: longSide),
                  let jpegData = ImageIOProcessor.encodeJPEG(cgImage, quality: quality) else {
                return nil
            }
            let fm = FileManager.default
            do {
                try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
                let filename = "\(UUID().uuidString).jpg"
                let fileURL = directoryURL.appendingPathComponent(filename, isDirectory: false)
                try jpegData.write(to: fileURL, options: .atomic)
                return (filename, cgImage)
            } catch {
                return nil
            }
        }.value

        if let result {
            let uiImage = UIImage(cgImage: result.cgImage)
            cacheImage(uiImage, filename: result.filename, dayNumber: dayNumber)
            return result.filename
        }

        // 兜底兼容极少数 ImageIO 无法直解的格式
        return save(imageData: imageData, dayNumber: dayNumber)
    }

    /// 将图片二进制降采样（最长边 ≤ 1400px）并以 JPEG 0.82 写入磁盘。
    /// - Returns: 生成的文件名（`<UUID>.jpg`）；若解码或写盘失败返回 `nil`。
    public static func save(imageData: Data, dayNumber: Int) -> String? {
        guard let directoryURL = dayDirectoryURL(dayNumber: dayNumber) else { return nil }

        let jpegData: Data
        let preparedImage: UIImage
        if let cgImage = ImageIOProcessor.downsampleCGImage(from: imageData, maxLongSide: maxLongSide),
           let encoded = ImageIOProcessor.encodeJPEG(cgImage, quality: jpegCompressionQuality) {
            jpegData = encoded
            preparedImage = UIImage(cgImage: cgImage)
        } else if let original = UIImage(data: imageData),
                  let prepared = downsampleIfNeeded(original, maxLongSide: maxLongSide),
                  let encoded = prepared.jpegData(compressionQuality: jpegCompressionQuality) {
            jpegData = encoded
            preparedImage = prepared
        } else {
            return nil
        }

        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let filename = "\(UUID().uuidString).jpg"
            let fileURL = directoryURL.appendingPathComponent(filename, isDirectory: false)
            try jpegData.write(to: fileURL, options: .atomic)
            cacheImage(preparedImage, filename: filename, dayNumber: dayNumber)
            return filename
        } catch {
            return nil
        }
    }

    /// 零磁盘 I/O 的内存缓存探查（用于切日瞬间立刻命中渲染，未命中再走异步后台解码）。
    public static func cachedImage(filename: String, dayNumber: Int) -> UIImage? {
        guard let safeName = sanitizedFilename(filename) else { return nil }
        return cache.object(forKey: cacheKey(filename: safeName, dayNumber: dayNumber))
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

        cacheImage(image, filename: safeName, dayNumber: dayNumber)
        return image
    }

    /// 批量异步读取并预解码指定日期的多张手帐照片：命中缓存立即返回，未命中项在后台线程解码避免切换日期掉帧。
    public static func loadImagesAsync(filenames: [String], dayNumber: Int) async -> [String: UIImage] {
        var result: [String: UIImage] = [:]
        result.reserveCapacity(filenames.count)

        var misses: [(raw: String, safe: String, url: URL)] = []
        for name in filenames {
            guard let safeName = sanitizedFilename(name) else { continue }
            if let cached = cache.object(forKey: cacheKey(filename: safeName, dayNumber: dayNumber)) {
                result[name] = cached
            } else if let url = photoFileURL(filename: safeName, dayNumber: dayNumber) {
                misses.append((raw: name, safe: safeName, url: url))
            }
        }

        guard !misses.isEmpty else { return result }
        let targets = misses
        let decodedPairs: [(raw: String, safe: String, cgImage: CGImage)] = await Task.detached(priority: .userInitiated) {
            var pairs: [(String, String, CGImage)] = []
            pairs.reserveCapacity(targets.count)
            for item in targets {
                if Task.isCancelled { break }
                if let cgImage = ImageIOProcessor.downsampleCGImage(from: item.url, maxLongSide: 1400) {
                    pairs.append((item.raw, item.safe, cgImage))
                }
            }
            return pairs
        }.value

        for pair in decodedPairs {
            let uiImage = UIImage(cgImage: pair.cgImage)
            cacheImage(uiImage, filename: pair.safe, dayNumber: dayNumber)
            result[pair.raw] = uiImage
        }
        return result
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

        WidgetPhotoCache.syncLayout(placements: sanitized, dayNumber: dayNumber)
    }

    // MARK: - 内部工具

    fileprivate static func resolvedPhotoFileURL(filename: String, dayNumber: Int) -> URL? {
        guard let safeName = sanitizedFilename(filename) else { return nil }
        return photoFileURL(filename: safeName, dayNumber: dayNumber)
    }

    private static func cacheImage(_ image: UIImage, filename: String, dayNumber: Int) {
        let pixelW = Int((image.size.width * image.scale).rounded())
        let pixelH = Int((image.size.height * image.scale).rounded())
        let cost = max(1, pixelW * pixelH * 4)
        cache.setObject(image, forKey: cacheKey(filename: filename, dayNumber: dayNumber), cost: cost)
    }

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

// MARK: - 桌面小组件轻量多图缓存

/// 将某天最多 4 张手帐照片在后台串行队列降采样为轻量 JPEG（最长边 ≤ 340px、单张 ≤ 45KB）并连同画布排布清单写入 App Group，
/// 供桌面小号、中号与大号小组件安全低内存展示多图拼贴（内置内容指纹去重，零主线程卡顿）。
@MainActor
public enum WidgetPhotoCache {

    private nonisolated static let logger = Logger(subsystem: "com.example.xiaoshiji", category: "WidgetPhotoCache")
    private nonisolated static let maxLongSide: CGFloat = 340
    private nonisolated static let preferredJPEGQuality: CGFloat = 0.78
    private nonisolated static let maxFileBytes: Int = 45 * 1024
    private nonisolated static let maxRetainedDays: Int = 7

    private struct SyncFingerprint: Equatable {
        let dayNumber: Int
        let filenames: [String]
        let placements: [PhotoCanvasPlacement]
        let containerPath: String
    }

    private struct ExportSource: Sendable {
        let filename: String
        let fileURL: URL
        let placement: PhotoCanvasPlacement?
    }

    private static var lastSyncedFingerprint: SyncFingerprint?

    /// 将某天最多 4 张有效照片异步写入 App Group 共享目录并写入排布清单，随后合并刷新小组件时间线；无变化时 O(1) 跳过。
    public static func sync(filenames: [String], dayNumber: Int, force: Bool = false) {
        guard let containerURL = AppGroup.containerURL else {
            logger.warning("Skipping WidgetPhotoCache.sync: AppGroup.containerURL is nil (activeIdentifier=\(AppGroup.activeIdentifier, privacy: .public))")
            return
        }

        let manifestURL = AppGroup.widgetPhotoManifestURL(dayNumber: dayNumber, in: containerURL)
        let placements = JournalPhotoStore.loadLayout(dayNumber: dayNumber)
        let fingerprint = SyncFingerprint(
            dayNumber: dayNumber,
            filenames: filenames,
            placements: placements,
            containerPath: containerURL.path
        )

        if !force, lastSyncedFingerprint == fingerprint {
            let manifestExists = FileManager.default.fileExists(atPath: manifestURL.path)
            if filenames.isEmpty ? !manifestExists : manifestExists {
                return
            }
        }

        let placementByName = Dictionary(
            placements.map { ($0.filename, $0) },
            uniquingKeysWith: { _, latest in latest }
        )

        let fm = FileManager.default
        var available: [ExportSource] = []
        available.reserveCapacity(filenames.count)
        for name in filenames {
            if let url = JournalPhotoStore.resolvedPhotoFileURL(filename: name, dayNumber: dayNumber),
               fm.fileExists(atPath: url.path) {
                available.append(ExportSource(filename: name, fileURL: url, placement: placementByName[name]))
            }
        }

        lastSyncedFingerprint = fingerprint

        guard !available.isEmpty else {
            WidgetExportQueue.enqueue(name: "XiaoShiJiWidgetPhotoClear", reloadImmediate: true) {
                let dir = manifestURL.deletingLastPathComponent()
                Self.removeCachedDayFiles(dayNumber: dayNumber, in: containerURL, dir: dir)
                AppGroup.saveWidgetPhotosFallback(manifest: nil, imagesByIndex: [:], dayNumber: dayNumber)
            }
            return
        }

        let totalCount = available.count
        let orderedBottomToTop = orderForWidget(available, placements: placementByName)
        let selected = Array(orderedBottomToTop.suffix(AppGroup.maxWidgetPhotosPerDay))
        let scatteredFlag = computeIsScattered(
            filenames: selected.map(\.filename),
            placements: placementByName
        )

        WidgetExportQueue.enqueue(name: "XiaoShiJiWidgetPhotoSync", reloadImmediate: true) {
            let bgFM = FileManager.default
            let dir = manifestURL.deletingLastPathComponent()
            try? bgFM.createDirectory(at: dir, withIntermediateDirectories: true)

            var manifestItems: [WidgetPhotoSlotMeta] = []
            manifestItems.reserveCapacity(selected.count)
            var fallbackImagesByIndex: [Int: Data] = [:]

            for item in selected {
                guard let cgThumb = ImageIOProcessor.downsampleCGImage(from: item.fileURL, maxLongSide: Self.maxLongSide),
                      let jpegData = Self.compressedJPEGData(for: cgThumb) else {
                    continue
                }
                let slotIndex = manifestItems.count
                let targetURL = AppGroup.widgetPhotoURL(dayNumber: dayNumber, index: slotIndex, in: containerURL)
                try? jpegData.write(to: targetURL, options: [.atomic, .noFileProtection])
                fallbackImagesByIndex[slotIndex] = jpegData
                manifestItems.append(
                    WidgetPhotoSlotMeta(
                        index: slotIndex,
                        filename: item.filename,
                        normX: item.placement?.normX ?? 0,
                        normY: item.placement?.normY ?? 0,
                        angle: item.placement?.angle ?? 0,
                        isScattered: scatteredFlag,
                        stackGroupID: item.placement?.stackGroupID
                    )
                )
            }

            // 清理多余索引槽位与旧版单图文件
            for staleIndex in manifestItems.count..<AppGroup.maxWidgetPhotosPerDay {
                let staleURL = AppGroup.widgetPhotoURL(dayNumber: dayNumber, index: staleIndex, in: containerURL)
                if bgFM.fileExists(atPath: staleURL.path) {
                    try? bgFM.removeItem(at: staleURL)
                }
            }
            let legacyURL = AppGroup.widgetPhotoURL(dayNumber: dayNumber, in: containerURL)
            if bgFM.fileExists(atPath: legacyURL.path) {
                try? bgFM.removeItem(at: legacyURL)
            }

            guard !manifestItems.isEmpty else {
                if bgFM.fileExists(atPath: manifestURL.path) {
                    try? bgFM.removeItem(at: manifestURL)
                }
                AppGroup.saveWidgetPhotosFallback(manifest: nil, imagesByIndex: [:], dayNumber: dayNumber)
                return
            }

            let manifest = WidgetPhotoManifest(totalCount: totalCount, items: manifestItems)
            Self.writeManifest(manifest, to: manifestURL)
            AppGroup.saveWidgetPhotosFallback(
                manifest: manifest,
                imagesByIndex: fallbackImagesByIndex,
                dayNumber: dayNumber
            )
            Self.pruneOldDays(in: dir, keepingDayNumber: dayNumber)
            Self.logger.debug("Synced \(manifestItems.count, privacy: .public) widget photos for day \(dayNumber, privacy: .public) into \(AppGroup.activeIdentifier, privacy: .public)")
        }
    }

    /// 当用户在画布上拖拽、快滑散落、磁吸或收拢照片后，仅轻量更新排布清单（不重新压缩图片）并即时刷新小组件。
    public static func syncLayout(placements: [PhotoCanvasPlacement], dayNumber: Int) {
        guard let containerURL = AppGroup.containerURL else { return }
        let manifestURL = AppGroup.widgetPhotoManifestURL(dayNumber: dayNumber, in: containerURL)
        let placementsSnapshot = placements

        if let prev = lastSyncedFingerprint, prev.dayNumber == dayNumber {
            lastSyncedFingerprint = SyncFingerprint(
                dayNumber: dayNumber,
                filenames: prev.filenames,
                placements: placementsSnapshot,
                containerPath: containerURL.path
            )
        }

        WidgetExportQueue.enqueue(name: "XiaoShiJiWidgetLayoutSync", reloadImmediate: true) {
            guard let existingData = try? Data(contentsOf: manifestURL),
                  let existingManifest = try? JSONDecoder().decode(WidgetPhotoManifest.self, from: existingData),
                  !existingManifest.items.isEmpty else {
                return
            }

            let placementByName = Dictionary(
                placementsSnapshot.map { ($0.filename, $0) },
                uniquingKeysWith: { _, latest in latest }
            )

            let trackedNames = existingManifest.items.compactMap(\.filename)
            guard !trackedNames.isEmpty else { return }

            let scatteredFlag = Self.computeIsScattered(filenames: trackedNames, placements: placementByName)
            let updatedItems: [WidgetPhotoSlotMeta] = existingManifest.items
                .map { item -> (meta: WidgetPhotoSlotMeta, zOrder: Int) in
                    guard let name = item.filename, let p = placementByName[name] else {
                        return (item, item.index)
                    }
                    let updated = WidgetPhotoSlotMeta(
                        index: item.index,
                        filename: name,
                        normX: p.normX,
                        normY: p.normY,
                        angle: p.angle,
                        isScattered: scatteredFlag,
                        stackGroupID: p.stackGroupID
                    )
                    return (updated, p.zOrder)
                }
                .sorted { lhs, rhs in
                    if lhs.zOrder != rhs.zOrder {
                        return lhs.zOrder < rhs.zOrder
                    }
                    return lhs.meta.index < rhs.meta.index
                }
                .map(\.meta)

            let nextManifest = WidgetPhotoManifest(
                totalCount: max(existingManifest.totalCount, updatedItems.count),
                items: updatedItems
            )
            guard nextManifest != existingManifest else { return }

            Self.writeManifest(nextManifest, to: manifestURL)
            AppGroup.updateWidgetPhotosFallbackManifest(nextManifest, dayNumber: dayNumber)
        }
    }

    private static func orderForWidget(
        _ available: [ExportSource],
        placements: [String: PhotoCanvasPlacement]
    ) -> [ExportSource] {
        if available.contains(where: { placements[$0.filename] != nil }) {
            return available.enumerated()
                .sorted { lhs, rhs in
                    let lz = placements[lhs.element.filename]?.zOrder ?? (available.count - lhs.offset)
                    let rz = placements[rhs.element.filename]?.zOrder ?? (available.count - rhs.offset)
                    if lz != rz { return lz < rz }
                    return lhs.offset > rhs.offset
                }
                .map(\.element)
        }
        // `filenames` 默认新图在前，反转为从底到顶的渲染顺序
        return Array(available.reversed())
    }

    private nonisolated static func computeIsScattered(
        filenames: [String],
        placements: [String: PhotoCanvasPlacement]
    ) -> Bool {
        let matched = filenames.compactMap { placements[$0] }
        guard matched.count >= 2 else { return false }
        let distinctGroups = Set(matched.map(\.stackGroupID))
        if distinctGroups.count > 1 {
            return true
        }
        for i in 0..<matched.count {
            for j in (i + 1)..<matched.count {
                let dist = hypot(matched[i].normX - matched[j].normX, matched[i].normY - matched[j].normY)
                if dist > 0.06 {
                    return true
                }
            }
        }
        return false
    }

    private nonisolated static func writeManifest(_ manifest: WidgetPhotoManifest, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(manifest) else { return }
        try? data.write(to: url, options: [.atomic, .noFileProtection])
    }

    private nonisolated static func removeCachedDayFiles(dayNumber: Int, in containerURL: URL, dir: URL) {
        let fm = FileManager.default
        let legacyURL = AppGroup.widgetPhotoURL(dayNumber: dayNumber, in: containerURL)
        if fm.fileExists(atPath: legacyURL.path) {
            try? fm.removeItem(at: legacyURL)
        }
        let manifestURL = AppGroup.widgetPhotoManifestURL(dayNumber: dayNumber, in: containerURL)
        if fm.fileExists(atPath: manifestURL.path) {
            try? fm.removeItem(at: manifestURL)
        }
        for idx in 0..<AppGroup.maxWidgetPhotosPerDay {
            let indexedURL = AppGroup.widgetPhotoURL(dayNumber: dayNumber, index: idx, in: containerURL)
            if fm.fileExists(atPath: indexedURL.path) {
                try? fm.removeItem(at: indexedURL)
            }
        }
    }

    private nonisolated static func compressedJPEGData(for cgImage: CGImage) -> Data? {
        if let primary = ImageIOProcessor.encodeJPEG(cgImage, quality: preferredJPEGQuality),
           primary.count <= maxFileBytes {
            return primary
        }
        let fallbacks: [CGFloat] = [0.66, 0.54, 0.44]
        for quality in fallbacks {
            if let candidate = ImageIOProcessor.encodeJPEG(cgImage, quality: quality),
               candidate.count <= maxFileBytes {
                return candidate
            }
        }
        return ImageIOProcessor.encodeJPEG(cgImage, quality: 0.42)
    }

    private nonisolated static func pruneOldDays(in dir: URL, keepingDayNumber currentDay: Int) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        var filesByDay: [Int: (latestMod: Date, urls: [URL])] = [:]
        for url in files {
            guard let dayNum = extractDayNumber(fromFilename: url.lastPathComponent) else { continue }
            let modDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            var entry = filesByDay[dayNum] ?? (modDate, [])
            if modDate > entry.latestMod {
                entry.latestMod = modDate
            }
            entry.urls.append(url)
            filesByDay[dayNum] = entry
        }

        let otherDays = filesByDay
            .filter { $0.key != currentDay }
            .sorted { $0.value.latestMod > $1.value.latestMod }

        if otherDays.count > maxRetainedDays {
            for (_, bucket) in otherDays.dropFirst(maxRetainedDays) {
                for stale in bucket.urls {
                    try? fm.removeItem(at: stale)
                }
            }
        }
    }

    private nonisolated static func extractDayNumber(fromFilename name: String) -> Int? {
        guard name.hasPrefix("day-") else { return nil }
        let rest = name.dropFirst(4)
        var digits = ""
        for ch in rest {
            if ch.isNumber {
                digits.append(ch)
            } else {
                break
            }
        }
        return Int(digits)
    }
}
