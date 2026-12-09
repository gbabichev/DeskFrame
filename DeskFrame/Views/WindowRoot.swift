//
//  WindowRoot.swift
//  DeskFrame
//

import SwiftUI

/// One window: its own slideshow over the shared library.
struct WindowRoot: View {
    @State private var model: SlideshowModel

    init(library: Library) {
        _model = State(initialValue: SlideshowModel(library: library))
    }

    var body: some View {
        ContentView(model: model)
            .focusedSceneValue(\.slideshow, model)   // menu commands act on the focused window
            .task { model.start() }
            .onDisappear { model.stop() }
    }
}

private struct SlideshowKey: FocusedValueKey {
    typealias Value = SlideshowModel
}

extension FocusedValues {
    var slideshow: SlideshowModel? {
        get { self[SlideshowKey.self] }
        set { self[SlideshowKey.self] = newValue }
    }
}
