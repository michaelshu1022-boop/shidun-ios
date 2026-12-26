//
//  DailyWisdomScheduler.swift
//
//  每日提醒（UserNotifications）。只有本地通知，不推送、不联网。
//
//  这一节点只做「算时间 + 注册/撤销」的部分，真正向用户要授权的那一步
//  （UNUserNotificationCenter.requestAuthorization）放在 App 启动流程里，
//  由下一节点的引导页调用 requestAuthorizationIfNeeded()。
//

import Foundation
@preconcurrency import UserNotifications

public struct DailyWisdomScheduler: @unchecked Sendable {

    public let center: UNUserNotificationCenter
    public let calendar: Calendar

    /// 固定标识：每天只应有一条待发的提醒，重排时按组替换或清除。
    public static let requestIdentifiers = (0..<7).map { "xiaoshiji.daily.\($0)" }

    public init(center: UNUserNotificationCenter = .current(), calendar: Calendar = .autoupdatingCurrent) {
        self.center = center
        self.calendar = calendar
    }

    // MARK: - 权限

    /// 当前授权状态（不弹窗）。
    public func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus
    }

    /// 需要时向用户要授权；已经决定过就不再问。返回最终是否被允许。
    @discardableResult
    public func requestAuthorizationIfNeeded() async -> Bool {
        let status = await authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        @unknown default:
            return false
        }
    }

    // MARK: - 排程

    /// 重排每日提醒：关闭时移除待发提醒；开启时用相同标识符原子替换 7 条按星期的重复提醒，
    /// 避免异步 remove 与 add 并发竞态把刚排好的提醒误删。
    public func reschedule(enabled: Bool, hour: Int, minute: Int, body: String) async {
        guard enabled else {
            center.removePendingNotificationRequests(withIdentifiers: Self.requestIdentifiers)
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "新石头到了"
        content.body = body
        content.sound = .default
        content.threadIdentifier = "xiaoshiji.daily"

        var components = DateComponents()
        components.calendar = calendar
        components.hour = max(0, min(23, hour))
        components.minute = max(0, min(59, minute))

        for weekday in 1...7 {
            components.weekday = weekday
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let request = UNNotificationRequest(
                identifier: "xiaoshiji.daily.\(weekday - 1)",
                content: content,
                trigger: trigger
            )
            do {
                try await center.add(request)
            } catch {
                // 添加失败（比如用户没授权）时静默跳过，不打断主流程。
                continue
            }
        }
    }

    /// 预演：算出未来 `days` 天每次提醒会在什么时刻响（测试与调试用）。
    public func plannedFireDates(from now: Date = Date(), hour: Int, minute: Int, days: Int = 7) -> [Date] {
        var result: [Date] = []
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = max(0, min(23, hour))
        components.minute = max(0, min(59, minute))
        components.second = 0
        guard var cursor = calendar.date(from: components) else { return [] }
        if cursor < now {
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? cursor
        }
        for _ in 0..<max(0, days) {
            result.append(cursor)
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? cursor
        }
        return result
    }
}
