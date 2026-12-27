//
//  WisdomRepository.swift
//
//  把「今天这一句」「数据库里的记录」「收藏」「阅读流水」四件事缝在一起。
//  界面只跟它说话，不直接碰 SwiftData，方便测试与以后换存储。
//
//  节点 2 新增：
//   · record(forDay:) 用于「回看往日」——没有读过的日子也能看（不落库）
//   · setNote / toggleFavorite 供今日页与石匣详情共用
//   · 阅读足迹在每次「翻开某一天」时记一笔（ReadingSession）
//

import Foundation
import SwiftData
import PencilKit
import OSLog
#if canImport(WidgetKit)
import WidgetKit
#endif

@MainActor
public struct WisdomRepository {

    private static let logger = Logger(subsystem: "com.example.xiaoshiji", category: "Repository")

    public let context: ModelContext
    public let daily: DailyWisdom

    public init(context: ModelContext, daily: DailyWisdom = DailyWisdom()) {
        self.context = context
        self.daily = daily
    }

    // MARK: - 今天

    /// 拿到今天这张卡片；没有就建一张（幂等：同一天永远只有一张）。
    @discardableResult
    public func openToday(now: Date = Date()) -> WisdomRecord {
        let dayNumber = daily.dayNumber(of: now)
        let wisdom = daily.today(now: now)

        if let existing = record(forDay: dayNumber) {
            existing.readCount += 1
            existing.lastSeenAt = now
            if isOnShelf(wisdomID: existing.wisdomID) && !existing.isFavorite {
                existing.isFavorite = true
            }
            save()
            return existing
        }

        let alreadySaved = isOnShelf(wisdomID: wisdom.id)
        let new = WisdomRecord(
            wisdomID: wisdom.id,
            dayNumber: dayNumber,
            day: daily.calendar.startOfDay(for: now),
            isFavorite: alreadySaved,
            firstSeenAt: now,
            lastSeenAt: now
        )
        context.insert(new)
        save()
        return new
    }

