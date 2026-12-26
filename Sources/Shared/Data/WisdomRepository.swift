//
//  WisdomRepository.swift
//
//  把「今天这一句」「数据库里的记录」「收藏」「阅读流水」四件事缝在一起。
//  界面只跟它说话，不直接碰 SwiftData，方便测试与以后换存储。
//

import Foundation
import SwiftData
import PencilKit

@MainActor
public struct WisdomRepository {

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
            save()
            return existing
        }

        let new = WisdomRecord(
            wisdomID: wisdom.id,
            dayNumber: dayNumber,
            day: daily.calendar.startOfDay(for: now)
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
        return try? context.fetch(descriptor).first
    }

    /// 距离今天最近的下一句（用来在「今日」页底部预告明天，不落库）。
    public func tomorrow(after now: Date = Date()) -> (date: Date, wisdom: Wisdom)? {
        daily.upcoming(from: now, days: 2).last
    }

    // MARK: - 收藏

    /// 切换收藏：同时维护 WisdomRecord.isFavorite 与 StoneShelfItem 两处，保证一致。
    public func toggleFavorite(record: WisdomRecord, now: Date = Date()) {
        let newValue = !record.isFavorite
        record.isFavorite = newValue

        // SwiftData 的 #Predicate 不能捕获「某个对象的属性」，先取出纯值再比较。
        let targetWisdomID = record.wisdomID
        let shelfDescriptor = FetchDescriptor<StoneShelfItem>(
            predicate: #Predicate { $0.wisdomID == targetWisdomID }
        )
        let fetched: [StoneShelfItem] = (try? context.fetch(shelfDescriptor)) ?? []
        let existing: StoneShelfItem? = fetched.first

        if newValue {
            let caption = String(
                record.noteText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)
            )
            if let existing {
                existing.savedAt = now
                existing.caption = caption
            } else {
                let item = StoneShelfItem(
                    wisdomID: record.wisdomID,
                    savedAt: now,
                    savedOnDay: record.day,
                    caption: caption
                )
                context.insert(item)
            }
        } else if let existing {
            context.delete(existing)
        }
        save()
    }

    // MARK: - 阅读流水

    /// 记录一次阅读（当天首次则 isFirstReadOfDay = true）。
    public func logReading(
        record: WisdomRecord,
        startedAt: Date = Date(),
        dwellSeconds: Double = 0,
        hadDoodle: Bool = false
    ) {
        let isFirst = record.readCount <= 1
        let session = ReadingSession(
            dayNumber: record.dayNumber,
            wisdomID: record.wisdomID,
            startedAt: startedAt,
            dwellSeconds: dwellSeconds,
            hadDoodle: hadDoodle,
            isFirstReadOfDay: isFirst
        )
        context.insert(session)
        save()
    }

    // MARK: - 备注与涂鸦

    /// 写一句话批注。
    public func setNote(_ text: String, on record: WisdomRecord) {
        record.noteText = text
        save()
    }

    /// 保存 PencilKit 涂鸦。
    public func setDoodle(_ drawing: PKDrawing, on record: WisdomRecord) {
        record.save(drawing: drawing)
        save()
    }

    // MARK: - 落盘

    private func save() {
        do {
            try context.save()
        } catch {
            // 本地数据库写失败时只可能是磁盘满或文件损坏；不崩，留给下次操作再试。
            assertionFailure("保存失败: \(error)")
        }
    }
}
