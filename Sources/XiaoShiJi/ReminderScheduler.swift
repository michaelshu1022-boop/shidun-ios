//
//  ReminderScheduler.swift
//
//  每日提醒：全部用系统的本地通知（UNUserNotificationCenter），不联网、不上传。
//
//  做法：一次排未来 14 天，每天一条，时间取用户设的钟点，
//  内容取那一天真正会看到的那一句（和 App、小组件用的是同一套每日映射）。
//  App 启动、回到前台、改了设置，都会重排一遍；所以日期不会错位。
//
//  并发：`@MainActor`，UNUserNotificationCenter 的 async 接口直接 await，
//  回调都留在主 actor 上，不跨线程碰界面状态。
//

import Foundation
@preconcurrency import UserNotifications
import Observation

/// 每日提醒的调度器。
@MainActor
@Observable
final class ReminderScheduler {

    /// 一次排多少天（离线也够用，回到前台会补）。
    static let horizonDays = 14
    /// 通知的固定 identifier 前缀，方便重排时先清掉旧的。
    static let identifierPrefix = "xiaoshiji.daily."

    /// 系统通知权限的状态（给界面显示用）。
    enum PermissionState: Equatable {
        case notDetermined
        case authorized
        case denied
    }

    /// 最近一次排程的结果（界面上给个轻提示）。
    enum ScheduleOutcome: Equatable {
        case idle
        case scheduled(days: Int)
        case denied
        case failed
    }

    private let center: UNUserNotificationCenter
    private let calendar: Calendar

    private(set) var permission: PermissionState = .notDetermined
    private(set) var outcome: ScheduleOutcome = .idle

    init(
        center: UNUserNotificationCenter = .current(),
        calendar: Calendar = .autoupdatingCurrent
    ) {
        self.center = center
        self.calendar = calendar
    }

    // MARK: 权限

    /// 读一下现在的权限状态（不弹窗）。
    func refreshPermission() async {
        let settings = await center.notificationSettings()
        permission = Self.map(settings.authorizationStatus)
    }

    /// 需要时向系统要权限（只在「未决定」时才会弹窗）。
    func requestPermissionIfNeeded() async -> PermissionState {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                permission = granted ? .authorized : .denied
            } catch {
                permission = .denied
            }
        default:
            permission = Self.map(settings.authorizationStatus)
        }
        return permission
    }

    private nonisolated static func map(_ status: UNAuthorizationStatus) -> PermissionState {
        switch status {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }

    // MARK: 排程

    /// 按当前设置重排：先把旧的都撤掉，再按需排未来两周。
    /// - Parameters:
    ///   - enabled: 每日提醒是否开启
    ///   - minutes: 从当天 0 点起的分钟数（默认 7:30 = 450 由 PreferencesStore 给）
    ///   - now: 现在（测试/预览可传）
    @discardableResult
    func reschedule(enabled: Bool, minutes: Int, now: Date = Date()) async -> ScheduleOutcome {
        await removeAllPending()

        guard enabled else {
            outcome = .idle
            return .idle
        }

        let state = await requestPermissionIfNeeded()
        guard state == .authorized else {
            outcome = .denied
            return .denied
        }

        let clamped = max(0, min(24 * 60 - 1, minutes))
        let plans = Self.plan(
            from: now,
            minutes: clamped,
            days: Self.horizonDays,
            calendar: calendar
        )

        var scheduled = 0
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = "小石记"
            content.body = plan.text
            content.sound = .default
            content.threadIdentifier = "xiaoshiji.daily"

            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: plan.date)
            components.calendar = calendar
            components.second = 0

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: Self.identifierPrefix + plan.identifier,
                content: content,
                trigger: trigger
            )
            do {
                try await center.add(request)
                scheduled += 1
            } catch {
                outcome = .failed
                return .failed
            }
        }

        outcome = .scheduled(days: scheduled)
        return .scheduled(days: scheduled)
    }

    /// 撤掉所有还没送出的每日通知。
    func removeAllPending() async {
        let pending = await center.pendingNotificationRequests()
        let ids = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(Self.identifierPrefix) }
        if !ids.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    // MARK: 排期计算（纯函数，可单独验）

    /// 一条待排的通知：什么时候、说哪一句。
    struct Plan: Equatable, Sendable {
        let identifier: String
        let date: Date
        let text: String
    }

    /// 从 `now` 起算出未来 `days` 天、每天 `minutes` 分的通知。
    /// 今天那个时间若已经过去，就从明天开始，避免一打开就立刻响。
    nonisolated static func plan(
        from now: Date,
        minutes: Int,
        days: Int,
        calendar: Calendar
    ) -> [Plan] {
        let daily = DailyWisdom(calendar: calendar)
        let hour = minutes / 60
        let minute = minutes % 60

        var result: [Plan] = []
        var used = 0
        var offset = 0
        // 最多往后看 days + 1 天，防止时区/夏令时把首日挤掉
        while used < days && offset <= days + 1 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { break }
            var components = calendar.dateComponents([.year, .month, .day], from: day)
            components.hour = hour
            components.minute = minute
            components.second = 0
            if let fireDate = calendar.date(from: components), fireDate > now {
                let wisdom = daily.wisdom(on: fireDate)
                let stamp = componentsForIdentifier(calendar.dateComponents([.year, .month, .day], from: fireDate))
                result.append(
                    Plan(
                        identifier: "daily.\(stamp)",
                        date: fireDate,
                        text: wisdom.text
                    )
                )
                used += 1
            }
            offset += 1
        }
        return result
    }

    private nonisolated static func componentsForIdentifier(_ components: DateComponents) -> String {
        let y = components.year ?? 0
        let m = components.month ?? 0
        let d = components.day ?? 0
        return String(format: "%04d%02d%02d", y, m, d)
    }
}
