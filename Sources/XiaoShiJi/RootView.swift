//
//  RootView.swift
//
//  App 的根：两个页签（今日 / 石匣），一条很轻的底部导航。
//  不用系统 TabView 的默认样式，是因为要跟米纸/炭灰的纸面融在一起；
//  自己画一个「字 + 细线」的底栏，视觉上更像一张纸上的两个小抽屉。
//

import SwiftUI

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
}

struct RootView: View {

    @Environment(\.colorScheme) private var colorScheme
    @State private var tab: RootTab = .today

    private var palette: SurfacePalette { SurfacePalette(colorScheme: colorScheme) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .today:
                    TodayScreen()
                case .shelf:
            NavigationStack {
                ShelfScreen()
            }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            tabBar
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(RootTab.allCases) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { tab = item }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.icon)
                            .font(.system(size: 17, weight: .medium))
                        Text(item.title)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(tab == item ? Palette.seal : palette.soft)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .background(
            palette.background
                .opacity(0.94)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 1)
                }
        )
    }
}

#Preview {
    RootView()
        .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
        .modelContainer(XiaoShiJiModelContainer.preview)
}
