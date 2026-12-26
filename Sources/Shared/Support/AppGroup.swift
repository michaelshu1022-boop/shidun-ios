//
//  AppGroup.swift
//  小石记 · XiaoShiJi
//
//  App 与桌面小组件共用的「同一个口袋」：App Group 容器。
//  只有这个常量里的值需要和 Resources/XiaoShiJi.entitlements 保持一致。
//

import Foundation

public enum AppGroup {
    /// 与 Resources/XiaoShiJi.entitlements 里的 application-groups 必须一致。
    public static let identifier = "group.com.example.xiaoshiji"

    /// 共享的 UserDefaults（小组件读今日语录、读偏好都用它).
    public static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }

    /// 共享的磁盘目录，不存在时返回 nil（沙盒受限时的保守退化）。
    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }
}
