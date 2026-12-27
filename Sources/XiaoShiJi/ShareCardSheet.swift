//
//  ShareCardSheet.swift
//
//  「分享卡片」弹窗——把当前的语录、手帐照片、手绘涂鸦与随感印成一张竖版小卡片，
//  选一套纸（全部 11 套 ShareCardTheme 含薰衣草紫 / 晨黄 / 暖陶）、决定要不要带上照片、涂鸦和随感，
//  用全手绘 GrugToggle、GrugLottieView(.loading)、GrugToastBanner 与 GrugFont 分享或存进相册。
//

import SwiftUI
import UIKit
import Photos
import PencilKit

// MARK: - 相册保存（nonisolated，避免 PHPhotoLibrary 后台队列与 @MainActor 冲突）

enum ShareCardSaver {

    enum Outcome: Equatable, Sendable {
        case saved
        case noPermission
        case failed
    }

    static func save(_ image: UIImage) async -> Outcome {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        let granted: PHAuthorizationStatus
        if status == .notDetermined {
            granted = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        } else {
            granted = status
        }
        guard granted == .authorized || granted == .limited else {
            return .noPermission
        }
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }, completionHandler: { success, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if success {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: NSError(domain: "ShareCardSaver", code: -1))
                    }
                })
            }
            return .saved
        } catch {
            return .failed
        }
    }
}

// MARK: - 弹窗

@MainActor
struct ShareCardSheet: View {

    let content: ShareCardContent
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(PreferencesStore.self) private var preferences

    @State private var theme: ShareCardTheme = .cream
    @State private var didInitTheme = false
    @State private var showsPhoto: Bool
    @State private var showsDoodle: Bool
    @State private var showsNote: Bool
    @State private var rendered: UIImage?
    @State private var isSaving = false
    @State private var hint: String?
    @State private var hintIsError = false
    @State private var hintTask: Task<Void, Never>?
    @State private var renderTask: Task<Void, Never>?

    init(content: ShareCardContent, onClose: @escaping () -> Void) {
        self.content = content
        self.onClose = onClose
        self._showsPhoto = State(initialValue: !content.photoImages.isEmpty || content.photoImage != nil)
        self._showsDoodle = State(initialValue: !content.drawing.strokes.isEmpty)
        self._showsNote = State(initialValue: !content.noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var palette: SurfacePalette {
        SurfacePalette(surface: preferences.surface, colorScheme: colorScheme)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            PaperBackground(colorScheme: colorScheme, surface: preferences.surface)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    preview
                    themeRow
                    toggles
                    actionRow
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 18)
                .padding(.bottom, 56)
            }
            .scrollDismissesKeyboard(.interactively)

            if let hint {
                GrugToastBanner(
                    message: hint,
                    icon: hintIsError ? .close : .check,
                    palette: palette,
                    isError: hintIsError
                )
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.bottom, 22)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .onAppear {
            if !didInitTheme {
                didInitTheme = true
                theme = ShareCardTheme.from(surface: preferences.surface, colorScheme: colorScheme)
            }
            scheduleRender(immediate: true)
        }
        .onChange(of: theme) { _, _ in scheduleRender(immediate: false) }
        .onChange(of: showsPhoto) { _, _ in scheduleRender(immediate: false) }
        .onChange(of: showsDoodle) { _, _ in scheduleRender(immediate: false) }
        .onChange(of: showsNote) { _, _ in scheduleRender(immediate: false) }
        .onDisappear {
            hintTask?.cancel()
            hintTask = nil
            renderTask?.cancel()
            renderTask = nil
        }
    }

