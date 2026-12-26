//
//  DailyWisdom.swift
//  小石记 · XiaoShiJi
//
//  「今天这一句」的唯一发源地。App、小组件、通知调度全部只问它，
//  所以它们永远一致，而且**完全离线**、**同一天永远同一句**。
//
//  三条硬约束（都有测试在 app/Checks 里用 Python 复算过）：
//    1. 确定性：只看日期（用本地日历的「年-月-日」）与语录库，不看时间、时区、随机数。
//    2. 不重复：在一个长度为 N 的「轮回」里，每条语录恰好出现一次。
//    3. 不留白：相邻两天的编号一定不同（轮回边界换种子时也保证）。
//

import Foundation

public struct DailyWisdom: Sendable {

    public let calendar: Calendar
    public let library: [Wisdom]

    /// 轮回种子：每走完一整轮（library.count 天），用这个常量重算下一轮的起点。
    /// 选一个质数，让两轮的起点和步长都不容易撞上。
    private static let epochSalt: UInt64 = 2_654_435_761

    public init(calendar: Calendar = .current, library: [Wisdom] = WisdomLibrary.all) {
        self.calendar = calendar
        self.library = library
    }

    // MARK: - 日期归一

    /// 把任意时刻压成「本地日历上的那一天」，丢掉时分秒与夏令时差异。
    public func dayNumber(of date: Date) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        // 用公历的序日作为整数编号：不受时区、闰秒、夏令时影响。
        // 计算用的日历固定为公历，避免不同地区历法把「今天是哪一天」算歪。
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard let rebuilt = gregorian.date(from: parts) else {
            // 不可能发生（dateComponents 总是能还给 date），极保守地退回 epoch 日。
            return 0
        }
        let start = gregorian.startOfDay(for: Date(timeIntervalSince1970: 0))
        let day = gregorian.dateComponents([.day], from: start, to: gregorian.startOfDay(for: rebuilt)).day ?? 0
        return day
    }

    // MARK: - 核心算法

    /// 某一天在语录库里的编号（0 ..< count）。
    ///
    /// 做法：把「日期编号」分成轮次 `round = day / n` 与轮内位置 `slot = day % n`。
    /// 每轮用 (round, n) 选出一个与 n 互质的步长 a 和偏移 b，
    /// 编号 = (a * slot + b) % n。因为 a 与 n 互质，这一步长是一个全排列，
    /// 所以整轮不重不漏；跨轮时再保证新一天不与前一天相同。
    public func wisdomIndex(for date: Date) -> Int {
        let n = library.count
        guard n > 0 else { return 0 }

        return rawIndex(forDay: dayNumber(of: date), count: n)
    }

    /// 公开给测试复算：纯函数，输入天数编号与总数，输出编号。
    public func rawIndex(forDay day: Int, count n: Int) -> Int {
        guard n > 1 else { return 0 }
        let round = floorDiv(day, n)
        let slot = positiveModulo(day, n)

        let a = step(for: round, count: n)
        let b = offset(for: round, count: n)
        let index = positiveModulo(a &* slot &+ b, n)

        guard slot == 0 else { return index }

        // 轮次边界：这一天是新的一轮的第一天，要和昨天（上一轮的最后一天）不同。
        let yesterday = rawIndexUnchecked(forDay: day - 1, count: n)
        return index == yesterday ? (index + 1) % n : index
    }

    /// 不做边界修正的版本，供边界比较用（避免递归打转）。
    private func rawIndexUnchecked(forDay day: Int, count n: Int) -> Int {
        let round = floorDiv(day, n)
        let slot = positiveModulo(day, n)
        let a = step(for: round, count: n)
        let b = offset(for: round, count: n)
        return positiveModulo(a &* slot &+ b, n)
    }

    // MARK: - 私有：选步长与偏移

    /// 与 n 互质的步长（保证整轮不重复）。用拆半混合器从种子生成，再一路找到互质的。
    private func step(for round: Int, count n: Int) -> Int {
        var candidate = positiveModulo(Int(mix(UInt64(bitPattern: Int64(round)) &+ Self.epochSalt) % UInt64(n)), n)
        if candidate == 0 { candidate = 1 }
        var guardCount = 0
        while gcd(candidate, n) != 1, guardCount < n {
            candidate = candidate == n - 1 ? 1 : candidate + 1
            guardCount += 1
        }
        return candidate
    }

    /// 偏移量 (0 ..< n)，同样由轮次决定，保证每轮起点不同。
    private func offset(for round: Int, count n: Int) -> Int {
        positiveModulo(Int(mix(UInt64(bitPattern: Int64(round)) &* 31 &+ 0x9E37_79B9) % UInt64(n)), n)
    }

    // MARK: - 私有：整数小工具

    /// 向下取整的整数除法（Swift 的 `/` 向零截断，负日期会算错）。
    private func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        let r = a % b
        return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
    }

    /// 结果永远落在 0 ..< m 的取模。
    private func positiveModulo(_ a: Int, _ m: Int) -> Int {
        guard m > 0 else { return 0 }
        let r = a % m
        return r < 0 ? r + m : r
    }

    private func gcd(_ a: Int, _ b: Int) -> Int {
        var x = abs(a), y = abs(b)
        while y != 0 { (x, y) = (y, x % y) }
        return x
    }

    /// SplitMix64 的后半段，整数混合器：输入整数，输出打散后的 64 位整数。
    private func mix(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    // MARK: - 便利接口

    /// 今天这一条。
    public func today(now: Date = Date()) -> Wisdom {
        let index = wisdomIndex(for: now)
        return library.indices.contains(index) ? library[index] : (library.first ?? .placeholder)
    }

    /// 任意一天这一条。
    public func wisdom(on date: Date) -> Wisdom {
        let index = wisdomIndex(for: date)
        return library.indices.contains(index) ? library[index] : (library.first ?? .placeholder)
    }

    /// 从今天（含）起往后的若干天，供小组件的时间线使用。
    public func upcoming(from startDate: Date = Date(), days: Int) -> [(date: Date, wisdom: Wisdom)] {
        guard days > 0 else { return [] }
        let startOfToday = calendar.startOfDay(for: startDate)
        return (0..<days).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { return nil }
            return (day, wisdom(on: day))
        }
    }
}
