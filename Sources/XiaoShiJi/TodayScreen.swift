//
//  TodayScreen.swift
//
//  「今日」——一屏只有今天这一句。
//  这一节点把骨架立起来：日期、阿砾、句子、收藏按钮（真的会写进数据库）。
//  涂鸦画布（PencilKit）、个人笔记、石匣列表留给下一节点，文件底部有 TODO 说明接口怎么接。
//

import SwiftUI
import SwiftData

struct TodayScreen: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var daily = DailyWisdom()
    @State private var todayRecord: WisdomRecord?
    @State private var isThinking = false

    private var palette: SurfacePalette { .init(colorScheme: colorScheme) }

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: Metrics.sectionGap) {
                    header
                    statementCard
                    footerHint
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 32)
                .padding(.bottom, 48)
            }
        }
        .task(priority: .userInitiated) { openToday() }
    }

    // MARK: - 头部：日期 + 阿砾

    private var header: some View {
        VStack(spacing: Metrics.itemGap) {
            Aliyi(
                size: 84,
                lineColor: palette.ink,
                bodyColor: Palette.stone.opacity(colorScheme == .dark ? 0.30 : 0.22),
                isThinking: isThinking
            )
            .onTapGesture {
                // 点一下阿砾：让它「想想事」。给一点小反应，不做花哨动画。
                withAnimation(.easeInOut(duration: 0.18)) { isThinking.toggle() }
            }
            .accessibilityHint("轻点阿砾，看他想想事")

            Text(dateLabel)
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
                .monospacedDigit()
        }
    }

    private var dateLabel: String {
        Self.dayFormatter.string(from: todayRecord?.day ?? Date())
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日 · EEEE"
        return formatter
    }()

    // MARK: - 今日这句

    private var statementCard: some View {
        VStack(alignment: .leading, spacing: Metrics.sectionGap) {
            Text(currentText)
                .font(statementFont)
                .foregroundStyle(palette.ink)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: Metrics.itemGap) {
                Text(todayRecord?.wisdom?.theme.title ?? "")
                    .font(TypeStyle.label)
                    .foregroundStyle(palette.soft)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.soft.opacity(0.14)))

                Spacer()

                favoriteButton
            }
        }
        .padding(Metrics.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .fill(palette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .strokeBorder(palette.ink.opacity(0.10), lineWidth: 1)
        )
    }

    private var currentText: String {
        todayRecord?.displayText ?? daily.today().text
    }

    /// 句子长短决定字号：短句大字，长句收一档，保证一屏能看完。
    private var statementFont: Font {
        currentText.count <= 22 ? TypeStyle.statement : TypeStyle.statementCompact
    }

    private var isFavorite: Bool { todayRecord?.isFavorite ?? false }

    private var favoriteButton: some View {
        Button {
            guard let todayRecord else { return }
            withAnimation(.snappy(duration: 0.2)) {
                WisdomRepository(context: modelContext, daily: daily)
                    .toggleFavorite(record: todayRecord)
            }
            if preferences.hapticsEnabled {
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                #endif
            }
        } label: {
            Label(isFavorite ? "已收进石匣" : "收进石匣",
                  systemImage: isFavorite ? "seal.fill" : "seal")
                .font(TypeStyle.label)
                .foregroundStyle(isFavorite ? Palette.seal : palette.soft)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isFavorite ? "已收进石匣，轻点取消" : "收进石匣")
    }

    // MARK: - 底部提示

    private var footerHint: some View {
        VStack(spacing: Metrics.itemGap) {
            Text("读完就走，不必停留")
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
        }
    }

    // MARK: - 数据

    private func openToday() {
        guard todayRecord == nil else { return }
        let repository = WisdomRepository(context: modelContext, daily: daily)
        let record = repository.openToday()
        todayRecord = record
        repository.logReading(record: record)
    }
}

// MARK: - 配色方案

/// 浅色/深色两套 token 的组合。颜色本身都来自 Palette，这里只是按外观挑。
struct SurfacePalette {
    let background: Color
    let card: Color
    let ink: Color
    let soft: Color

    init(colorScheme: ColorScheme) {
        switch colorScheme {
        case .dark:
            background = Palette.cave
            card = Palette.cardCave
            ink = Palette.chalk
            soft = Palette.chalkSoft
        default:
            background = Palette.paper
            card = Palette.cardPaper
            ink = Palette.ink
            soft = Palette.inkSoft
        }
    }
}

// MARK: - 下一节点的接入点（本节点刻意留空，不放假控件）
//
//  1) 涂鸦：把 `Canvas { }` 换成 `PKDrawingCanvas`（包装 UIViewRepresentable 包 PKCanvasView），
//     离开/定时调用 `WisdomRepository.setDoodle(_:on:)`；读回用 `record.drawing`。
//  2) 个人笔记：`TextField` 绑定到 `record.noteText`，失焦时 `repository.setNote(_:on:)`。
//  3) 石匣列表：`@Query(sort: \StoneShelfItem.savedAt, order: .reverse)`，
//     点进去复用今日页的卡片样式。
//  4) 提醒：设置里改时间后调用
//     `DailyWisdomScheduler().reschedule(enabled:hour:minute:body:)`，
//     body 用**当天**的句子（不是今天的）。

#Preview {
    TodayScreen()
        .environment(PreferencesStore(defaults: UserDefaults(suiteName: "preview") ?? .standard))
        .modelContainer(XiaoShiJiModelContainer.preview)
}
