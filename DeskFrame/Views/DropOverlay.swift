//
//  DropOverlay.swift
//  DeskFrame
//

import SwiftUI

/// Shown over the window while folders are dragged onto it.
struct DropOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            VStack(spacing: 12) {
                Image(systemName: "square.and.arrow.down.on.square.fill")
                    .font(.system(size: 44))
                    .symbolRenderingMode(.hierarchical)
                Text("Drop folders to add them")
                    .font(.title2.weight(.semibold))
            }
            .foregroundStyle(.white)
            .padding(40)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [8, 6])))
        }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}
