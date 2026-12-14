//
//  SlideshowModel.swift
//  DeskFrame
//

import AppKit
import ImageIO
import IOKit.pwr_mgt
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// One window's slideshow: what it's showing, its own order, pause state and timer.
/// Folders and settings live in the shared `Library`.
@Observable
final class SlideshowModel {
    let library: Library
    var showHome: Bool
    var isPaused = false
    private(set) var currentImage: NSImage?
    private(set) var currentName = ""
    private(set) var currentFolder = ""   // folder holding the current image (may be a subfolder)
    private(set) var slideID = 0

    @ObservationIgnored private var playlist: [URL] = []    // library files, optionally shuffled
    @ObservationIgnored private var position = 0
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var sleepAssertion: IOPMAssertionID = 0

    /// Decode images no larger than this (long edge, in pixels) to keep memory sane.
    private nonisolated static let maxPixelSize = 5120

    init(library: Library) {
        self.library = library
        showHome = library.sources.isEmpty || !library.settings.autoStart
    }

    // MARK: Shared library, forwarded

    var settings: SlideshowSettings {
        get { library.settings }
        set { library.settings = newValue }
    }
    var sources: [Source] { library.sources }
    var counts: [UUID: Int] { library.counts }
    var imageCount: Int { library.imageCount }
    var isScanning: Bool { library.isScanning }
    var showsScanIndicator: Bool { library.showsScanIndicator }
    var filesVersion: Int { library.filesVersion }
    var activeSourceCount: Int { library.activeSourceCount }
    func setEnabled(_ source: Source, _ enabled: Bool) { library.setEnabled(source, enabled) }
    @discardableResult func add(_ urls: [URL]) -> Bool { library.add(urls) }
    func addFolders() { library.addFolders() }
    func remove(_ source: Source) { library.remove(source) }
    func rescan(_ source: Source) { library.rescan(source) }

    // MARK: Lifecycle

    /// Starts playing if the library has already been scanned (e.g. a window opened later).
    func start() {
        if !library.isScanning, library.imageCount > 0 { libraryChanged() }
    }

    /// Releases the timer and display-sleep hold when the window goes away.
    func stop() {
        timerTask?.cancel()
        loadTask?.cancel()
        setDisplaySleepPrevented(false)
    }

    /// The library's images changed: rebuild the playlist, keeping the current image if it's still there.
    func libraryChanged() {
        guard !library.files.isEmpty else {
            playlist = []
            position = 0
            loadTask?.cancel()
            currentImage = nil
            currentName = ""
            currentFolder = ""
            restartTimer()
            return
        }
        let current = playlist.indices.contains(position) ? playlist[position] : nil
        buildPlaylist(startingAt: current)
        if currentImage == nil || current == nil || !playlist.contains(current!) {
            position = 0
            showCurrent(step: 1)
        }
        restartTimer()
    }

    func goHome() {
        showHome = true
        restartTimer()
    }

    func startSlideshow() {
        guard library.imageCount > 0 else { return }
        showHome = false
        if currentImage == nil { showCurrent(step: 1) }
        restartTimer()
    }

    // MARK: Playlist

    private func buildPlaylist(startingAt current: URL?) {
        playlist = settings.shuffle ? library.files.shuffled() : library.files
        position = current.flatMap { playlist.firstIndex(of: $0) } ?? 0
    }

    // MARK: Navigation

    func next() { advance(by: 1) }
    func previous() { advance(by: -1) }

    private func advance(by step: Int) {
        guard !playlist.isEmpty else { return }
        position += step
        if position >= playlist.count {
            if settings.shuffle { buildPlaylist(startingAt: nil) }   // fresh shuffle each lap
            position = 0
        } else if position < 0 {
            position = playlist.count - 1
        }
        showCurrent(step: step)
        restartTimer()
    }

    private func showCurrent(step: Int, attempt: Int = 0) {
        loadTask?.cancel()
        guard !playlist.isEmpty else {
            currentImage = nil
            currentName = ""
            currentFolder = ""
            return
        }
        let url = playlist[position]
        loadTask = Task {
            let image = await Task.detached { Self.loadImage(url) }.value
            guard !Task.isCancelled else { return }
            if let image {
                withAnimation(.easeInOut(duration: 0.8)) {
                    currentImage = image
                    currentName = url.lastPathComponent
                    currentFolder = url.deletingLastPathComponent().lastPathComponent
                    slideID += 1
                }
            } else if attempt < 10 {
                // Unreadable file: skip over it.
                position = (position + step + playlist.count) % playlist.count
                showCurrent(step: step, attempt: attempt + 1)
            }
        }
    }

    private nonisolated static func loadImage(_ url: URL) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,   // respect EXIF orientation
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    // MARK: Timer & sleep prevention

    func togglePause() {
        isPaused.toggle()
        restartTimer()
    }

    func settingsChanged(from old: SlideshowSettings) {
        library.settingsChanged()
        if old.shuffle != settings.shuffle {
            buildPlaylist(startingAt: playlist.indices.contains(position) ? playlist[position] : nil)
        }
        restartTimer()
    }

    private func restartTimer() {
        timerTask?.cancel()
        timerTask = nil
        let active = !isPaused && !showHome
        let playing = active && playlist.count > 1
        setDisplaySleepPrevented(active && !playlist.isEmpty && settings.keepAwake)
        guard playing else { return }
        let delay = max(1, settings.interval)
        timerTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                advance(by: 1)   // restarts the timer, replacing this task
                return
            }
        }
    }

    private func setDisplaySleepPrevented(_ prevent: Bool) {
        if prevent, sleepAssertion == 0 {
            unsafe _ = IOPMAssertionCreateWithName(
                kIOPMAssertionTypeNoDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "DeskFrame slideshow is running" as CFString,
                &sleepAssertion)
        } else if !prevent, sleepAssertion != 0 {
            IOPMAssertionRelease(sleepAssertion)
            sleepAssertion = 0
        }
    }
}
