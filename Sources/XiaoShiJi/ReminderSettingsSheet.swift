//
//  ReminderSettingsSheet.swift
//
//  「每日提醒」设置：开不开、几点提醒，都在这一页。
//  纯本地：通知由系统排，不联网。全量接入 GrugToggle、GrugLottieView(.loading)、
//  GrugFont 与 GrugPressStyle，适配全 10 套纸色，保留 didSyncInitial 防重复排程门控与 import UIKit。
//

import SwiftUI
import UIKit

@MainActor
struct ReminderSettingsSheet: View {

    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(PreferencesStore.self) private var preferences

    @State private var scheduler = ReminderScheduler()
    @State private var enabled = false
    @State private var time = Date()
    @State private var didSyncInitial = false
    @State private var isWorking = false
    @State private var hint: String?
    @State private var hintIsError = false

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    var body: some View {
        ZStack {
            PaperBackground(colorScheme: colorScheme, surface: preferences.surface)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    switchCard
                    if enabled { timeCard }
                    if scheduler.permission == .denied && enabled { deniedCard }
                    statusLine
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 18)
                .padding(.bottom, 40)
            }
        }
        .animation(
            reduceMotion ? .none : .spring(response: 0.30, dampingFraction: 0.78),
            value: enabled
        )
        .task {
            syncFromPreferences()
            didSyncInitial = true
            await scheduler.refreshPermission()
        }
        .onChange(of: enabled) { _, newValue in
            guard didSyncInitial else { return }
            preferences.reminderEnabled = newValue
            refreshSchedule()
        }
        .onChange(of: time) { _, newValue in
            guard didSyncInitial else { return }
            preferences.reminderMinutes = minutes(from: newValue)
            refreshSchedule()
        }
        .onDisappear { commit() }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text("每日提醒")
                    .grugText(.title)
                    .foregroundStyle(palette.ink)
                Text("到点轻声叫你翻开今天的手帐。不联网，都在手机里。")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft)
            }
            Spacer()
            Button {
                onClose()
            } label: {
                GrugIcon(.close, size: 18)
                    .foregroundStyle(palette.soft)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel("收起每日提醒设置")
        }
    }

    // MARK: - 开关（纯手绘 GrugToggle）

    private var switchCard: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    GrugIcon(enabled ? .bellFilled : .bell, size: 16)
                    Text("每天提醒我一次")
                        .grugText(.body)
                }
                .foregroundStyle(palette.ink)
                Text(enabled ? "到点响一声，点开就能读一句、画两笔、贴张照片。" : "现在是不提醒的，想写的时候随时来。")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft)
            }
            Spacer()
            GrugToggle(
                isOn: $enabled,
                palette: palette,
                hapticsEnabled: preferences.hapticsEnabled,
                accessibilityLabel: "每日提醒"
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.78),
                border: palette.ink.opacity(0.24),
                lineWidth: 1.5,
                seed: 1.3
            )
            .padding(4)
        )
    }

    // MARK: - 时间选择区（手绘 SketchFrame 包裹 + 大字手写时间）

    private var timeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                GrugIcon(.history, size: 16)
                Text("提醒时间")
                    .grugText(.sectionTitle)
            }
            .foregroundStyle(palette.ink)

            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(clockText)
                        .font(GrugFont.fixed(size: 30).monospacedDigit())
                        .foregroundStyle(palette.ink)
                        .accessibilityHidden(true)
                    Text("每天这个点")
                        .grugText(.micro)
                        .foregroundStyle(palette.soft)
                }

                Spacer()

                DatePicker(
                    "每天几点提醒",
                    selection: $time,
                    displayedComponents: .hourAndMinute
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .tint(palette.seal)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    SketchFrame(wobble: 1.6, seed: 2.4)
                        .fill(palette.background.opacity(0.75))
                )
                .overlay(
                    SketchFrame(wobble: 1.6, seed: 2.4)
                        .stroke(
                            palette.ink.opacity(0.32),
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                        )
                )
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                SketchFrame(wobble: 1.9, seed: 6.1)
                    .fill(palette.background.opacity(0.45))
            )
            .overlay(
                SketchFrame(wobble: 1.9, seed: 6.1)
                    .stroke(
                        palette.ink.opacity(0.22),
                        style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                    )
            )

            SketchUnderline(seed: 4.1)
                .stroke(palette.ink.opacity(0.16), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                .frame(height: 4)
                .accessibilityHidden(true)

            Text("现在设的是 \(clockText)，轻声提醒不打扰。")
                .grugText(.caption)
                .foregroundStyle(palette.soft)
                .monospacedDigit()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            SketchFrame(wobble: 2.1, seed: 3.7)
                .fill(palette.card.opacity(0.78))
        )
        .overlay(
            SketchFrame(wobble: 2.1, seed: 3.7)
                .stroke(
                    palette.ink.opacity(0.26),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                )
        )
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    // MARK: - 权限被拒

    private var deniedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                GrugIcon(.bell, size: 16)
                Text("系统暂时没让「小石记」发提醒")
                    .grugText(.body)
            }
            .foregroundStyle(palette.seal)

            Text("提醒要靠系统的通知权限。去「设置」里把「通知」打开，回来这里就会自动排好。")
                .grugText(.caption)
                .foregroundStyle(palette.soft)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                Text("去系统设置打开")
                    .grugText(.label)
                    .foregroundStyle(palette.seal)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(
                        SketchCardBackground(
                            fill: palette.card.opacity(0.82),
                            border: palette.seal.opacity(0.55),
                            lineWidth: 1.6,
                            seed: 5.2
                        )
                        .padding(4)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .accessibilityLabel("去系统设置打开通知")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.78),
                border: palette.seal.opacity(0.35),
                lineWidth: 1.6,
                seed: 7.4
            )
            .padding(4)
        )
    }

    // MARK: - 状态（GrugLottieView 加载态 + 手绘提示条）

    @ViewBuilder
    private var statusLine: some View {
        if isWorking {
            HStack(spacing: 10) {
                GrugLottieView(
                    .loading,
                    loopMode: .loop,
                    tintColor: palette.ink
                )
                .frame(width: 24, height: 24)
                Text("正在排提醒…")
                    .grugText(.caption)
                    .foregroundStyle(palette.soft)
            }
            .padding(.horizontal, 4)
        } else if let hint {
            GrugToastBanner(
                message: hint,
                icon: hintIsError ? .close : .check,
                palette: palette,
                isError: hintIsError
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
        }
    }

    // MARK: - 读写

    private func syncFromPreferences() {
        enabled = preferences.reminderEnabled
        let parts = preferences.reminderTime
        var components = Calendar.autoupdatingCurrent.dateComponents([.year, .month, .day], from: Date())
        components.hour = parts.hour
        components.minute = parts.minute
        time = Calendar.autoupdatingCurrent.date(from: components) ?? Date()
    }

    private func minutes(from date: Date) -> Int {
        let parts = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 8) * 60 + (parts.minute ?? 30)
    }

    private var clockText: String {
        let mins = minutes(from: time)
        return String(format: "%02d:%02d", mins / 60, mins % 60)
    }

    private func commit() {
        preferences.reminderEnabled = enabled
        preferences.reminderMinutes = minutes(from: time)
    }

    private func refreshSchedule() {
        let mins = minutes(from: time)
        let isOn = enabled
        isWorking = true
        Task { @MainActor in
            let result = await scheduler.reschedule(enabled: isOn, minutes: mins)
            isWorking = false
            switch result {
            case .scheduled(let days):
                hintIsError = false
                hint = "排好了，接下来 \(days) 天都会准时叫你翻开新一页。"
            case .denied:
                hintIsError = false
                hint = nil
            case .failed:
                hintIsError = true
                hint = "这次没排上，稍后再试一次。"
            case .idle:
                hintIsError = false
                hint = isOn ? nil : "提醒已经关掉了。"
            }
        }
    }
}
