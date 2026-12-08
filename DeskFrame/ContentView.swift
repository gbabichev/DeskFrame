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

    /// Home is shown on request, or whenever there is nothing to play.
    private var showingHome: Bool {
        model.showHome || (!model.isScanning && model.imageCount == 0)
    }

    var body: some View {
        ZStack {
            if showingHome {
                HomeView(model: model)
                    .transition(.opacity)
            } else {
                slideshow
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: showingHome)
        .background(Color.black.ignoresSafeArea())
        .frame(minWidth: 520, minHeight: 360)
        .onContinuousHover { phase in
            if case .active = phase { revealControls() }
        }
        .onChange(of: model.settings) { old, _ in model.settingsChanged(from: old) }
        .onChange(of: showingHome) { _, home in if !home { revealControls() } }
        .onAppear { revealControls() }
    }

    private var slideshow: some View {
        ZStack {
            if let image = model.currentImage {
                // Size the image to the window explicitly: in fill mode it is larger than the
                // window, and must not be allowed to grow the layout the controls sit in.
                GeometryReader { geo in
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: model.settings.fillScreen ? .fill : .fit)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                .id(model.slideID)
                .transition(.opacity)

                VStack {
                    InfoPill(model: model).padding(.top, 44)
                    Spacer()
                    ControlBar(model: model)
                        .onHover { overControls = $0 }
                        .padding(.bottom, 24)
                }
                .opacity(controlsVisible ? 1 : 0)
                .allowsHitTesting(controlsVisible)
            } else {
                LoadingView(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Shows the control bar and cursor, then hides both after a few idle seconds.
    private func revealControls() {
        controlsVisible = true
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, !overControls, !showingHome else { return }
            withAnimation(.easeOut(duration: 0.4)) { controlsVisible = false }
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }
}

// MARK: - Control bar

private struct ControlBar: View {
    @Bindable var model: SlideshowModel

    private static let intervals: [(String, Double)] = [
        ("3 seconds", 3), ("5 seconds", 5), ("10 seconds", 10), ("30 seconds", 30),
        ("1 minute", 60), ("5 minutes", 300), ("15 minutes", 900), ("1 hour", 3600),
    ]

    var body: some View {
        HStack(spacing: 14) {
            Button { model.goHome() } label: { Image(systemName: "house.fill") }
                .help("Home — manage folders (⇧⌘H)")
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

// MARK: - Home

private struct HomeView: View {
    var model: SlideshowModel

    var body: some View {
        ZStack {
            AmbientBackground()
            ViewThatFits(in: .vertical) {
                content(compact: false)
                content(compact: true)
            }
            .frame(maxWidth: 460)
            .padding(32)
        }
        .preferredColorScheme(.dark)
    }

    private func content(compact: Bool) -> some View {
        VStack(spacing: compact ? 16 : 24) {
            if !compact { icon }
            VStack(spacing: 6) {
                Text("DeskFrame").font(.system(size: compact ? 26 : 34, weight: .bold, design: .rounded))
                Text(subtitle).font(.title3).foregroundStyle(.secondary)
            }

            if model.isScanning {
                ProgressView().controlSize(.large)
            } else {
                card
                actions
            }
        }
    }

    @ViewBuilder private var card: some View {
        Group {
            if model.sources.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    feature("folder.fill", .blue, "Pick any folders", "Subfolders are included automatically.")
                    feature("shuffle", .purple, "Shuffle or play in order", "Crossfades between images.")
                    feature("display", .green, "Built for a single screen", "Go full screen and keep the display awake.")
                }
                .padding(20)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.sources) { source in
                            sourceRow(source)
                            if source.id != model.sources.last?.id { Divider().opacity(0.4) }
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.1)))
    }

    private func sourceRow(_ source: Source) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.blue)
                .frame(width: 34, height: 34)
                .background(Color.blue.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(source.url.lastPathComponent).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(source.url.deletingLastPathComponent().path(percentEncoded: false)
                        .replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer(minLength: 8)
            Text("\(model.counts[source.id] ?? 0)")
                .font(.caption.monospacedDigit().weight(.medium))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(.white.opacity(0.1), in: Capsule())
                .help("Images in this folder")
            Button { model.remove(source) } label: {
                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Remove folder")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button { model.addFolders() } label: {
                    Label("Add Folder…", systemImage: "folder.badge.plus")
                        .padding(.horizontal, 6).padding(.vertical, 3)
                }
                .controlSize(.large)
                .keyboardShortcut(model.imageCount == 0 ? .defaultAction : nil)

                if model.imageCount > 0 {
                    Button { model.startSlideshow() } label: {
                        Label(model.currentImage == nil ? "Start Slideshow" : "Resume Slideshow",
                              systemImage: "play.fill")
                            .font(.headline)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                }
            }
            Text(footnote).font(.caption).foregroundStyle(.tertiary)
        }
    }

    private var footnote: String {
        guard model.imageCount > 0 else { return "or press ⌘O" }
        let folders = model.sources.count == 1 ? "1 folder" : "\(model.sources.count) folders"
        return "\(model.imageCount) images from \(folders)"
    }

    private var subtitle: String {
        if model.isScanning { return "Scanning folders…" }
        if !model.sources.isEmpty && model.imageCount == 0 { return "No images found in your folders" }
        return "A quiet slideshow for your desk."
    }

    private var icon: some View {
        let empty = !model.sources.isEmpty && !model.isScanning && model.imageCount == 0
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
}

// MARK: - Shared background & loading

private struct AmbientBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.14), Color(red: 0.10, green: 0.05, blue: 0.18)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.blue.opacity(0.28)).frame(width: 420).blur(radius: 110).offset(x: -220, y: -180)
            Circle().fill(.purple.opacity(0.28)).frame(width: 460).blur(radius: 120).offset(x: 240, y: 200)
        }
        .ignoresSafeArea()
    }
}

private struct LoadingView: View {
    var model: SlideshowModel

    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(spacing: 16) {
                ProgressView().controlSize(.large)
                Text(model.isScanning ? "Scanning folders…" : "Loading…")
                    .font(.title3).foregroundStyle(.secondary)
                if model.isScanning, model.imageCount > 0 {
                    Text("\(model.imageCount) images found").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Top info pill

private struct InfoPill: View {
    var model: SlideshowModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: model.isPaused ? "pause.circle.fill" : "play.circle.fill")
                .foregroundStyle(model.isPaused ? .orange : .green)
            Text(model.folderSummary).fontWeight(.semibold)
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
