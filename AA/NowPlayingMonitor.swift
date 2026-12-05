// NowPlayingMonitor.swift
// Singularity-specific: process and fallback plumbing for the now-playing
// pill (PLAN.md §10, Run A2). App target only.
// - Runs mediaremote-adapter.pl through /usr/bin/perl and folds its
//   stream into NowPlayingInfo (see NowPlaying.swift).
// - Falls back to AppleScript polling of Spotify / Music when the
//   adapter is unavailable or keeps exiting.
// - Sends play/pause, next and previous via MediaRemote or AppleScript.

import AppKit
import Combine
import Foundation

@MainActor
final class NowPlayingMonitor: ObservableObject {
    static let shared = NowPlayingMonitor()

    @Published private(set) var info: NowPlayingInfo?

    /// What the system (MediaRemote / AppleScript) reports (§42).
    private var systemInfo: NowPlayingInfo? { didSet { mergeMedia() } }
    /// What a notch browser tab is playing (§42).
    private var browserInfo: NowPlayingInfo? { didSet { mergeMedia() } }

    private func mergeMedia() {
        let next = BrowserMedia.pick(system: systemInfo, browser: browserInfo)
        if next != info { info = next }
    }

    /// Called by BrowserManager once a second while a browser tab exists.
    func setBrowserMedia(_ media: NowPlayingInfo?) {
        if media != browserInfo { browserInfo = media }
    }

    @Published private(set) var usingFallback = false
    /// Every running app with media (PLAN.md §16), refreshed every 2 s
    /// while the media dropdown is open.
    @Published private(set) var players: [NowPlayingInfo] = []
    private var scanTimer: Timer?
    private var scanning = false

    static let playerApps = [
        "com.apple.Music", "com.spotify.client", "com.apple.podcasts", "com.apple.TV",
        "com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "company.thebrowser.Browser",
        "com.microsoft.edgemac", "org.mozilla.firefox", "com.vivaldi.Vivaldi",
        "org.videolan.vlc", "com.colliderli.iina",
    ]

    private var process: Process?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var restartTask: Task<Void, Never>?
    private var fallbackTimer: Timer?
    private var exitDates: [Date] = []
    private var isStarted = false
    private var sendCommand: (@convention(c) (Int, AnyObject?) -> Void)?

    private init() {}

    func start() {
        guard !isStarted else { return }
        isStarted = true
        Self.endLeftoverAdapters()
        launchAdapter()
    }

    /// A force-quit Singularity leaves its perl adapter running (it only notices
    /// the closed pipe on its next write). Only one Singularity runs at a time,
    /// so any adapter started from this bundle's script is a leftover.
    private static func endLeftoverAdapters() {
        guard let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl") else { return }
        let pkill = Process()
        pkill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        pkill.arguments = ["-f", NSRegularExpression.escapedPattern(for: script.path) + " .* stream"]
        pkill.standardOutput = FileHandle.nullDevice
        pkill.standardError = FileHandle.nullDevice
        try? pkill.run()
        pkill.waitUntilExit()
    }

    func stop() {
        isStarted = false
        restartTask?.cancel()
        restartTask = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        teardownProcess()
        usingFallback = false
        exitDates.removeAll()
    }

    func startPlayerScan() {
        scanPlayers()
        guard scanTimer == nil else { return }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.scanPlayers() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        scanTimer = timer
    }

    func stopPlayerScan() {
        scanTimer?.invalidate()
        scanTimer = nil
    }

