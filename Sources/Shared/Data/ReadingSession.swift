//
//  ReadingSession.swift
//  SwiftData 模型（三）：阅读历史里的一条流水。
//
//  与 WisdomRecord 分工：
//  · WisdomRecord 是「那一天的那张卡片」，一天一条，可买可藏；
//  · ReadingSession 是「每次真正看到它的动作」，用来画一条「读过的路」——
//    哪几天读了、读了多久、读了有几笔。
//  一天可以有很多条流水（比如早上打开一次、晚上又打开一次）。
//

import Foundation
import SwiftData

@Model
public final class ReadingSession {

    /// 对应哪一天（WisdomRecord.dayNumber）。
    public var dayNumber: Int

    /// 对应哪条语录（WisdomLibrary 下标）。
    public var wisdomID: Int

    /// 这一次打开的时刻。
    public var startedAt: Date

    /// 这一次停留了多少秒（离开页面或进入后台时回填；0 表示还没结束）。
    public var dwellSeconds: Double

    /// 这次结束时，那张卡片上有没有留下笔迹或笔记。
    public var hadDoodle: Bool

    /// 是不是一次「新的一天」的首次阅读（用于把周历上的第一天点亮）。
    public var isFirstReadOfDay: Bool

    public init(
        dayNumber: Int,
        wisdomID: Int,
        startedAt: Date = Date(),
        dwellSeconds: Double = 0,
        hadDoodle: Bool = false,
        isFirstReadOfDay: Bool = false
    ) {
        self.dayNumber = dayNumber
        self.wisdomID = wisdomID
        self.startedAt = startedAt
        self.dwellSeconds = dwellSeconds
        self.hadDoodle = hadDoodle
        self.isFirstReadOfDay = isFirstReadOfDay
    }
}
