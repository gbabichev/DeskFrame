//
//  ContentView.swift
//  DeskFrame
//

import SwiftUI

struct ContentView: View {
    @Bindable var model: SlideshowModel
    @State private var controlsVisible = true
    @State private var overControls = false
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            if let image = model.currentImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: model.settings.fillScreen ? .fill : .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .id(model.slideID)
                    .transition(.opacity)
            } else if model.imageCount > 0 || (model.folderURL != nil && model.isScanning) {
                ProgressView().controlSize(.large).environment(\.colorScheme, .dark)   // loading, not "empty"
            } else {
                emptyState
            }

            if model.currentImage != nil {
                VStack {
                    InfoPill(model: model)
                        .padding(.top, 44)
                    Spacer()
                }
                .opacity(controlsVisible ? 1 : 0)
            }

            if model.currentImage != nil {
                VStack {
                    Spacer()
                    ControlBar(model: model)
                        .onHover { overControls = $0 }
                        .padding(.bottom, 24)
                }
                .opacity(controlsVisible ? 1 : 0)
                .allowsHitTesting(controlsVisible)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .frame(minWidth: 520, minHeight: 360)
        .onContinuousHover { phase in
            if case .active = phase { revealControls() }
        }
        .onChange(of: model.settings) { old, _ in model.settingsChanged(from: old) }
        .onAppear { revealControls() }
    }

    private var emptyState: some View {
        WelcomeView(model: model)
    }

    /// Shows the control bar and cursor, then hides both after a few idle seconds.
    private func revealControls() {
        controlsVisible = true
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, !overControls else { return }
            withAnimation(.easeOut(duration: 0.4)) { controlsVisible = false }
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }
}

private struct ControlBar: View {
    @Bindable var model: SlideshowModel

    private static let intervals: [(String, Double)] = [
        ("3 seconds", 3), ("5 seconds", 5), ("10 seconds", 10), ("30 seconds", 30),
        ("1 minute", 60), ("5 minutes", 300), ("15 minutes", 900), ("1 hour", 3600),
    ]

    var body: some View {
        HStack(spacing: 14) {
            Button { model.chooseFolder() } label: { Image(systemName: "folder") }
                .help("Choose folder")
            Divider().frame(height: 18)
            Button { model.previous() } label: { Image(systemName: "backward.fill") }
                .help("Previous (←)")
            Button { model.togglePause() } label: {
                Image(systemName: model.isPaused ? "play.fill" : "pause.fill").frame(width: 16)
            }
            .help(model.isPaused ? "Resume (Space)" : "Pause (Space)")
            Button { model.next() } label: { Image(systemName: "forward.fill") }
                .help("Next (→)")
            Divider().frame(height: 18)
            Picker("Interval", selection: $model.settings.interval) {
                ForEach(Self.intervals, id: \.1) { Text($0.0).tag($0.1) }
            }
            .labelsHidden()
            .frame(width: 110)
            .help("Time per image")
            Toggle(isOn: $model.settings.shuffle) { Image(systemName: "shuffle") }
                .toggleStyle(.button).help("Shuffle")
            Toggle(isOn: $model.settings.fillScreen) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .toggleStyle(.button).help("Fill screen (crop) instead of fit")
            Text("\(model.imageCount) images")
                .font(.caption).foregroundStyle(.white.opacity(0.6))
        }
        .buttonStyle(.borderless)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .tint(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.ultraThickMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
        .environment(\.colorScheme, .dark)   // after the background so the material is dark too
    }
}

// MARK: - Welcome / empty state

private struct WelcomeView: View {
    var model: SlideshowModel

    var body: some View {
        ZStack {
            background
            ViewThatFits(in: .vertical) {
                content(showFeatures: true)
                content(showFeatures: false)
            }
            .frame(maxWidth: 420)
            .padding(32)
        }
        .preferredColorScheme(.dark)
    }

    private func content(showFeatures: Bool) -> some View {
            VStack(spacing: showFeatures ? 26 : 18) {
                icon
                VStack(spacing: 6) {
                    Text("DeskFrame").font(.system(size: 34, weight: .bold, design: .rounded))
                    Text(subtitle).font(.title3).foregroundStyle(.secondary)
                }

                if model.isScanning {
                    ProgressView().controlSize(.large).padding(.top, 8)
                } else {
                    if showFeatures {
                    VStack(alignment: .leading, spacing: 14) {
                        feature("folder.fill", .blue, "Pick any folder", "Subfolders are included automatically.")
                        feature("shuffle", .purple, "Shuffle or play in order", "Crossfades between images.")
                        feature("display", .green, "Built for a single screen", "Go full screen and keep the display awake.")
                    }
                    .padding(20)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.1)))
                    }

                    VStack(spacing: 8) {
                        Button { model.chooseFolder() } label: {
                            Label(model.folderURL == nil ? "Choose Folder…" : "Choose Another Folder…",
                                  systemImage: "folder.badge.plus")
                                .font(.headline)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                        Text("or press ⌘O").font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
    }

    private var subtitle: String {
        if model.isScanning { return "Scanning “\(model.folderURL?.lastPathComponent ?? "")”…" }
        if let name = model.folderURL?.lastPathComponent { return "No images found in “\(name)”" }
        return "A quiet slideshow for your desk."
    }

    private var icon: some View {
        let empty = model.folderURL != nil && !model.isScanning
        return Image(systemName: empty ? "photo.badge.exclamationmark" : "photo.stack.fill")
            .font(.system(size: 44, weight: .medium))
            .foregroundStyle(.white)
            .symbolRenderingMode(.hierarchical)
            .frame(width: 96, height: 96)
            .background(
                LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .purple.opacity(0.5), radius: 24, y: 8)
    }

    private func feature(_ symbol: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.14), Color(red: 0.10, green: 0.05, blue: 0.18)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.blue.opacity(0.28)).frame(width: 420).blur(radius: 110).offset(x: -220, y: -180)
            Circle().fill(.purple.opacity(0.28)).frame(width: 460).blur(radius: 120).offset(x: 240, y: 200)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Top info pill

private struct InfoPill: View {
    var model: SlideshowModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: model.isPaused ? "pause.circle.fill" : "play.circle.fill")
                .foregroundStyle(model.isPaused ? .orange : .green)
            Text(model.folderURL?.lastPathComponent ?? "")
                .fontWeight(.semibold)
            Text("·").foregroundStyle(.secondary)
            Text(model.currentName).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
        .font(.callout)
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(.regularMaterial, in: Capsule())
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: 520)
    }
}
