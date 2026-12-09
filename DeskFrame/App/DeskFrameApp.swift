//
//  DeskFrameApp.swift
//  DeskFrame
//

import SwiftUI

@main
struct DeskFrameApp: App {
    @State private var library = Library()

    var body: some Scene {
        WindowGroup("DeskFrame", id: "main") {
            WindowRoot(library: library)
        }
        .windowStyle(.hiddenTitleBar)            // no title bar: content runs edge to edge
        .windowBackgroundDragBehavior(.enabled)  // drag the window by its background
        .defaultSize(width: 900, height: 680)
        .commands {
            AboutCommands()
            AppCommands(library: library)
        }
    }
}
