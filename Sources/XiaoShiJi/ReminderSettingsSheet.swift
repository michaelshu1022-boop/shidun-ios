//
//  ReminderSettingsSheet.swift
//
//  「每日提醒」设置：开不开、几点提醒，都在这一页。
//  纯本地：通知由系统排，不联网。文案都用大白话。
//

import SwiftUI
import UIKit

@MainActor
struct ReminderSettingsSheet: View {

    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @Environment(PreferencesStore.self) private var preferences

    @State private var scheduler = ReminderScheduler()
    @State private var enabled = false
    @State private var time = Date()
    @State private var didSyncInitial = false
    @State private var isWorking = false
    @State private var hint: String?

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
        .task {
            syncFromPreferences()
            didSyncInitial = true
            await scheduler.refreshPermission()
        }
        .onDisappear { commit() }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text("每日提醒")
                    .font(TypeStyle.title)
                    .foregroundStyle(palette.ink)
                Text("到点提醒你来看今天这一句。不联网，都在手机里。")
                    .font(TypeStyle.footnote)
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
            .buttonStyle(.plain)
            .accessibilityLabel("收起每日提醒设置")
        }
    }

    // MARK: - 开关

    private var switchCard: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    GrugIcon(enabled ? .bellFilled : .bell, size: 16)
                    Text("每天提醒我一次")
                        .font(TypeStyle.body.weight(.medium))
                }
                .foregroundStyle(palette.ink)
                Text(enabled ? "每天到点响一声，点开就看到今天那一句。" : "现在是不提醒的。")
                    .font(TypeStyle.footnote)
                    .foregroundStyle(palette.soft)
            }
            Spacer()
            Toggle("", isOn: $enabled)
                .labelsHidden()
                .tint(palette.seal)
                .accessibilityLabel("每日提醒")
                .onChange(of: enabled) { _, newValue in
                    guard didSyncInitial else { return }
                    preferences.reminderEnabled = newValue
                    refreshSchedule()
                }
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

    // MARK: - 时间

    private var timeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                GrugIcon(.history, size: 16)
                Text("提醒时间")
                    .font(TypeStyle.sectionTitle)
            }
            .foregroundStyle(palette.ink)

            DatePicker(
                "每天几点提醒",
                selection: $time,
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
            .datePickerStyle(.compact)
            .tint(palette.seal)
            .onChange(of: time) { _, newValue in
                guard didSyncInitial else { return }
                preferences.reminderMinutes = minutes(from: newValue)
                refreshSchedule()
            }
            Text("现在设的是 \(clockText)。")
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
                .monospacedDigit()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            SketchCardBackground(
                fill: palette.card.opacity(0.78),
                border: palette.ink.opacity(0.24),
                lineWidth: 1.5,
                seed: 3.7
            )
            .padding(4)
        )
    }

    // MARK: - 权限被拒

    private var deniedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                GrugIcon(.bell, size: 16)
                Text("系统暂时没让「小石记」发提醒")
                    .font(TypeStyle.body.weight(.medium))
            }
            .foregroundStyle(palette.seal)

            Text("提醒要靠系统的通知权限。去「设置」里把「通知」打开，回来这里就会自动排好。")
                .font(TypeStyle.footnote)
                .foregroundStyle(palette.soft)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                Text("去系统设置打开")
                    .font(TypeStyle.label.weight(.semibold))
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
            }
            .buttonStyle(.plain)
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

    // MARK: - 状态

    @ViewBuilder
    private var statusLine: some View {
        if isWorking {
            HStack(spacing: 8) {
                ProgressView().tint(palette.seal)
                Text("正在排提醒…")
                    .font(TypeStyle.footnote)
                    .foregroundStyle(palette.soft)
            }
        } else if let hint {
            HStack(spacing: 8) {
                GrugIcon(.check, size: 14)
                    .foregroundStyle(palette.ink.opacity(0.75))
                Text(hint)
                    .font(TypeStyle.footnote)
                    .foregroundStyle(palette.ink)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                SketchCardBackground(
                    fill: palette.card.opacity(0.75),
                    border: palette.ink.opacity(0.18),
                    lineWidth: 1.4,
                    seed: 9.1
                )
                .padding(3)
            )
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
        let parts = preferences.reminderTime
        return String(format: "%02d:%02d", parts.hour, parts.minute)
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
                hint = "排好了，接下来 \(days) 天都会准时提醒。"
            case .denied:
                hint = nil
            case .failed:
                hint = "这次没排上，稍后再试一次。"
            case .idle:
                hint = isOn ? nil : "提醒已经关掉了。"
            }
        }
    }
}