    /// 某一天的卡片（可能还没建）。
    public func record(forDay dayNumber: Int) -> WisdomRecord? {
        var descriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.dayNumber == dayNumber }
        )
        descriptor.fetchLimit = 1
        do {
            return try context.fetch(descriptor).first
        } catch {
            Self.logger.error("Failed to fetch WisdomRecord for day \(dayNumber): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// 打开过去的某一天（没有记录则落库，有则累加阅读次数）。
    @discardableResult
    public func openPast(date: Date, now: Date = Date()) -> WisdomRecord {
        let day = daily.calendar.startOfDay(for: date)
        let dayNumber = daily.dayNumber(of: day)
        if let existing = record(forDay: dayNumber) {
            existing.readCount += 1
            existing.lastSeenAt = now
            if isOnShelf(wisdomID: existing.wisdomID) && !existing.isFavorite {
                existing.isFavorite = true
            }
            save()
            return existing
        }

        let wisdom = daily.wisdom(on: day)
        let alreadySaved = isOnShelf(wisdomID: wisdom.id)
        let fresh = WisdomRecord(
            wisdomID: wisdom.id,
            dayNumber: dayNumber,
            day: day,
            isFavorite: alreadySaved,
            firstSeenAt: now,
            lastSeenAt: now
        )
        context.insert(fresh)
        save()
        return fresh
    }

    /// 按日期取（或按需创建）那张卡片——「回看往日」用。没有读过的日子不落库，只给一份现场构造的临时对象。
    public func peekRecord(on date: Date, now: Date = Date()) -> WisdomRecord? {
        let dayNumber = daily.dayNumber(of: date)
        if let existing = record(forDay: dayNumber) { return existing }
        let wisdom = daily.wisdom(on: date)
        return WisdomRecord(
            wisdomID: wisdom.id,
            dayNumber: dayNumber,
            day: daily.calendar.startOfDay(for: date),
            isFavorite: isOnShelf(wisdomID: wisdom.id),
            firstSeenAt: now,
            lastSeenAt: now,
            readCount: 0
        )
    }

    /// 距离今天最近的下一句（用来在「今日」页底部预告明天，不落库）。
    public func tomorrow(after now: Date = Date()) -> (date: Date, wisdom: Wisdom)? {
        daily.upcoming(from: now, days: 2).last
    }

    // MARK: - 收藏

    /// 查询某条语录是否在石匣里。
    public func isOnShelf(wisdomID: Int) -> Bool {
        shelfItem(for: wisdomID) != nil
    }

    /// 取石匣里的某一条收藏项。
    public func shelfItem(for wisdomID: Int) -> StoneShelfItem? {
        let target = wisdomID
        var descriptor = FetchDescriptor<StoneShelfItem>(
            predicate: #Predicate { $0.wisdomID == target }
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// 切换收藏：同时维护所有对应 WisdomRecord.isFavorite 与 StoneShelfItem 两处，保证一致。
    public func toggleFavorite(record: WisdomRecord, now: Date = Date()) {
        let currentlySaved = isOnShelf(wisdomID: record.wisdomID) || record.isFavorite
        if currentlySaved {
            removeFromShelf(wisdomID: record.wisdomID)
            record.isFavorite = false
            save()
        } else {
            addToShelf(
                wisdomID: record.wisdomID,
                caption: record.noteText,
                savedOnDay: record.day,
                now: now
            )
            record.isFavorite = true
            save()
        }
    }

    /// 把一条语录加进石匣（并同步把该语录对应的所有 WisdomRecord.isFavorite 置为 true）。
    ///
    /// - Returns: 新建/沿用的收藏项。
    @discardableResult
    public func addToShelf(
        wisdomID: Int,
        caption: String = "",
        savedOnDay: Date? = nil,
        now: Date = Date()
    ) -> StoneShelfItem? {
        guard WisdomLibrary.wisdom(id: wisdomID) != nil else { return nil }
        let trimmed = String(caption.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        let normalizedDay = daily.calendar.startOfDay(for: savedOnDay ?? now)

        let item: StoneShelfItem
        if let existing = shelfItem(for: wisdomID) {
            if !trimmed.isEmpty {
                existing.caption = trimmed
            }
            existing.savedAt = now
            item = existing
        } else {
            let created = StoneShelfItem(
                wisdomID: wisdomID,
                savedAt: now,
                savedOnDay: normalizedDay,
                caption: trimmed
            )
            context.insert(created)
            item = created
        }

        syncFavoriteFlag(true, forWisdomID: wisdomID)
        save()
        return item
    }

    /// 从石匣移除（同时把所有对应 WisdomRecord.isFavorite 归零）。
    public func removeFromShelf(wisdomID: Int) {
        let target = wisdomID
        let descriptor = FetchDescriptor<StoneShelfItem>(
            predicate: #Predicate { $0.wisdomID == target }
        )
        for item in (try? context.fetch(descriptor)) ?? [] {
            context.delete(item)
        }
        syncFavoriteFlag(false, forWisdomID: wisdomID)
        save()
    }

    private func syncFavoriteFlag(_ value: Bool, forWisdomID wisdomID: Int) {
        let target = wisdomID
        let recordDescriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.wisdomID == target }
        )
        for record in (try? context.fetch(recordDescriptor)) ?? [] {
            record.isFavorite = value
        }
    }

    // MARK: - 阅读流水

    /// 记录一次阅读（当天首次则 isFirstReadOfDay = true）。
    public func logReading(
        record: WisdomRecord,
        startedAt: Date = Date(),
        dwellSeconds: Double = 0,
        hadDoodle: Bool = false
    ) {
        let targetDay = record.dayNumber
        var existingDescriptor = FetchDescriptor<ReadingSession>(
            predicate: #Predicate { $0.dayNumber == targetDay }
        )
        existingDescriptor.fetchLimit = 1
        let hasReadToday = ((try? context.fetchCount(existingDescriptor)) ?? 0) > 0
        let session = ReadingSession(
            dayNumber: record.dayNumber,
            wisdomID: record.wisdomID,
            startedAt: startedAt,
            dwellSeconds: dwellSeconds,
            hadDoodle: hadDoodle,
            isFirstReadOfDay: !hasReadToday
        )
        context.insert(session)
        save()
    }

    /// 已经读过的日子数（去重）与读过的总次数。
    /// 直接使用 SQLite COUNT 查询，避免把全部 ReadingSession 行加载到内存。
    public func readingStats() -> (days: Int, visits: Int) {
        let visitsDescriptor = FetchDescriptor<ReadingSession>()
        let visits = (try? context.fetchCount(visitsDescriptor)) ?? 0

        let daysDescriptor = FetchDescriptor<WisdomRecord>(
            predicate: #Predicate { $0.readCount > 0 }
        )
        let days = (try? context.fetchCount(daysDescriptor)) ?? 0
        return (days, visits)
    }

    // MARK: - 备注、涂鸦与照片

    /// 写一句话批注（同时把收藏项上的 caption 更新到一致，并按需同步日历索引）。
    public func setNote(_ text: String, on record: WisdomRecord, syncCalendar: Bool = true) {
        record.noteText = text
        syncCaption(with: record)
        save()
        if syncCalendar {
            syncCalendarIndex()
        }
    }

    /// 更新仅存在于石匣中的收藏项批注（没有对应 WisdomRecord 时使用）。
    public func setShelfCaption(_ text: String, forWisdomID wisdomID: Int) {
        guard let item = shelfItem(for: wisdomID) else { return }
        item.caption = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        save()
    }

    /// 把 WisdomRecord.noteText 的前 80 字同步进对应的 StoneShelfItem。
    private func syncCaption(with record: WisdomRecord) {
        guard let item = shelfItem(for: record.wisdomID) else { return }
        item.caption = String(record.noteText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
    }

    /// 保存 PencilKit 涂鸦并按需同步日历索引（连续落笔时可传 `syncCalendar: false` 交由防抖任务统一落盘）。
    public func setDoodle(_ drawing: PKDrawing, on record: WisdomRecord, syncCalendar: Bool = true) {
        record.save(drawing: drawing)
        save()
        if syncCalendar {
            syncCalendarIndex()
        }
    }

    /// 向某一天的手帐记录追加一张照片文件名并按需同步日历索引。
    public func addPhoto(filename: String, to record: WisdomRecord, syncCalendar: Bool = true) {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !record.photoFilenames.contains(trimmed) {
            record.photoFilenames.append(trimmed)
        }
        save()
        if syncCalendar {
            syncCalendarIndex()
        }
    }

    /// 从某一天的手帐记录移除指定照片文件名并按需同步日历索引。
    public func removePhoto(filename: String, from record: WisdomRecord, syncCalendar: Bool = true) {
        record.photoFilenames.removeAll { $0 == filename }
        save()
        if syncCalendar {
            syncCalendarIndex()
        }
    }

    /// 重新排列某一天的手帐照片顺序并按需同步日历索引。
    public func reorderPhotos(_ filenames: [String], on record: WisdomRecord, syncCalendar: Bool = true) {
        var seen = Set<String>()
        record.photoFilenames = filenames.compactMap { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return nil }
            return trimmed
        }
        save()
        if syncCalendar {
            syncCalendarIndex()
        }
    }

    /// 扫描全部记录生成轻量日历状态索引，写入 App Group；仅在索引内容确有变更或显式要求时触发合并后的桌面小组件刷新。
    public func syncCalendarIndex(forceWidgetReload: Bool = false) {
        let descriptor = FetchDescriptor<WisdomRecord>()
        let records = (try? context.fetch(descriptor)) ?? []

        var index: [Int: JournalDayStatus] = [:]
        index.reserveCapacity(records.count)
        for record in records {
            let hasNote = !record.noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasDoodle = record.strokeCount > 0
            let photoCount = record.photoFilenames.count
            let status = JournalDayStatus(
                hasNote: hasNote,
                hasDoodle: hasDoodle,
                photoCount: photoCount
            )
            if status.hasAnyContent {
                index[record.dayNumber] = status
            }
        }

        let didChange = JournalCalendarIndex.save(index)
        #if canImport(WidgetKit)
        if didChange || forceWidgetReload {
            WidgetReloadScheduler.scheduleReload()
        }
        #endif
    }

    // MARK: - 落盘

    @discardableResult
    public func save() -> Bool {
        do {
            try context.save()
            return true
        } catch {
            // 本地数据库写失败时只可能是磁盘满或文件损坏；记录日志，不崩，留给下次操作再试。
            Self.logger.error("ModelContext save failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
