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
        .defaultSize(width: 900, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Folder…") { model.chooseFolder() }
                    .keyboardShortcut("o")
            }
            CommandMenu("Playback") {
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
