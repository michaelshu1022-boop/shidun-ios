//
//  DailyWisdom.swift
//  小石记 · XiaoShiJi
//
//  「今天这一句」的唯一发源地。App、小组件、通知调度全部只问它，
//  所以它们永远一致，而且**完全离线**、**同一天永远同一句**。
//
//  三条硬约束（都有测试在 Checks/verify.py 里用 Python 复算过）：
//    1. 确定性：只看本地公历的「年-月-日」与语录库，不受时区偏移、夏令时、非公历设置影响。
//    2. 不重复：在每一个长度为 N 的「轮回」里，每条语录恰好出现一次（严格双射）。
//    3. 不留白：任意相邻两天的编号一定不同（跨轮边界也保证）。
//

import Foundation

public struct DailyWisdom: Sendable {

    public let calendar: Calendar
    public let library: [Wisdom]

    /// 轮回种子：每走完一整轮（library.count 天），用这个常量重算下一轮的起点。
    /// 选一个质数，让两轮的起点和步长都不容易撞上。
    private static let epochSalt: UInt64 = 2_654_435_761

    public init(calendar: Calendar = .autoupdatingCurrent, library: [Wisdom] = WisdomLibrary.all) {
        self.calendar = calendar
        self.library = library
    }

    // MARK: - 日期归一

    /// 把任意时刻压成「本地公历上的那一天」（距 1970-01-01 的整数天数），
    /// 丢掉时分秒、时区正负偏移、夏令时及用户系统非公历历法差异。
    public func dayNumber(of date: Date) -> Int {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else {
            return 0
        }
        return Self.daysFromCivil(year: year, month: month, day: day)
    }

    /// Howard Hinnant 公历序日算法：返回 (year, month, day) 距离 1970-01-01 的天数。
    /// 纯整数运算，零分配，彻底规避 UTC 负时区下 epoch startOfDay 偏移 1 天的问题。
    private static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        let y = year - (month <= 2 ? 1 : 0)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400                                  // [0, 399]
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1 // [0, 365]
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy          // [0, 146096]
        return era * 146_097 + doe - 719_468
    }

    // MARK: - 核心算法

    /// 某一天在语录库里的编号（0 ..< count）。
    ///
    /// 做法：把「日期编号」分成轮次 `round = floorDiv(day, n)` 与轮内位置 `slot = day mod n`。
    /// 每轮选出一个与 n 互质的步长 a 和有效偏移 b，编号 = (a * slot + b) mod n。
    /// 偶数轮使用原始偏移；奇数轮若首尾与相邻偶数轮冲突，整体平移整轮的偏移 b（最多 +2），
    /// 因此既保证每一整轮都是严格全排列，又保证所有跨轮边界相邻两天绝不重复。
    public func wisdomIndex(for date: Date) -> Int {
        let n = library.count
        guard n > 0 else { return 0 }

        return rawIndex(forDay: dayNumber(of: date), count: n)
    }

    /// 公开给测试复算：纯函数，输入天数编号与总数，输出编号。
    public func rawIndex(forDay day: Int, count n: Int) -> Int {
        guard n > 1 else { return 0 }
        if n == 2 { return positiveModulo(day, 2) }

        let round = floorDiv(day, n)
        let slot = positiveModulo(day, n)
        let a = step(for: round, count: n)
        let b = effectiveOffset(for: round, step: a, count: n)
        return positiveModulo(a &* slot &+ b, n)
    }

    /// 计算某一轮的有效偏移：
    /// 偶数轮直接取原始偏移；奇数轮避开前一偶数轮末项与后一偶数轮首项，整轮同步平移。
    private func effectiveOffset(for round: Int, step a: Int, count n: Int) -> Int {
        var b = offset(for: round, count: n)
        guard positiveModulo(round, 2) == 1 else { return b }

        let prevA = step(for: round - 1, count: n)
        let prevB = offset(for: round - 1, count: n)
        let prevLast = positiveModulo(prevA &* (n - 1) &+ prevB, n)
        let nextFirst = offset(for: round + 1, count: n)

        // n >= 3 时，最多平移 2 次必定同时避开 prevLast 与 nextFirst。
        for _ in 0..<2 {
            let first = b
            let last = positiveModulo(a &* (n - 1) &+ b, n)
            if first != prevLast && last != nextFirst {
                break
            }
            b = (b + 1) % n
        }
        return b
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
