//
//  InfoPill.swift
//  DeskFrame
//

import SwiftUI

struct InfoPill: View {
    var model: SlideshowModel

    var body: some View {
        HStack(spacing: 8) {
            if model.isPaused {
                Text("Paused")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(.orange.opacity(0.18), in: Capsule())
            }
            Text(model.currentFolder).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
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
