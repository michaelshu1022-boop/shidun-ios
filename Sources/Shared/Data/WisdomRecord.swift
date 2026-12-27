//
//  WisdomRecord.swift
//  小石记 · XiaoShiJi
//
//  SwiftData 模型（一）：「这一天的这一句」。
//
//  设计要点
//  1. 一条记录 = 某个日期（用「日编号」做唯一键）的那条语录 + 用户给它的所有痕迹。
//     语录正文不存在数据库里（在 WisdomLibrary 里，按 id 取），所以改文案不会让旧数据错位。
//  2. wisdomID 只是「语录库里的下标」，日期才是主键的一部分：
//     同一条语录在不同年份出现时，可以有不同的收藏/涂鸦。
//  3. 涂鸦存外部文件（@ExternalStorage），不塞进数据库行里，避免每次查询都把几 MB 的 PKDrawing 读出来。
//

import Foundation
import SwiftData
import PencilKit

@Model
public final class WisdomRecord {

    /// 语录库里的编号（0…111）。
    public var wisdomID: Int

    /// 这一天在公历里的日编号（1970-01-01 起的天数）。与 DailyWisdom.dayNumber(of:) 同一定义。
    @Attribute(.unique) public var dayNumber: Int

    /// 这一天对应的日期（当天零点，本地时区）。
    public var day: Date

    /// 是否收进了「石匣」。
    public var isFavorite: Bool

    /// 第一次读到它的时刻（当天第一次打开即写入）。
    public var firstSeenAt: Date

    /// 最近一次读到它的时刻。
    public var lastSeenAt: Date

    /// 读过的次数（同一天重复打开只计数）。
    public var readCount: Int

    /// 用户写下的个人笔记；空串表示没写。
    public var noteText: String

    /// PencilKit 涂鸦的二进制（PKDrawing.dataRepresentation()）。
    /// 用 .externalStorage 存到文件里，只有真正需要时才加载。
    @Attribute(.externalStorage) public var doodleData: Data?

    /// 涂鸦最后一次保存的时刻。
    public var doodleUpdatedAt: Date?

    /// 涂鸦里有多少笔画（用来显示「你画了 7 笔」这种小标记；不解码也能读）。
    public var strokeCount: Int

    /// 这一天贴在手帐里的照片文件名列表（底层可选存储，确保 v1 数据库在 iOS 17 走 SwiftData 自动轻量迁移时不因旧行 NULL 崩溃）。
    public var photoFilenamesStorage: [String]? = nil

    public init(
        wisdomID: Int,
        dayNumber: Int,
        day: Date,
        isFavorite: Bool = false,
        firstSeenAt: Date = Date(),
        lastSeenAt: Date = Date(),
        readCount: Int = 1,
        noteText: String = "",
        doodleData: Data? = nil,
        strokeCount: Int = 0,
        photoFilenames: [String] = []
    ) {
        self.wisdomID = wisdomID
        self.dayNumber = dayNumber
        self.day = day
        self.isFavorite = isFavorite
        self.firstSeenAt = firstSeenAt
        self.lastSeenAt = lastSeenAt
        self.readCount = readCount
        self.noteText = noteText
        self.doodleData = doodleData
        self.doodleUpdatedAt = doodleData == nil ? nil : lastSeenAt
        self.strokeCount = strokeCount
        self.photoFilenamesStorage = photoFilenames.isEmpty ? nil : photoFilenames
    }
}

// MARK: - 便利方法

public extension WisdomRecord {

    /// 这条记录对应当前语录库里的哪一条（若语录库变动后下标越界，返回 nil）。
    var wisdom: Wisdom? {
        WisdomLibrary.wisdom(id: wisdomID)
    }

    /// 换成界面要用的文案；越界时用占位，绝不让界面空着。
    var displayText: String {
        wisdom?.text ?? Wisdom.placeholder.text
    }

    /// 这一天贴在手帐里的照片文件名列表（有序；照片本体存于磁盘 Application Support/JournalPhotos/day-<dayNumber>/）。
    /// 对外保持非可选 `[String]` 读写接口，底层经可选 `photoFilenamesStorage` 落库以保障 iOS 17 轻量迁移安全。
    var photoFilenames: [String] {
        get { photoFilenamesStorage ?? [] }
        set { photoFilenamesStorage = newValue.isEmpty ? nil : newValue }
    }

    /// 是否贴了至少一张照片。
    var hasPhotos: Bool {
        !photoFilenames.isEmpty
    }

    /// 是否留下了自己的东西（笔记、涂鸦或照片）。
    /// 用 strokeCount 判断涂鸦，避免触发 @Attribute(.externalStorage) 从磁盘加载二进制数据。
    var hasPersonalTouch: Bool {
        !noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || strokeCount > 0 || !photoFilenames.isEmpty
    }
}

// MARK: - PencilKit 桥接

public extension WisdomRecord {

    /// 从 PKDrawing 写入涂鸦（App 内保存时调用）；若画布已擦空则同步清除涂鸦数据。
    @MainActor
    func save(drawing: PKDrawing) {
        guard !drawing.strokes.isEmpty else {
            removeDoodle()
            return
        }
        doodleData = drawing.dataRepresentation()
        strokeCount = drawing.strokes.count
        doodleUpdatedAt = Date()
    }

    /// 读回 PKDrawing；没有涂鸦或数据损坏时返回 nil（不崩）。
    @MainActor
    var drawing: PKDrawing? {
        guard strokeCount > 0, let doodleData else { return nil }
        return try? PKDrawing(data: doodleData)
    }

    /// 清掉涂鸦。
    func removeDoodle() {
        doodleData = nil
        strokeCount = 0
        doodleUpdatedAt = Date()
    }
}
