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
    var keepAwake = true               // hold off display sleep while playing

    init() {}

    // Tolerant decoding, so settings saved by older versions still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        interval = try c.decodeIfPresent(Double.self, forKey: .interval) ?? interval
        shuffle = try c.decodeIfPresent(Bool.self, forKey: .shuffle) ?? shuffle
        fillScreen = try c.decodeIfPresent(Bool.self, forKey: .fillScreen) ?? fillScreen
        includeSubfolders = try c.decodeIfPresent(Bool.self, forKey: .includeSubfolders) ?? includeSubfolders
        keepAwake = try c.decodeIfPresent(Bool.self, forKey: .keepAwake) ?? keepAwake
    }
}

struct Source: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let bookmark: Data
}

@Observable
final class SlideshowModel {
    // MARK: Observable state
    private(set) var sources: [Source] = []
    private(set) var counts: [UUID: Int] = [:]      // images found per source
    var showHome = false
    private(set) var currentImage: NSImage?
    private(set) var currentName = ""
    private(set) var slideID = 0
    private(set) var imageCount = 0
    private(set) var isScanning = false
    /// True only once a scan has run longer than `scanIndicatorDelay`, so quick scans don't flash a spinner.
    private(set) var showsScanIndicator = false
    var isPaused = false
    var settings: SlideshowSettings

    // MARK: Private state
    @ObservationIgnored private var files: [URL] = []       // sorted by path
    @ObservationIgnored private var playlist: [URL] = []    // files, optionally shuffled
    @ObservationIgnored private var position = 0
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var indicatorTask: Task<Void, Never>?
    @ObservationIgnored private var perSource: [UUID: [URL]] = [:]   // images found in each source
    @ObservationIgnored private var rescanning: Set<UUID> = []
    @ObservationIgnored private var sleepAssertion: IOPMAssertionID = 0

    private static let scanIndicatorDelay = Duration.milliseconds(400)
    private static let bookmarksKey = "folderBookmarks"
    private static let legacyBookmarkKey = "folderBookmark"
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
        restoreSources()
        showHome = sources.isEmpty
        rescan()
    }

    var folderSummary: String {
        switch sources.count {
        case 0: return ""
        case 1: return sources[0].url.lastPathComponent
        default: return "\(sources.count) folders"
        }
    }

    // MARK: Sources

    func addFolders() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.message = "Choose folders of images to display"
        guard panel.runModal() == .OK else { return }
        var added = false
        for url in panel.urls where !sources.contains(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
            guard let data = try? url.bookmarkData(options: .withSecurityScope) else { continue }
            _ = url.startAccessingSecurityScopedResource()
            sources.append(Source(url: url, bookmark: data))
            added = true
        }
        if added { saveSources(); rescan() }
    }

    func remove(_ source: Source) {
        source.url.stopAccessingSecurityScopedResource()
        sources.removeAll { $0.id == source.id }
        saveSources()
        rescan()
    }

    func goHome() {
        showHome = true
        restartTimer()
    }

    func startSlideshow() {
        guard imageCount > 0 else { return }
        showHome = false
        if currentImage == nil { showCurrent(step: 1) }
        restartTimer()
    }

    private func saveSources() {
        UserDefaults.standard.set(sources.map(\.bookmark), forKey: Self.bookmarksKey)
    }

    private func restoreSources() {
        var stored = UserDefaults.standard.array(forKey: Self.bookmarksKey) as? [Data] ?? []
        if stored.isEmpty, let legacy = UserDefaults.standard.data(forKey: Self.legacyBookmarkKey) {
            stored = [legacy]   // migrate the single-folder version
        }
        for data in stored {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                     relativeTo: nil, bookmarkDataIsStale: &stale) else { continue }
            _ = url.startAccessingSecurityScopedResource()
            let fresh = stale ? ((try? url.bookmarkData(options: .withSecurityScope)) ?? data) : data
            sources.append(Source(url: url, bookmark: fresh))
        }
        saveSources()
    }

    /// Re-reads every source folder (also called when "include subfolders" changes).
    func rescan() {
        scanTask?.cancel()
        indicatorTask?.cancel()
        showsScanIndicator = false
        guard !sources.isEmpty else {
            isScanning = false
            files = []; playlist = []; counts = [:]; imageCount = 0
            currentImage = nil; currentName = ""
            restartTimer()
            return
        }
        let targets = sources.map { ($0.id, $0.url) }
        let recursive = settings.includeSubfolders
        isScanning = true
        indicatorTask = Task {
            try? await Task.sleep(for: Self.scanIndicatorDelay)
            if !Task.isCancelled, isScanning { showsScanIndicator = true }
        }
        scanTask = Task {
            let results = await Task.detached {
                targets.map { ($0.0, Self.scan($0.1, recursive: recursive)) }
            }.value
            guard !Task.isCancelled else { return }
            isScanning = false
            indicatorTask?.cancel()
            showsScanIndicator = false
            perSource = Dictionary(uniqueKeysWithValues: results)
            mergeSources()
            buildPlaylist(startingAt: nil)
            showCurrent(step: 1)
            restartTimer()
        }
    }

    /// Re-reads one folder (for photos added since launch), keeping the current image on screen.
    func rescan(_ source: Source) {
        guard !isScanning, rescanning.insert(source.id).inserted else { return }
        let url = source.url
        let id = source.id
        let recursive = settings.includeSubfolders
        Task {
            let found = await Task.detached { Self.scan(url, recursive: recursive) }.value
            rescanning.remove(id)
            guard sources.contains(where: { $0.id == id }), !isScanning else { return }
            let current = playlist.indices.contains(position) ? playlist[position] : nil
            perSource[id] = found
            mergeSources()
            buildPlaylist(startingAt: current)
            if let current, playlist.contains(current) {
                restartTimer()
            } else {
                position = 0
                showCurrent(step: 1)
                restartTimer()
            }
        }
    }

    /// Combines every source's images into one sorted, de-duplicated list.
    private func mergeSources() {
        counts = perSource.mapValues(\.count)
        var seen = Set<URL>()
        files = sources.flatMap { perSource[$0.id] ?? [] }.filter { seen.insert($0).inserted }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        imageCount = files.count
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
