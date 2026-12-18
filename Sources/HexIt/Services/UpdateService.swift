import AppKit
import Foundation
import HexItCore
import Observation

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate(version: String)
    case available(AvailableUpdate)
    case downloading(progress: Double?)
    case installing
    case failed(String)
}

@MainActor
@Observable
final class UpdateService {
    private(set) var status: UpdateStatus = .idle

    var currentVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    var isBusy: Bool {
        switch status {
        case .checking, .downloading, .installing:
            return true
        case .idle, .upToDate, .available, .failed:
            return false
        }
    }

    func checkForUpdates() async {
        guard !isBusy else { return }
        status = .checking

        var request = URLRequest(url: UpdateChecker.defaultLatestReleaseAPIURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("HexIt/\(currentVersionString)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                status = .failed("Unexpected network response.")
                return
            }

            if http.statusCode == 404 {
                status = .upToDate(version: currentVersionString)
                return
            }
            if http.statusCode == 403 || http.statusCode == 429 {
                status = .failed("GitHub API rate limit reached. Try again later or check Releases.")
                return
            }
            guard (200...299).contains(http.statusCode) else {
                status = .failed("GitHub returned HTTP \(http.statusCode).")
                return
            }

            if let update = try UpdateChecker.evaluateRelease(
                data: data,
                currentVersionString: currentVersionString
            ) {
                status = .available(update)
            } else {
                status = .upToDate(version: currentVersionString)
            }
        } catch {
            status = .failed("Update check failed: \(error.localizedDescription)")
        }
    }

    func downloadAndInstall(_ update: AvailableUpdate) async {
        guard !isBusy else { return }

        let targetAppURL = Bundle.main.bundleURL
        guard targetAppURL.pathExtension == "app" else {
            status = .failed("Auto-update requires running from a HexIt.app bundle.")
            return
        }

        let parentDir = targetAppURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parentDir.path) else {
            status = .failed("Cannot write to \(parentDir.path). Move HexIt.app to /Applications or update manually.")
            return
        }

        let stagingRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("HexItUpdate-\(UUID().uuidString)", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
            let zipDestination = stagingRoot.appendingPathComponent("HexItUpdate.zip")

            status = .downloading(progress: 0)
            let downloader = UpdateDownloader(destinationURL: zipDestination) { [weak self] progress in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if case .downloading = self.status {
                        self.status = .downloading(progress: progress)
                    }
                }
            }
            try await downloader.download(from: update.downloadURL)

            status = .installing
            let extractDir = stagingRoot.appendingPathComponent("extracted", isDirectory: true)
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

            let dittoSuccess = try await extractZip(zipURL: zipDestination, to: extractDir)
            guard dittoSuccess else {
                try? FileManager.default.removeItem(at: stagingRoot)
                status = .failed("Failed to extract update archive.")
                return
            }

            guard let stagedAppURL = findAppBundle(in: extractDir),
                  validateStagedApp(stagedAppURL, expectedBundleID: Bundle.main.bundleIdentifier) else {
                try? FileManager.default.removeItem(at: stagingRoot)
                status = .failed("Downloaded archive did not contain a valid HexIt.app bundle.")
                return
            }

            try launchSelfReplaceHelper(
                stagedAppURL: stagedAppURL,
                targetAppURL: targetAppURL,
                stagingRootURL: stagingRoot
            )

            NSApp.terminate(nil)
        } catch {
            try? FileManager.default.removeItem(at: stagingRoot)
            status = .failed("Update failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Helpers

    private func extractZip(zipURL: URL, to destinationDir: URL) async throws -> Bool {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["-x", "-k", zipURL.path, destinationDir.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        }.value
    }

    private func findAppBundle(in root: URL) -> URL? {
        let direct = root.appendingPathComponent("HexIt.app", isDirectory: true)
        if FileManager.default.fileExists(atPath: direct.path) {
            return direct
        }
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        for case let url as URL in enumerator {
            if url.pathExtension == "app" {
                return url
            }
        }
        return nil
    }

    private func validateStagedApp(_ appURL: URL, expectedBundleID: String?) -> Bool {
        let executableURL = appURL
            .appendingPathComponent("Contents/MacOS/HexIt", isDirectory: false)
        guard FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            return false
        }

        let infoURL = appURL.appendingPathComponent("Contents/Info.plist", isDirectory: false)
        guard let data = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return false
        }

        if let expectedBundleID,
           let stagedBundleID = plist["CFBundleIdentifier"] as? String {
            return stagedBundleID == expectedBundleID
        }
        return true
    }

    private func launchSelfReplaceHelper(
        stagedAppURL: URL,
        targetAppURL: URL,
        stagingRootURL: URL
    ) throws {
        let scriptURL = stagingRootURL.appendingPathComponent("replace_and_relaunch.sh")
        let script = """
        #!/bin/sh
        PID="$1"
        STAGED_APP="$2"
        TARGET_APP="$3"
        STAGING_ROOT="$4"
        BACKUP_APP="${TARGET_APP}.hexit-backup"

        i=0
        while kill -0 "$PID" 2>/dev/null && [ $i -lt 75 ]; do
            sleep 0.2
            i=$((i + 1))
        done

        rm -rf "$BACKUP_APP"
        if [ -d "$TARGET_APP" ]; then
            mv "$TARGET_APP" "$BACKUP_APP" || exit 1
        fi

        if mv "$STAGED_APP" "$TARGET_APP"; then
            rm -rf "$BACKUP_APP"
        else
            if [ -d "$BACKUP_APP" ]; then
                mv "$BACKUP_APP" "$TARGET_APP"
            fi
            exit 1
        fi

        xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
        rm -rf "$STAGING_ROOT"
        open "$TARGET_APP"
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            scriptURL.path,
            String(ProcessInfo.processInfo.processIdentifier),
            stagedAppURL.path,
            targetAppURL.path,
            stagingRootURL.path
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}

private final class UpdateDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destinationURL: URL
    private let onProgress: @Sendable (Double?) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private var session: URLSession?
    private let lock = NSLock()

    init(destinationURL: URL, onProgress: @escaping @Sendable (Double?) -> Void) {
        self.destinationURL = destinationURL
        self.onProgress = onProgress
    }

    func download(from url: URL) async throws {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            self.continuation = continuation
            lock.unlock()

            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 30
            let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            self.session = session
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesExpectedToWrite > 0 {
            let fraction = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
            onProgress(fraction)
        } else {
            onProgress(nil)
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: location, to: destinationURL)
            finish(with: .success(()))
        } catch {
            finish(with: .failure(error))
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        if let error {
            finish(with: .failure(error))
        }
    }

    private func finish(with result: Result<Void, Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        lock.unlock()

        session?.finishTasksAndInvalidate()
        session = nil

        switch result {
        case .success:
            cont?.resume()
        case .failure(let error):
            cont?.resume(throwing: error)
        }
    }
}
