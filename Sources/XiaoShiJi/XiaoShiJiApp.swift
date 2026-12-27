//
//  XiaoShiJiApp.swift
//
//  入口。拿到数据库容器、拿到偏好、把根视图放出来。
//

import SwiftUI
import SwiftData
import OSLog

@main
struct XiaoShiJiApp: App {

    private static let logger = Logger(subsystem: "com.example.xiaoshiji", category: "App")

    @State private var preferences: PreferencesStore
    private let container: ModelContainer
    private let isUsingInMemoryFallback: Bool

    init() {
        GrugFont.registerIfNeeded()
        _preferences = State(initialValue: MainActor.assumeIsolated {
            PreferencesStore()
        })
        do {
            container = try XiaoShiJiModelContainer.makeContainer()
            isUsingInMemoryFallback = false
        } catch {
            // 万一磁盘上的库损坏（极罕见），退回内存库让 App 仍能打开，并提示用户。
            Self.logger.error("Failed to open persistent ModelContainer: \(error.localizedDescription, privacy: .public)")
            container = XiaoShiJiModelContainer.makePreviewContainer()
            isUsingInMemoryFallback = true
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(isUsingInMemoryFallback: isUsingInMemoryFallback)
                .environment(preferences)
                .font(GrugFont.body)
                .preferredColorScheme(colorScheme)
        }
        .modelContainer(container)
    }

    /// 9 套纸面主题 → 系统配色方案（暖白纸/晴空/薄荷/晨黄/暖陶为浅色，暗洞/松林/夜海为深色，随系统交由系统决定）。
    @MainActor
    private var colorScheme: ColorScheme? {
        guard let prefersDark = preferences.surface.prefersDarkInterface else {
            return nil
        }
        return prefersDark ? .dark : .light
    }
}
