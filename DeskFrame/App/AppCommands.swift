//
//  AppCommands.swift
//  DeskFrame
//

import SwiftUI

/// File and Playback menus. Playback commands act on the focused window; folders and
/// settings are shared by every window.
struct AppCommands: Commands {
    @Bindable var library: Library
    @FocusedValue(\.slideshow) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Window") { openWindow(id: "main") }
                .keyboardShortcut("n")
            Button("Add Folder…") { library.addFolders() }
                .keyboardShortcut("o")
        }
        CommandMenu("Playback") {
            Button("Home") { model?.goHome() }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(model == nil)
            Divider()
            Button(model?.isPaused == true ? "Resume" : "Pause") { model?.togglePause() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(model == nil)
            Button("Next Image") { model?.next() }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(model == nil)
            Button("Previous Image") { model?.previous() }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(model == nil)
            Divider()
            Toggle("Shuffle", isOn: $library.settings.shuffle)
            Toggle("Fill Screen", isOn: $library.settings.fillScreen)
                .disabled(library.settings.panEffect)
            Toggle("Slow Pan", isOn: $library.settings.panEffect)
            Toggle("Include Subfolders", isOn: $library.settings.includeSubfolders)
        }
    }
}
