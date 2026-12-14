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
            HStack(spacing: 4) {
                BarToggle(symbol: "shuffle", isOn: $model.settings.shuffle,
                          help: "Shuffle")
                BarToggle(symbol: "camera.viewfinder", isOn: $model.settings.panEffect,
                          help: "Slow pan")
                BarToggle(symbol: "display", isOn: $model.settings.keepAwake,
                          help: "Keep display awake")
                if !model.settings.panEffect {   // slow pan always fills, so fit/fill doesn't apply
                    BarToggle(symbol: "arrow.up.left.and.arrow.down.right", isOn: $model.settings.fillScreen,
                              help: "Fill screen (crop) instead of fit")
                }
            }
            Text("\(model.imageCount) images")
                .font(.caption).foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .fixedSize()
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

/// An icon toggle with an obvious on state: filled with the accent color when on, dimmed when off.
private struct BarToggle: View {
    let symbol: String
    @Binding var isOn: Bool
    let help: String

    var body: some View {
        Button { isOn.toggle() } label: {
            Image(systemName: symbol)
                .frame(width: 30, height: 26)
                .foregroundStyle(isOn ? Color.white : Color.white.opacity(0.55))
                .background(isOn ? Color.accentColor : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}
