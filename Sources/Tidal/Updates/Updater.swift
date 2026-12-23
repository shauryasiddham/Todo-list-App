import AppKit
import CryptoKit
import Foundation
import Observation
import SwiftUI
import TidalCore

/// A small, dependency-free updater backed by GitHub Releases.
///
/// Each release (built by .github/workflows/release.yml) carries `Tidal.zip` and
/// `Tidal.zip.sha256`. Tidal checks at launch and once a day; when a newer version
/// exists it shows a banner, and "Update & Relaunch" downloads, verifies, swaps the
/// app bundle in place and reopens it.
@MainActor
@Observable
final class Updater {
    enum Phase: Equatable {
        case idle
        case checking
        case upToDate
        case available(GitHubRelease)
        case downloading(GitHubRelease, progress: Double)
        case installing(GitHubRelease)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    /// Only show "Checking…" and "Up to date" when the user asked.
    private(set) var userInitiated = false
    private(set) var lastChecked: Date? = UserDefaults.standard.object(forKey: Prefs.lastUpdateCheck) as? Date

    let currentVersion: SemanticVersion
    let repo: String?

    /// Called right before quitting to relaunch, so the app can save.
    @ObservationIgnored var prepareToQuit: (() -> Void)?
    @ObservationIgnored private var dailyTask: Task<Void, Never>?
    @ObservationIgnored private var hideTask: Task<Void, Never>?

    static let zipName = "Tidal.zip"
    static let checksumName = "Tidal.zip.sha256"

    init(bundle: Bundle = .main) {
        let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        currentVersion = short.flatMap(SemanticVersion.init) ?? SemanticVersion("0")!
        repo = bundle.object(forInfoDictionaryKey: "TidalUpdateRepo") as? String
    }

    /// Updates only make sense for a real .app (not `swift run` or an Xcode debug build).
    var canUpdate: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && repo != nil
    }

    var bannerVisible: Bool {
        switch phase {
        case .idle: false
        case .checking, .upToDate: userInitiated
        default: true
        }
    }

    // MARK: Scheduling

    func startAutomaticChecks() {
        guard dailyTask == nil, Prefs.autoCheckUpdates, canUpdate else { return }
        dailyTask = Task { [weak self] in
            // Let launch finish first; updates are never urgent.
            try? await Task.sleep(for: .seconds(4))
            while !Task.isCancelled {
                await self?.check(userInitiated: false)
                try? await Task.sleep(for: .seconds(24 * 60 * 60))
            }
        }
    }

    func stopAutomaticChecks() {
        dailyTask?.cancel()
        dailyTask = nil
    }

    // MARK: Checking

    func check(userInitiated: Bool) async {
        switch phase {
        case .checking, .downloading, .installing: return
        default: break
        }
        self.userInitiated = userInitiated

        guard canUpdate, let repo else {
            if userInitiated {
                show(.failed("Updates work in the installed app. Build it with scripts/bundle.sh --install."))
            }
            return
        }

        show(.checking)
        do {
            let release = try await fetchLatestRelease(repo: repo)
            lastChecked = .now
            UserDefaults.standard.set(lastChecked, forKey: Prefs.lastUpdateCheck)

            let skipped = UserDefaults.standard.string(forKey: Prefs.skippedVersion)
            if let release, release.isNewer(than: currentVersion), userInitiated || skipped != release.tagName {
                show(.available(release))
            } else if userInitiated {
                show(.upToDate)
                autoHide(after: 3)
            } else {
                show(.idle)
            }
        } catch {
            show(userInitiated ? .failed("Couldn’t check for updates: \(error.localizedDescription)") : .idle)
        }
    }

