//
//  RootView.swift
//
//  App 的根：
//   · 首次启动（或从石匣重温）展示可随手涂鸦的全屏 GrugWelcomeView；
//   · 顶部安全区接入 ADA 2026 亮点的手绘状态栏 GrugStatusBar（随偏好开关隐藏/恢复系统状态栏）；
//   · 两个页签（今日 / 石匣）同时保活，配轻盈手绘底部导航栏（GrugFont + 手绘选中墨圈 + GrugPressStyle），
//     进入石匣详情页时自动隐藏底栏。
//

import SwiftUI
import SwiftData
import UIKit

enum RootTab: String, CaseIterable, Identifiable, Sendable {
    case today
    case shelf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "今日"
        case .shelf: return "石匣"
        }
    }

    var grugIcon: GrugIconKind {
        switch self {
        case .today: return .sun
        case .shelf: return .shelf
        }
    }
}

@MainActor
struct RootView: View {

    var isUsingInMemoryFallback: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PreferencesStore.self) private var preferences
    @State private var tab: RootTab = .today
    @State private var shelfPath = NavigationPath()
    @State private var showFallbackBanner = false

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    private var showsTabBar: Bool {
        !(tab == .shelf && !shelfPath.isEmpty)
    }

    var body: some View {
        ZStack {
            mainShell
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
        .onAppear {
            if isUsingInMemoryFallback {
                showFallbackBanner = true
            }
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
    }

    // MARK: - 主双 Tab 容器（保活不销毁）

    private var mainShell: some View {
        ZStack {
            TodayScreen()
                .opacity(tab == .today ? 1 : 0)
                .allowsHitTesting(tab == .today)
                .accessibilityHidden(tab != .today)

            NavigationStack(path: $shelfPath) {
                ShelfScreen()
                    .navigationDestination(for: StoneDetailRoute.self) { route in
                        StoneDetailView(route: route)
                    }
            }
            .opacity(tab == .shelf ? 1 : 0)
            .allowsHitTesting(tab == .shelf)
            .accessibilityHidden(tab != .shelf)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsTabBar {
                tabBar
            }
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
            Text("本地存储初始化异常，本次记录仅暂存于内存。")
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

    // MARK: - 导航与深链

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
        guard url.scheme == "xiaoshiji" else { return }
        if !preferences.hasFinishedFirstRun {
            preferences.hasFinishedFirstRun = true
        }
        shelfPath = NavigationPath()
        if reduceMotion {
            tab = .today
        } else {
            withAnimation(.easeInOut(duration: 0.16)) { tab = .today }
        }
        NotificationCenter.default.post(name: .jumpToToday, object: nil)
    }

    // MARK: - 轻盈手绘底部导航栏

    private var tabBar: some View {
        HStack(spacing: 12) {
            ForEach(RootTab.allCases) { item in
                let isSelected = tab == item
                Button {
                    guard tab != item else { return }
                    if reduceMotion {
                        tab = item
                    } else {
                        withAnimation(.easeInOut(duration: 0.16)) { tab = item }
                    }
                    if preferences.hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                } label: {
                    VStack(spacing: 3) {
                        GrugIcon(item.grugIcon, size: 19, lineWidth: isSelected ? 2.0 : 1.5)
                            .rotationEffect(.degrees(isSelected ? -4 : 0))
                        Text(item.title)
                            .font(GrugFont.label)
                            .tracking(0.4)
                    }
                    .foregroundStyle(isSelected ? palette.ink : palette.soft.opacity(0.76))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 6)
                    .frame(minWidth: 96, minHeight: 48)
                    .contentShape(Rectangle())
                    .background {
                        if isSelected {
                            ZStack {
                                SketchInkCircleShape(seed: item == .today ? 1.8 : 4.2)
                                    .fill(palette.ink.opacity(0.08))
                                SketchInkCircleShape(seed: item == .today ? 1.8 : 4.2)
                                    .stroke(
                                        palette.ink.opacity(0.70),
                                        style: StrokeStyle(lineWidth: 1.55, lineCap: .round, lineJoin: .round)
                                    )
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background(
            ZStack(alignment: .top) {
                palette.background
                    .opacity(0.97)
                    .ignoresSafeArea(edges: .bottom)
                SketchUnderline(seed: 1.2)
                    .stroke(palette.ink.opacity(0.24), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(height: 4)
                    .padding(.horizontal, 20)
            }
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("底部导航")
    }
}

// MARK: - 手绘选中墨圈（纯 SwiftUI Shape，严格 Sendable）

private struct SketchInkCircleShape: Shape, Sendable {
    let seed: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard rect.width > 8, rect.height > 8 else { return p }
        let w = rect.width
        let h = rect.height
        let x = rect.minX
        let y = rect.minY
        let dx = sin(seed) * 1.4
        let dy = cos(seed * 1.3) * 1.2

        p.move(to: CGPoint(x: x + w * 0.18 + dx, y: y + h * 0.14 + dy))
        p.addCurve(
            to: CGPoint(x: x + w * 0.84 - dx, y: y + h * 0.16 - dy),
            control1: CGPoint(x: x + w * 0.42, y: y - 1.2),
            control2: CGPoint(x: x + w * 0.66, y: y + 1.8)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.85 + dx, y: y + h * 0.86 + dy),
            control1: CGPoint(x: x + w + 1.6, y: y + h * 0.34),
            control2: CGPoint(x: x + w - 0.8, y: y + h * 0.70)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.16 - dx, y: y + h * 0.84 - dy),
            control1: CGPoint(x: x + w * 0.62, y: y + h + 1.4),
            control2: CGPoint(x: x + w * 0.36, y: y + h - 1.2)
        )
        p.addCurve(
            to: CGPoint(x: x + w * 0.21 + dx, y: y + h * 0.19 + dy),
            control1: CGPoint(x: x - 1.4, y: y + h * 0.64),
            control2: CGPoint(x: x + 0.9, y: y + h * 0.28)
        )
        return p
    }
}

extension Notification.Name {
    /// 点击小组件或深链回到今日主卡片时发出。
    static let jumpToToday = Notification.Name("xiaoshiji.jumpToToday")
}

#Preview {
    RootView()
        .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
        .modelContainer(XiaoShiJiModelContainer.preview)
}
