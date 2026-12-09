//
//  DeskFrameApp.swift
//  DeskFrame
//

import SwiftUI

@main
struct DeskFrameApp: App {
    @State private var model = SlideshowModel()

    var body: some Scene {
        Window("DeskFrame", id: "main") {
            ContentView(model: model)
        }
        .windowStyle(.hiddenTitleBar)            // no title bar: content runs edge to edge
        .windowBackgroundDragBehavior(.enabled)  // drag the window by its background
        .defaultSize(width: 900, height: 680)
        .commands {
            AboutCommands()
            CommandGroup(replacing: .newItem) {
                Button("Add Folder…") { model.addFolders() }
                    .keyboardShortcut("o")
            }
            CommandMenu("Playback") {
                Button("Home") { model.goHome() }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
                Divider()
                Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                    .keyboardShortcut(.space, modifiers: [])
                Button("Next Image") { model.next() }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Button("Previous Image") { model.previous() }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Divider()
                Toggle("Shuffle", isOn: $model.settings.shuffle)
                Toggle("Fill Screen", isOn: $model.settings.fillScreen)
                Toggle("Include Subfolders", isOn: $model.settings.includeSubfolders)
            }
        }
    }
}
