import Foundation

public struct AppVersion: Comparable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(major: Int, minor: Int = 0, patch: Int = 0) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
    }

    public init?(_ rawString: String) {
        var cleaned = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("v") || cleaned.hasPrefix("V") {
            cleaned.removeFirst()
        }
        // Strip optional pre-release or build metadata (e.g. "1.0.1-beta.1+12")
        if let dashIndex = cleaned.firstIndex(where: { $0 == "-" || $0 == "+" }) {
            cleaned = String(cleaned[..<dashIndex])
        }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 3 else {
            return nil
        }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, let value = Int(part), value >= 0 else {
                return nil
            }
            numbers.append(value)
        }
        self.major = numbers[0]
        self.minor = numbers.count > 1 ? numbers[1] : 0
        self.patch = numbers.count > 2 ? numbers[2] : 0
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public struct GitHubReleaseAsset: Codable, Equatable, Sendable {
    public let name: String
    public let browserDownloadURL: URL
    public let size: Int

    private enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
    }

    public init(name: String, browserDownloadURL: URL, size: Int) {
        self.name = name
        self.browserDownloadURL = browserDownloadURL
        self.size = size
    }
}

public struct GitHubReleaseInfo: Codable, Equatable, Sendable {
    public let tagName: String
    public let name: String?
    public let body: String?
    public let htmlURL: URL
    public let assets: [GitHubReleaseAsset]
    public let draft: Bool?
    public let prerelease: Bool?

    private enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case assets
        case draft
        case prerelease
    }

    public init(
        tagName: String,
        name: String? = nil,
        body: String? = nil,
        htmlURL: URL,
        assets: [GitHubReleaseAsset],
        draft: Bool? = false,
        prerelease: Bool? = false
    ) {
        self.tagName = tagName
        self.name = name
        self.body = body
        self.htmlURL = htmlURL
        self.assets = assets
        self.draft = draft
        self.prerelease = prerelease
    }
}

public struct AvailableUpdate: Equatable, Sendable {
    public let version: AppVersion
    public let tagName: String
    public let releaseNotes: String
    public let releasePageURL: URL
    public let downloadURL: URL
    public let assetSize: Int

    public init(
        version: AppVersion,
        tagName: String,
        releaseNotes: String,
        releasePageURL: URL,
        downloadURL: URL,
        assetSize: Int
    ) {
        self.version = version
        self.tagName = tagName
        self.releaseNotes = releaseNotes
        self.releasePageURL = releasePageURL
        self.downloadURL = downloadURL
        self.assetSize = assetSize
    }
}

public enum UpdateCheckError: Error, LocalizedError, Equatable, Sendable {
    case invalidVersion(String)
    case missingZipAsset(String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidVersion(let raw):
            return "Could not parse release version '\(raw)'."
        case .missingZipAsset(let tag):
            return "Release \(tag) has no downloadable .zip app archive."
        case .invalidResponse:
            return "Received an invalid response from GitHub."
        }
    }
}

public enum UpdateChecker {
    public static let defaultLatestReleaseAPIURL = URL(
        string: "https://api.github.com/repos/chintaning/HexIt/releases/latest"
    )!

    public static let defaultReleasesPageURL = URL(
        string: "https://github.com/chintaning/HexIt/releases"
    )!

    /// Evaluates a GitHub `/releases/latest` JSON payload against `currentVersionString`.
    /// Returns `nil` when the current version is already up to date (or newer).
    public static func evaluateRelease(
        data: Data,
        currentVersionString: String
    ) throws -> AvailableUpdate? {
        let release = try JSONDecoder().decode(GitHubReleaseInfo.self, from: data)

        if release.draft == true {
            return nil
        }

        guard let latestVersion = AppVersion(release.tagName) else {
            throw UpdateCheckError.invalidVersion(release.tagName)
        }
        guard let currentVersion = AppVersion(currentVersionString) else {
            throw UpdateCheckError.invalidVersion(currentVersionString)
        }

        guard latestVersion > currentVersion else {
            return nil
        }

        let zipAssets = release.assets.filter {
            $0.name.lowercased().hasSuffix(".zip")
        }
        guard let chosenAsset = zipAssets.first(where: { $0.name.localizedCaseInsensitiveContains("HexIt") })
            ?? zipAssets.first else {
            throw UpdateCheckError.missingZipAsset(release.tagName)
        }

        return AvailableUpdate(
            version: latestVersion,
            tagName: release.tagName,
            releaseNotes: (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            releasePageURL: release.htmlURL,
            downloadURL: chosenAsset.browserDownloadURL,
            assetSize: chosenAsset.size
        )
    }
}
