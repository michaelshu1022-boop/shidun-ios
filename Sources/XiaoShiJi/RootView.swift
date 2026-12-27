//
//  RootView.swift
//
//  App 的根容器（纯正 Grug 单纸面架构）：
//   · 首次启动（或在月历设置中重温）全屏展示可随手涂鸦的 GrugWelcomeView；
//   · 取消传统双 Tab 栏，主界面即全屏通透单纸面的 TodayScreen（底部内置手绘横向日历 Menu Bar）；
//   · 顶部安全区接入可切换的手绘状态栏 GrugStatusBar；
//   · 支持深链 xiaoshiji://today 与 xiaoshiji://calendar（直达手绘月历弹窗）。
//

import SwiftUI
import SwiftData
import UIKit

@MainActor
struct RootView: View {

    var isUsingInMemoryFallback: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PreferencesStore.self) private var preferences
    @State private var showFallbackBanner = false

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    var body: some View {
        ZStack {
            TodayScreen()
                .allowsHitTesting(preferences.hasFinishedFirstRun)
                .accessibilityHidden(!preferences.hasFinishedFirstRun)

            if !preferences.hasFinishedFirstRun {
                GrugWelcomeView(surface: preferences.surface) {
                    finishFirstRun()
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 1.02)))
                .zIndex(10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .top, spacing: 0) {
            topSystemChrome
        }
        .statusBarHidden(preferences.usesHandDrawnStatusBar)
        .animation(
            reduceMotion ? .none : .easeInOut(duration: 0.30),
            value: preferences.hasFinishedFirstRun
        )
        .animation(
            reduceMotion ? .none : .easeInOut(duration: 0.28),
            value: preferences.surface
        )
        .onAppear {
            if isUsingInMemoryFallback {
                showFallbackBanner = true
            }
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
    }

    // MARK: - 顶部手绘状态栏与异常退回提示

    @ViewBuilder
    private var topSystemChrome: some View {
        let showsStatusBar = preferences.usesHandDrawnStatusBar
        let showsFallback = showFallbackBanner && preferences.hasFinishedFirstRun

        if showsStatusBar || showsFallback {
            VStack(spacing: 0) {
                if showsStatusBar {
                    GrugStatusBar(palette: palette)
                        .background(
                            palette.background
                                .opacity(preferences.hasFinishedFirstRun ? 0.96 : 0.0)
                                .ignoresSafeArea(edges: .top)
                        )
                }

                if showsFallback {
                    fallbackBanner
                }
            }
        }
    }

    private var fallbackBanner: some View {
        HStack(spacing: 8) {
            Text("本地存储初始化异常，本次手帐暂存于内存。")
                .grugText(.caption)
                .foregroundStyle(palette.ink)
            Spacer()
            Button("知道了") {
                showFallbackBanner = false
            }
            .font(GrugFont.label)
            .foregroundStyle(palette.seal)
            .frame(minWidth: 44, minHeight: 36)
            .buttonStyle(.grugPress)
        }
        .padding(.horizontal, Metrics.pagePadding)
        .padding(.vertical, 8)
        .background(palette.seal.opacity(0.14))
    }

    // MARK: - 首次引导与深链路由

    private func finishFirstRun() {
        if reduceMotion {
            preferences.hasFinishedFirstRun = true
        } else {
            withAnimation(.easeInOut(duration: 0.30)) {
                preferences.hasFinishedFirstRun = true
            }
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "xiaoshiji" else { return }
        if !preferences.hasFinishedFirstRun {
            preferences.hasFinishedFirstRun = true
        }

        let host = url.host?.lowercased() ?? ""
        let firstPath = url.pathComponents.dropFirst().first?.lowercased() ?? ""
        let target = host.isEmpty ? firstPath : host

        switch target {
        case "calendar":
            NotificationCenter.default.post(name: .openJournalCalendar, object: nil)
        default:
            NotificationCenter.default.post(name: .jumpToToday, object: nil)
        }
    }
}

extension Notification.Name {
    /// 点击小组件或深链 `xiaoshiji://today` 回到今日手帐时发出。
    static let jumpToToday = Notification.Name("xiaoshiji.jumpToToday")
    /// 点击日历小组件或深链 `xiaoshiji://calendar` 唤起手绘月历弹窗时发出。
    static let openJournalCalendar = Notification.Name("xiaoshiji.openJournalCalendar")
}

#Preview {
    RootView()
        .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
        .modelContainer(XiaoShiJiModelContainer.preview)
}
