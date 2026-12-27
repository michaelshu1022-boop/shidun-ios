//
//  JournalPhotoStore.swift
//  小石记 · XiaoShiJi
//
//  每日手帐拍立得照片的本地磁盘存储与内存缓存。
//  照片按日编号分目录存放于 Application Support/JournalPhotos/day-<dayNumber>/<UUID>.jpg，
//  保存时自动规范方向并降采样至最长边 ≤ 1400pt、JPEG 0.82 压缩，
//  读取时经 NSCache 内存缓存，避免滑动底部日历栏时重复解码造成卡顿。
//

import Foundation
import UIKit

@MainActor
public enum JournalPhotoStore {

    private static let rootDirectoryName = "JournalPhotos"
    private static let maxLongSide: CGFloat = 1400
    private static let jpegCompressionQuality: CGFloat = 0.82

    private static let cache: NSCache<NSString, UIImage> = {
        let store = NSCache<NSString, UIImage>()
        store.countLimit = 48
        return store
    }()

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

    /// 同步删除磁盘文件并清理对应内存缓存。
    public static func delete(filename: String, dayNumber: Int) {
        guard let safeName = sanitizedFilename(filename) else { return }
        cache.removeObject(forKey: cacheKey(filename: safeName, dayNumber: dayNumber))

        guard let fileURL = photoFileURL(filename: safeName, dayNumber: dayNumber) else { return }
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: fileURL.path) {
            try? fileManager.removeItem(at: fileURL)
        }
    }

    // MARK: - 内部工具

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

    private static func sanitizedFilename(_ filename: String) -> String? {
        let base = URL(fileURLWithPath: filename).lastPathComponent
        guard !base.isEmpty, base != ".", base != ".." else { return nil }
        return base
    }

    private static func cacheKey(filename: String, dayNumber: Int) -> NSString {
        "day-\(dayNumber)/\(filename)" as NSString
    }

    private static func downsampleIfNeeded(_ image: UIImage, maxLongSide: CGFloat) -> UIImage? {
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
