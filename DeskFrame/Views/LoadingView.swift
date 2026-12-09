//
//  LoadingView.swift
//  DeskFrame
//

import SwiftUI

struct LoadingView: View {
    var model: SlideshowModel

    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(spacing: 16) {
                ProgressView().controlSize(.large)
                Text(model.isScanning ? "Scanning folders…" : "Loading…")
                    .font(.title3).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(.dark)
    }
}
