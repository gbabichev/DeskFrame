//
//  ControlBar.swift
//  DeskFrame
//

import SwiftUI

struct ControlBar: View {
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
            .disabled(model.settings.panEffect)   // slow pan always fills the screen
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
