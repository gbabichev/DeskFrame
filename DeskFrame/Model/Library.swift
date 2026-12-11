//
//  Library.swift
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
    var panEffect = false              // slow zoom and drift across each image
    var autoStart = true               // new windows begin playing instead of showing Home

    init() {}

    // Tolerant decoding, so settings saved by older versions still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        interval = try c.decodeIfPresent(Double.self, forKey: .interval) ?? interval
        shuffle = try c.decodeIfPresent(Bool.self, forKey: .shuffle) ?? shuffle
        fillScreen = try c.decodeIfPresent(Bool.self, forKey: .fillScreen) ?? fillScreen
        includeSubfolders = try c.decodeIfPresent(Bool.self, forKey: .includeSubfolders) ?? includeSubfolders
        keepAwake = try c.decodeIfPresent(Bool.self, forKey: .keepAwake) ?? keepAwake
        panEffect = try c.decodeIfPresent(Bool.self, forKey: .panEffect) ?? panEffect
        autoStart = try c.decodeIfPresent(Bool.self, forKey: .autoStart) ?? autoStart
    }
}

struct Source: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let bookmark: Data
}

/// The folders and settings shared by every window, plus the images found in them.
@Observable
final class Library {
    private(set) var sources: [Source] = []
    private(set) var counts: [UUID: Int] = [:]      // images found per source
    private(set) var files: [URL] = []              // every image, sorted by path, de-duplicated
    private(set) var isScanning = false
    /// True only once a scan has run longer than `scanIndicatorDelay`, so quick scans don't flash a spinner.
    private(set) var showsScanIndicator = false
    /// Bumped whenever `files` changes, so windows know to refresh their playlists.
    private(set) var filesVersion = 0
    var settings: SlideshowSettings

    var imageCount: Int { files.count }

    @ObservationIgnored private var appliedSettings: SlideshowSettings
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var indicatorTask: Task<Void, Never>?
    @ObservationIgnored private var perSource: [UUID: [URL]] = [:]   // images found in each source
    @ObservationIgnored private var rescanning: Set<UUID> = []

    private static let scanIndicatorDelay = Duration.milliseconds(400)
    private static let bookmarksKey = "folderBookmarks"
    private static let legacyBookmarkKey = "folderBookmark"
    private static let settingsKey = "slideshowSettings"

    init() {
        let loaded: SlideshowSettings
        if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
           let saved = try? JSONDecoder().decode(SlideshowSettings.self, from: data) {
            loaded = saved
        } else {
            loaded = SlideshowSettings()
        }
        settings = loaded
        appliedSettings = loaded
        restoreSources()
        rescan()
    }

    var folderSummary: String {
        switch sources.count {
        case 0: return ""
        case 1: return sources[0].url.lastPathComponent
        default: return "\(sources.count) folders"
        }
    }

    // MARK: Settings

    /// Saves settings and reacts to library-level changes. Every window calls this when settings
    /// change; only the first call after a change does anything.
    func settingsChanged() {
        guard settings != appliedSettings else { return }
        let old = appliedSettings
        appliedSettings = settings
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
        if old.includeSubfolders != settings.includeSubfolders { rescan() }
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
            perSource = [:]
            mergeSources()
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
            perSource[id] = found
            mergeSources()
        }
    }

    /// Combines every source's images into one sorted, de-duplicated list.
    private func mergeSources() {
        counts = perSource.mapValues(\.count)
        var seen = Set<URL>()
        files = sources.flatMap { perSource[$0.id] ?? [] }.filter { seen.insert($0).inserted }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        filesVersion += 1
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
}
