//
//  InfoPill.swift
//  DeskFrame
//

import SwiftUI

struct InfoPill: View {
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
