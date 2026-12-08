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

struct SlideshowSettings: Codable, Equatable {
    var interval: Double = 10          // seconds per image
    var shuffle = true
    var fillScreen = false             // false = fit (letterbox), true = fill (crop)
    var includeSubfolders = true
}

@Observable
final class SlideshowModel {
    // MARK: Observable state
    private(set) var folderURL: URL?
    private(set) var currentImage: NSImage?
    private(set) var currentName = ""
    private(set) var slideID = 0
    private(set) var imageCount = 0
    private(set) var isScanning = false
    var isPaused = false
    var settings: SlideshowSettings

    // MARK: Private state
    @ObservationIgnored private var files: [URL] = []       // sorted by path
    @ObservationIgnored private var playlist: [URL] = []    // files, optionally shuffled
    @ObservationIgnored private var position = 0
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var scopedURL: URL?
    @ObservationIgnored private var sleepAssertion: IOPMAssertionID = 0

    private static let bookmarkKey = "folderBookmark"
    private static let settingsKey = "slideshowSettings"
    /// Decode images no larger than this (long edge, in pixels) to keep memory sane.
    private nonisolated static let maxPixelSize = 5120

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
           let saved = try? JSONDecoder().decode(SlideshowSettings.self, from: data) {
            settings = saved
        } else {
            settings = SlideshowSettings()
        }
        restoreFolder()
    }

    // MARK: Folder selection

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose a folder of images to display"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let data = try? url.bookmarkData(options: .withSecurityScope) {
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
        }
        open(folder: url)
    }

    private func restoreFolder() {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { return }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope) {
            UserDefaults.standard.set(fresh, forKey: Self.bookmarkKey)
        }
        open(folder: url)
    }

    private func open(folder url: URL) {
        scopedURL?.stopAccessingSecurityScopedResource()
        scopedURL = url.startAccessingSecurityScopedResource() ? url : nil
        folderURL = url
        rescan()
    }

    /// Re-reads the folder (also called when "include subfolders" changes).
    func rescan() {
        guard let folder = folderURL else { return }
        let recursive = settings.includeSubfolders
        scanTask?.cancel()
        isScanning = true
        scanTask = Task {
            let found = await Task.detached { Self.scan(folder, recursive: recursive) }.value
            guard !Task.isCancelled else { return }
            isScanning = false
            files = found
            imageCount = found.count
            buildPlaylist(startingAt: nil)
            showCurrent(step: 1)
            restartTimer()
        }
    }

    private nonisolated static func scan(_ folder: URL, recursive: Bool) -> [URL] {
        var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles, .skipsPackageDescendants]
        if !recursive { options.insert(.skipsSubdirectoryDescendants) }
        guard let enumerator = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.contentTypeKey], options: options) else { return [] }
        var result: [URL] = []
        for case let url as URL in enumerator {
            if let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType,
               type.conforms(to: .image) {
                result.append(url)
            }
        }
        return result.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    // MARK: Playlist

    private func buildPlaylist(startingAt current: URL?) {
        playlist = settings.shuffle ? files.shuffled() : files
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
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
        if old.includeSubfolders != settings.includeSubfolders {
            rescan()
        } else if old.shuffle != settings.shuffle {
            buildPlaylist(startingAt: playlist.indices.contains(position) ? playlist[position] : nil)
        }
        restartTimer()
    }

    private func restartTimer() {
        timerTask?.cancel()
        timerTask = nil
        let playing = !isPaused && playlist.count > 1
        setDisplaySleepPrevented(!isPaused && !playlist.isEmpty)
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