    // MARK: 小标题

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text("把这句带走")
                    .grugText(.title)
                    .foregroundStyle(palette.ink)
                Text("印成一张小卡片，发给朋友或存进相册。")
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
            .accessibilityLabel("收起分享卡片")
        }
    }

    // MARK: 等比预览（彻底修复裁切，按 300/360 等比缩放展示完整 4:5 卡片）

    private var preview: some View {
        let previewWidth: CGFloat = 300
        let scale = previewWidth / ShareCardView.baseWidth
        let previewHeight = ShareCardView.baseHeight * scale

        return ZStack {
            SketchFrame(wobble: 2.6, seed: 0.5)
                .fill(palette.card.opacity(0.45))

            ShareCardView(
                content: content,
                theme: theme,
                showsDoodle: showsDoodle,
                showsNote: showsNote,
                showsPhoto: showsPhoto
            )
            .scaleEffect(scale)
            .frame(width: previewWidth, height: previewHeight)
            .clipShape(SketchFrame(wobble: 2.0, seed: 0.5))
            .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .overlay(
            SketchFrame(wobble: 2.6, seed: 0.5)
                .stroke(palette.ink.opacity(0.20), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        )
    }

    // MARK: 纸张主题（全部 11 套，含薰衣草紫 / 晨黄 / 暖陶）

    private var themeRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("选一套纸")
                    .grugText(.sectionTitle)
                    .foregroundStyle(palette.ink)
                Spacer()
                Text("\(ShareCardTheme.allCases.count) 套 · \(theme.title)")
                    .grugText(.micro)
                    .foregroundStyle(palette.soft)
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(ShareCardTheme.allCases) { item in
                            themeChip(item)
                                .id(item.id)
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 4)
                }
                .onAppear {
                    proxy.scrollTo(theme.id, anchor: .center)
                }
                .onChange(of: theme) { _, newTheme in
                    if reduceMotion {
                        proxy.scrollTo(newTheme.id, anchor: .center)
                    } else {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            proxy.scrollTo(newTheme.id, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private func themeChip(_ item: ShareCardTheme) -> some View {
        let selected = theme == item
        return Button {
            theme = item
            if preferences.hapticsEnabled {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    SketchFrame(wobble: 1.8, seed: 3.1)
                        .fill(item.paper)
                    SketchUnderline(seed: 2.0)
                        .stroke(item.ink.opacity(0.85), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .frame(width: 24, height: 6)
                }
                .frame(width: 54, height: 40)
                .overlay(
                    SketchFrame(wobble: 1.8, seed: 3.1)
                        .stroke(item.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                )
                Text(item.title)
                    .grugText(.label)
                    .foregroundStyle(selected ? palette.ink : palette.soft)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 9)
            .background(
                SketchCardBackground(
                    fill: selected ? palette.seal.opacity(0.12) : palette.card,
                    border: selected ? palette.seal.opacity(0.65) : palette.ink.opacity(0.20),
                    lineWidth: selected ? 1.8 : 1.3,
                    seed: 4.7
                )
                .padding(3)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.grugPress)
        .accessibilityLabel("\(item.title)，\(item.moodLine)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: 是否附带照片 / 涂鸦 / 随感（全手绘 GrugToggle）

    private var toggles: some View {
        VStack(spacing: 10) {
            if content.photoImage != nil {
                toggleRow(
                    title: "显示照片",
                    detail: content.photoCount > 1
                        ? "把今天贴的 \(content.photoCount) 张照片（主图拍立得）印上去。"
                        : "把今天贴的照片用拍立得和胶带印上去。",
                    enabled: true,
                    isOn: $showsPhoto,
                    icon: .photo
                )
            }
            toggleRow(
                title: "带上涂鸦",
                detail: content.drawing.strokes.isEmpty ? "这一页还没涂过，画了才有。" : "把随手画的笔迹印上去。",
                enabled: !content.drawing.strokes.isEmpty,
                isOn: $showsDoodle,
                icon: .pen
            )
            toggleRow(
                title: "带上随感",
                detail: content.noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "还没写随感，写了才有。"
                    : "把写下的那几句话印上去。",
                enabled: !content.noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                isOn: $showsNote,
                icon: .pencil
            )
        }
    }

    private func toggleRow(
        title: String,
        detail: String,
        enabled: Bool,
        isOn: Binding<Bool>,
        icon: GrugIconKind
    ) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    GrugIcon(icon, size: 15)
                    Text(title)
                        .grugText(.body)
                }
                .foregroundStyle(enabled ? palette.ink : palette.soft.opacity(0.7))
                Text(detail)
                    .grugText(.caption)
                    .foregroundStyle(palette.soft)
            }
            Spacer()
            GrugToggle(
                isOn: isOn,
                palette: palette,
                hapticsEnabled: preferences.hapticsEnabled,
                accessibilityLabel: title
            )
            .disabled(!enabled)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            SketchCardBackground(
                fill: palette.card,
                border: palette.ink.opacity(enabled ? 0.22 : 0.12),
                lineWidth: 1.5,
                seed: 6.8
            )
            .padding(3)
        )
    }

    // MARK: 分享 / 保存

    private var actionRow: some View {
        VStack(spacing: 12) {
            if let rendered {
                ShareLink(
                    item: Image(uiImage: rendered),
                    preview: SharePreview("小石记 · 今日一句", image: Image(uiImage: rendered))
                ) {
                    HStack(spacing: 8) {
                        GrugIcon(.share, size: 16)
                        Text("分享出去")
                            .grugText(.body)
                    }
                    .foregroundStyle(palette.background)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(
                        SketchCardBackground(
                            fill: palette.ink,
                            border: palette.ink,
                            lineWidth: 1.6,
                            seed: 7.9
                        )
                        .padding(4)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.grugPress)
                .accessibilityLabel("分享这张卡片")
            }

            Button {
                saveToPhotos()
            } label: {
                HStack(spacing: 8) {
                    if isSaving {
                        GrugLottieView(
                            .loading,
                            loopMode: .loop,
                            tintColor: palette.ink
                        )
                        .frame(width: 22, height: 22)
                    } else {
                        GrugIcon(.check, size: 15)
                    }
                    Text(isSaving ? "正在存…" : "存到相册")
                        .grugText(.body)
                }
                .foregroundStyle(palette.seal)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(
                    SketchCardBackground(
                        fill: palette.card,
                        border: palette.seal.opacity(0.55),
                        lineWidth: 1.7,
                        seed: 8.4
                    )
                    .padding(4)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.grugPress)
            .disabled(isSaving || rendered == nil)
            .accessibilityLabel("把卡片存进相册")
        }
    }

    // MARK: 动作

    private func scheduleRender(immediate: Bool) {
        renderTask?.cancel()
        renderTask = nil
        if immediate {
            rendered = renderNow()
            return
        }
        renderTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            renderTask = nil
            rendered = renderNow()
        }
    }

    private func renderNow() -> UIImage? {
        ShareCardRenderer.render(
            content: content,
            theme: theme,
            showsDoodle: showsDoodle,
            showsNote: showsNote,
            showsPhoto: showsPhoto
        )
    }

    private func saveToPhotos() {
        let targetImage: UIImage?
        if renderTask != nil || rendered == nil {
            renderTask?.cancel()
            renderTask = nil
            let fresh = renderNow()
            rendered = fresh
            targetImage = fresh
        } else {
            targetImage = rendered
        }
        guard let image = targetImage else { return }
        isSaving = true
        Task { @MainActor in
            let outcome = await ShareCardSaver.save(image)
            isSaving = false
            switch outcome {
            case .saved:
                showHint("已经存进相册了。", isError: false)
            case .noPermission:
                showHint("没拿到相册权限。到「设置 → 小石记 → 照片」里打开「添加照片」再试。", isError: true)
            case .failed:
                showHint("这次没存上，再点一次试试。", isError: true)
            }
        }
    }

    private func showHint(_ text: String, isError: Bool) {
        hintTask?.cancel()
        hintIsError = isError
        if reduceMotion {
            hint = text
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { hint = text }
        }
        hintTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if reduceMotion {
                if hint == text { hint = nil }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    if hint == text { hint = nil }
                }
            }
        }
    }
}
