//
//  StoneShelf.swift
//  SwiftData 模型（二）：石匣里的一条收藏。
//
//  为什么在 WisdomRecord.isFavorite 之外还要一张「收藏表」？
//  · 收藏是用户明确按下的动作，应该在各种排序、筛选里立得住，也能带自己的备注。
//  · 收藏与「某一天」脱钩：同一条语录换了年份再遇到，仍然知道自己被收藏过（按 wisdomID 独立记录）。
//  · 语录库将来扩写时，收藏表不受日期约束，不会跟着变。
//
//  两者同步规则见 WisdomRepository.toggleFavorite(_:context:)。
//

import Foundation
import SwiftData

@Model
public final class StoneShelfItem {

    /// 语录库编号；两条不同日期的同一句只对应一条收藏。
    @Attribute(.unique) public var wisdomID: Int

    /// 收藏时刻。
    public var savedAt: Date

    /// 收藏时的日期（哪天收的，便于「上个月捡的」这类回顾）。
    public var savedOnDay: Date

    /// 当时给这一句写的一句话备注（来自那一天的个人笔记，取前 80 字；可空）。
    public var caption: String

    public init(
        wisdomID: Int,
        savedAt: Date = Date(),
        savedOnDay: Date = Date(),
        caption: String = ""
    ) {
        self.wisdomID = wisdomID
        self.savedAt = savedAt
        self.savedOnDay = savedOnDay
        self.caption = caption
    }
}

public extension StoneShelfItem {
    var wisdom: Wisdom? {
        WisdomLibrary.wisdom(id: wisdomID)
    }

    var displayText: String {
        wisdom?.text ?? Wisdom.placeholder.text
    }
}
