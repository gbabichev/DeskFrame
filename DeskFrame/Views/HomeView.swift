//
//  HomeView.swift
//  DeskFrame
//

import SwiftUI

struct HomeView: View {
    @Bindable var model: SlideshowModel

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

            if model.showsScanIndicator {
                ProgressView().controlSize(.large)
            } else {
                card
                optionsCard
                actions
            }
        }
    }

    @ViewBuilder private var card: some View {
        Group {
            if model.sources.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    feature("folder.fill", .blue, "Pick any folders", "Add as many as you like. Subfolders are included.")
                    feature("square.and.arrow.down.fill", .purple, "Drag & drop", "Drop folders anywhere in the window to add them.")
                    feature("macwindow.on.rectangle", .green, "One window per display", "Press ⌘N to open another window for a second monitor.")
                }
                .padding(20)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.sources) { source in
                            SourceRow(model: model, source: source)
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

    private var optionsCard: some View {
        VStack(spacing: 0) {
            toggleRow("shuffle", .purple, "Shuffle",
                      "Random order. Turn off to play in order by file name.",
                      isOn: $model.settings.shuffle)
            Divider().opacity(0.4)
            toggleRow("camera.viewfinder", .pink, "Slow pan",
                      "Gently zooms and drifts across each image. Fills the screen.",
                      isOn: $model.settings.panEffect)
            Divider().opacity(0.4)
            toggleRow("play.rectangle.fill", .orange, "Start automatically",
                      "Starts the slideshow when a window opens.",
                      isOn: $model.settings.autoStart)
            Divider().opacity(0.4)
            toggleRow("display", .green, "Keep display awake",
                      "Stops the screen sleeping while the slideshow plays.",
                      isOn: $model.settings.keepAwake)
        }
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.1)))
    }

    private func toggleRow(_ symbol: String, _ color: Color, _ title: LocalizedStringKey,
                           _ detail: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)   // wrap rather than truncate
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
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
        let folders = model.activeSourceCount == 1 ? "1 folder" : "\(model.activeSourceCount) folders"
        return "\(model.imageCount) images from \(folders)"
    }

    private var subtitle: String {
        if model.showsScanIndicator { return "Scanning folders…" }
        if !model.sources.isEmpty && model.activeSourceCount == 0 { return "All folders are turned off" }
        if !model.sources.isEmpty && !model.isScanning && model.imageCount == 0 { return "No images found in your folders" }
        return "A quiet slideshow for your desk."
    }

    private var icon: some View {
        AppIconView(size: 112)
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
                    .fixedSize(horizontal: false, vertical: true)   // wrap rather than truncate
            }
        }
    }
}

// MARK: - Source row

private struct SourceRow: View {
    var model: SlideshowModel
    let source: Source
    @State private var spin = 0

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: source.enabled ? "folder.fill" : "folder")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(source.enabled ? .blue : .secondary)
                    .frame(width: 34, height: 34)
                    .background((source.enabled ? Color.blue : Color.gray).opacity(0.18),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(source.url.lastPathComponent).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(source.url.deletingLastPathComponent().path(percentEncoded: false)
                            .replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                }
            }
            .opacity(source.enabled ? 1 : 0.45)
            Spacer(minLength: 8)
            if let count = model.counts[source.id] {
                Text("\(count)")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.white.opacity(0.1), in: Capsule())
                    .help("Images in this folder")
            }
            Button {
                spin += 1
                model.rescan(source)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .foregroundStyle(.secondary)
                    .symbolEffect(.rotate, value: spin)
            }
            .buttonStyle(.borderless)
            .help("Rescan this folder for new images")
            Toggle("Include \(source.url.lastPathComponent)",
                   isOn: Binding(get: { source.enabled }, set: { model.setEnabled(source, $0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .help(source.enabled ? "Turn off (keeps the folder in the list)" : "Turn on")
            Button { model.remove(source) } label: {
                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Remove folder")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }
}