    /// Make another player the current one. Music and Spotify start playing;
    /// other apps (browsers) are brought to the front, because macOS only
    /// lets Singularity send commands to the current player.
    func switchTo(_ player: NowPlayingInfo) {
        if let app = MediaApp(rawValue: player.bundleId),
           let script = NSAppleScript(source: NowPlayingAppleScript.command("play", for: app)) {
            var error: NSDictionary?
            _ = script.executeAndReturnError(&error)
            if error == nil { return }
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.bundleId) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func scanPlayers() {
        guard !scanning,
              let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              let frameworks = Bundle.main.privateFrameworksURL else { return }
        let framework = frameworks.appendingPathComponent("MediaRemoteAdapter.framework").path
        let running = Self.playerApps.filter {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }
        scanning = true
        DispatchQueue.global(qos: .utility).async {
            var found: [NowPlayingInfo] = []
            for bundleId in running {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
                process.arguments = [script.path, framework, "get", "--no-artwork", "--bundle-id=\(bundleId)"]
                let out = Pipe()
                process.standardOutput = out
                process.standardError = FileHandle.nullDevice
                guard (try? process.run()) != nil else { continue }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                for player in NowPlayingStream.players(fromGetOutput: data, bundleId: bundleId)
                where !found.contains(where: { $0.bundleId == player.bundleId && $0.title == player.title }) {
                    found.append(player)
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.players = found
                    self.scanning = false
                }
            }
        }
    }

    func togglePlayPause() { if info?.bundleId == BrowserMedia.bundleId { BrowserManager.shared.toggleMedia(); return }; send(2, verb: "playpause") }
    func next() { if info?.bundleId == BrowserMedia.bundleId { return }; send(4, verb: "next track") }
    func previous() { if info?.bundleId == BrowserMedia.bundleId { return }; send(5, verb: "previous track") }

    // MARK: - Adapter process

    private func launchAdapter() {
        guard isStarted, !usingFallback else { return }

        guard let scriptURL = Bundle.main.url(forResource: "mediaremote-adapter",
                                              withExtension: "pl"),
              let frameworksURL = Bundle.main.privateFrameworksURL else {
            beginFallback()
            return
        }
        let frameworkURL = frameworksURL
            .appendingPathComponent("MediaRemoteAdapter.framework")
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: scriptURL.path),
              fileManager.fileExists(atPath: frameworkURL.path) else {
            beginFallback()
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [scriptURL.path, frameworkURL.path, "stream", "--debounce=150"]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let buffer = LineBuffer()
        stdoutPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            let lines = buffer.append(chunk)
            guard !lines.isEmpty else { return }
            // The main queue keeps lines in order (separate Tasks may not),
            // and each diff line builds on the one before it.
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    for line in lines { self.systemInfo = NowPlayingStream.apply(line, to: self.systemInfo) }
                }
            }
        }
        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            _ = handle.availableData
        }

        process.terminationHandler = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleExit()
            }
        }

        do {
            try process.run()
        } catch {
            beginFallback()
            return
        }

        self.process = process
        self.stdoutPipe = stdoutPipe
        self.stderrPipe = stderrPipe
    }

    private func handleExit() {
        guard isStarted, !usingFallback else { return }
        teardownProcess()

        let now = Date()
        exitDates.append(now)
        exitDates.removeAll { now.timeIntervalSince($0) > 60 }
        if exitDates.count >= 3 {
            beginFallback()
        } else {
            scheduleRestart()
        }
    }

    private func scheduleRestart() {
        restartTask?.cancel()
        restartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.launchAdapter()
        }
    }

    private func teardownProcess() {
        stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        stderrPipe?.fileHandleForReading.readabilityHandler = nil
        if let process {
            process.terminationHandler = nil
            if process.isRunning {
                process.terminate()
            }
        }
        process = nil
        stdoutPipe = nil
        stderrPipe = nil
    }

    // MARK: - AppleScript fallback

    private func beginFallback() {
        guard isStarted else { return }
        usingFallback = true
        restartTask?.cancel()
        restartTask = nil
        teardownProcess()

        pollFallback()

        guard fallbackTimer == nil else { return }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollFallback()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fallbackTimer = timer
    }

    private func pollFallback() {
        guard isStarted, usingFallback else { return }
        for app in [MediaApp.spotify, .music] {
            let running = NSRunningApplication
                .runningApplications(withBundleIdentifier: app.rawValue)
            guard !running.isEmpty else { continue }
            guard let script = NSAppleScript(source: NowPlayingAppleScript.source(for: app))
            else { continue }
            var error: NSDictionary?
            let result = script.executeAndReturnError(&error)
            guard error == nil,
                  let output = result.stringValue,
                  let parsed = NowPlayingAppleScript.parse(output, app: app) else {
                continue
            }
            systemInfo = parsed
            return
        }
        systemInfo = nil
    }

    // MARK: - Commands

    private func send(_ command: Int, verb: String) {
        if !usingFallback, sendMediaRemote(command) { return }
        sendAppleScript(verb)
    }

    private func sendMediaRemote(_ command: Int) -> Bool {
        if sendCommand == nil {
            sendCommand = Self.loadSendCommand()
        }
        guard let sendCommand else { return false }
        sendCommand(command, nil)
        return true
    }

    private static func loadSendCommand() -> (@convention(c) (Int, AnyObject?) -> Void)? {
        let url = URL(fileURLWithPath:
            "/System/Library/PrivateFrameworks/MediaRemote.framework")
        guard let bundle = CFBundleCreate(kCFAllocatorDefault, url as CFURL),
              let pointer = CFBundleGetFunctionPointerForName(
                bundle, "MRMediaRemoteSendCommand" as CFString) else {
            return nil
        }
        return unsafeBitCast(pointer,
                             to: (@convention(c) (Int, AnyObject?) -> Void).self)
    }

    private func sendAppleScript(_ verb: String) {
        guard let bundleId = info?.bundleId,
              let app = MediaApp(rawValue: bundleId),
              let script = NSAppleScript(source: NowPlayingAppleScript.command(verb, for: app))
        else { return }
        var error: NSDictionary?
        _ = script.executeAndReturnError(&error)
    }
}

/// Collects stdout chunks and yields whole newline-terminated lines.
/// The readability handler runs off the main thread, so the buffer is locked.
private final class LineBuffer {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) -> [Data] {
        lock.lock()
        defer { lock.unlock() }
        data.append(chunk)

        var lines: [Data] = []
        while let newline = data.firstIndex(of: 0x0A) {
            lines.append(Data(data[data.startIndex..<newline]))
            data.removeSubrange(data.startIndex...newline)
        }
        return lines
    }
}
