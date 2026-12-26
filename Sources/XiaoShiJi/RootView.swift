//
//  RootView.swift
//
//  App 的根：两个页签（今日 / 石匣），一条很轻的底部导航。
//  两个页签同时保持存活（不随切换销毁），避免重复计次或丢失编辑/筛选状态；
//  进入石匣详情页时自动隐藏底栏，并用 safeAreaInset 配合键盘避让。
//

import SwiftUI
import SwiftData

enum RootTab: String, CaseIterable, Identifiable {
    case today
    case shelf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "今日"
        case .shelf: return "石匣"
        }
    }

    var icon: String {
        switch self {
        case .today: return "sun.min"
        case .shelf: return "archivebox"
        }
    }

    var selectedIcon: String {
        switch self {
        case .today: return "sun.min.fill"
        case .shelf: return "archivebox.fill"
        }
    }
}

@MainActor
struct RootView: View {

    var isUsingInMemoryFallback: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab: RootTab = .today
    @State private var shelfPath = NavigationPath()
    @State private var showFallbackBanner = false

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }
    private var showsTabBar: Bool {
        !(tab == .shelf && !shelfPath.isEmpty)
    }

    var body: some View {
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
        .safeAreaInset(edge: .top, spacing: 0) {
            if showFallbackBanner {
                HStack(spacing: 8) {
                    Text("本地存储初始化异常，本次记录仅暂存于内存。")
                        .font(TypeStyle.footnote)
                        .foregroundStyle(palette.ink)
                    Spacer()
                    Button("知道了") {
                        showFallbackBanner = false
                    }
                    .font(TypeStyle.label)
                    .foregroundStyle(palette.seal)
                    .frame(minWidth: 44, minHeight: 36)
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.vertical, 8)
                .background(palette.seal.opacity(0.12))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsTabBar {
                tabBar
            }
        }
        .onAppear {
            if isUsingInMemoryFallback {
                showFallbackBanner = true
            }
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "xiaoshiji" else { return }
        shelfPath = NavigationPath()
        if reduceMotion {
            tab = .today
        } else {
            withAnimation(.easeInOut(duration: 0.16)) { tab = .today }
        }
        NotificationCenter.default.post(name: .jumpToToday, object: nil)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(RootTab.allCases) { item in
                let isSelected = tab == item
                Button {
                    if reduceMotion {
                        tab = item
                    } else {
                        withAnimation(.easeInOut(duration: 0.16)) { tab = item }
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: isSelected ? item.selectedIcon : item.icon)
                            .font(.callout.weight(.medium))
                            .rotationEffect(.degrees(isSelected ? -4 : 0))
                        Text(item.title)
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(isSelected ? palette.seal : palette.soft)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.top, 6)
                    .padding(.bottom, 4)
                    .contentShape(Rectangle())
                    .background(
                        SketchCardBackground(
                            fill: isSelected ? palette.seal.opacity(0.10) : .clear,
                            border: isSelected ? palette.seal.opacity(0.55) : .clear,
                            lineWidth: 1.6,
                            seed: 2.4
                        )
                        .padding(.horizontal, 10)
                        .padding(.top, 2)
                        .opacity(isSelected ? 1 : 0)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .background(
            ZStack(alignment: .top) {
                palette.background
                    .opacity(0.97)
                    .ignoresSafeArea(edges: .bottom)
                // 底栏上沿不是尺子画的直线，而是一道手描的横线
                SketchUnderline(seed: 1.2)
                    .stroke(palette.ink.opacity(0.30), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    .frame(height: 4)
                    .padding(.horizontal, 18)
            }
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("底部导航")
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