    /// The newest published release, or nil when none has been published yet.
    private func fetchLatestRelease(repo: String) async throws -> GitHubRelease? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            throw UpdateError("The update address is invalid.")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Tidal-Updater", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: return try GitHubRelease.decode(data)
        case 404: return nil
        case 403, 429: throw UpdateError("GitHub is rate-limiting update checks. Try again later.")
        default: throw UpdateError("GitHub answered with status \(status).")
        }
    }

    // MARK: Banner actions

    func dismiss() {
        hideTask?.cancel()
        show(.idle)
    }

    func skip(_ release: GitHubRelease) {
        UserDefaults.standard.set(release.tagName, forKey: Prefs.skippedVersion)
        dismiss()
    }

    // MARK: Installing

    func installAndRelaunch(_ release: GitHubRelease) async {
        do {
            guard let zipAsset = release.asset(named: Self.zipName) else {
                throw UpdateError("This release doesn’t include \(Self.zipName).")
            }

            let fm = FileManager.default
            let appURL = Bundle.main.bundleURL
            guard fm.isWritableFile(atPath: appURL.deletingLastPathComponent().path) else {
                throw UpdateError("Tidal can’t replace itself in this folder. Move it to ~/Applications and try again.")
            }

            // A scratch folder on the same volume as the app, so the final swap is an atomic rename.
            let staging = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                     appropriateFor: appURL, create: true)
            let zipURL = staging.appending(path: Self.zipName)

            show(.downloading(release, progress: 0))
            try await download(zipAsset.browserDownloadURL, to: zipURL, expectedSize: zipAsset.size) { [weak self] p in
                self?.show(.downloading(release, progress: p))
            }

            show(.installing(release))
            if let checksumAsset = release.asset(named: Self.checksumName) {
                let (data, _) = try await URLSession.shared.data(from: checksumAsset.browserDownloadURL)
                guard let expected = Checksum.parseSHA256(String(decoding: data, as: UTF8.self)) else {
                    throw UpdateError("The update’s checksum file is unreadable.")
                }
                let actual = try await Task.detached { try Self.sha256(of: zipURL) }.value
                guard actual == expected else {
                    throw UpdateError("The download was corrupted (checksum mismatch). Nothing was changed.")
                }
            }

            try await Task.detached {
                try Self.run("/usr/bin/ditto", ["-x", "-k", zipURL.path, staging.path])
            }.value

            let newApp = staging.appending(path: "Tidal.app")
            guard let newBundle = Bundle(url: newApp),
                  newBundle.bundleIdentifier == Bundle.main.bundleIdentifier else {
                throw UpdateError("The downloaded app isn’t Tidal. Nothing was changed.")
            }
            try await Task.detached {
                try Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", newApp.path])
            }.value

            try relaunch(replacing: appURL, with: newApp, staging: staging)
        } catch {
            show(.failed((error as? UpdateError)?.message ?? error.localizedDescription))
        }
    }

    /// Hands off to a tiny shell script that waits for Tidal to quit, swaps the bundle and reopens it.
    private func relaunch(replacing appURL: URL, with newApp: URL, staging: URL) throws {
        let script = """
        #!/bin/sh
        PID="$1"; OLD="$2"; NEW="$3"; STAGING="$4"
        while kill -0 "$PID" 2>/dev/null; do sleep 0.2; done
        BACKUP="$STAGING/Tidal-previous.app"
        if mv "$OLD" "$BACKUP" && mv "$NEW" "$OLD"; then
          rm -rf "$BACKUP"
        else
          [ -d "$BACKUP" ] && [ ! -d "$OLD" ] && mv "$BACKUP" "$OLD"
        fi
        xattr -dr com.apple.quarantine "$OLD" 2>/dev/null
        open "$OLD"
        rm -rf "$STAGING"
        """
        let scriptURL = staging.appending(path: "relaunch.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            scriptURL.path,
            String(ProcessInfo.processInfo.processIdentifier),
            appURL.path,
            newApp.path,
            staging.path,
        ]
        try process.run()

        prepareToQuit?()
        NSApp.terminate(nil)
    }

    // MARK: Helpers

    private func show(_ phase: Phase) {
        withAnimation(.tidal) { self.phase = phase }
    }

    private func autoHide(after seconds: Double) {
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.phase == .upToDate else { return }
            self.show(.idle)
        }
    }

    private func download(_ url: URL, to destination: URL, expectedSize: Int,
                          progress: @escaping (Double) -> Void) async throws {
        let (bytes, response) = try await URLSession.shared.bytes(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateError("The download failed.")
        }
        let total = max(Int(http.expectedContentLength), expectedSize, 1)

        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(1 << 16)
        var written = 0
        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= 1 << 16 {
                try handle.write(contentsOf: buffer)
                written += buffer.count
                buffer.removeAll(keepingCapacity: true)
                progress(min(Double(written) / Double(total), 1))
            }
        }
        try handle.write(contentsOf: buffer)
        progress(1)
    }

    nonisolated private static func sha256(of url: URL) throws -> String {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError("\((tool as NSString).lastPathComponent) failed while installing the update.")
        }
    }
}

struct UpdateError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
    init(_ message: String) { self.message = message }
}
