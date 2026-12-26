//
//  XiaoShiJiApp.swift
//
//  入口。这一节点只做：拿到数据库容器、拿到偏好、把「今日」放出来。
//  引导页、涂鸦画布、石匣列表这些界面放下一节点。
//

import SwiftUI
import SwiftData

@main
struct XiaoShiJiApp: App {

    @State private var preferences = PreferencesStore()
    private let container: ModelContainer

    init() {
        do {
            container = try XiaoShiJiModelContainer.makeContainer()
        } catch {
            // 万一磁盘上的库损坏（极罕见），退回内存库让 App 仍能打开，让用户至少能读今天这一句。
            assertionFailure("数据库打不开: \(error)")
            container = XiaoShiJiModelContainer.makePreviewContainer()
        }
    }

    var body: some Scene {
        WindowGroup {
            TodayScreen()
                .environment(preferences)
                .preferredColorScheme(colorScheme)
        }
        .modelContainer(container)
    }

    /// 纸面主题 → 系统配色方案。
    private var colorScheme: ColorScheme? {
        switch preferences.surface {
        case .paper: return .light
        case .cave: return .dark
        case .system: return nil
        }
    }
}
