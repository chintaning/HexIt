import Foundation
import Testing
@testable import HexItCore

@Suite("UpdateChecker")
struct UpdateCheckerTests {
    @Test("Parses and compares semantic versions numerically")
    func parsesAndComparesVersions() {
        #expect(AppVersion("v1.0.0") == AppVersion(major: 1, minor: 0, patch: 0))
        #expect(AppVersion("V1.2") == AppVersion(major: 1, minor: 2, patch: 0))
        #expect(AppVersion("1.0.10-beta.1")! > AppVersion("1.0.2")!)
        #expect(AppVersion("2.0.0")! > AppVersion("1.9.9")!)
        #expect(AppVersion("invalid") == nil)
        #expect(AppVersion("") == nil)
    }

    @Test("Returns AvailableUpdate when GitHub release is newer and includes zip asset")
    func detectsNewerRelease() throws {
        let json = """
        {
          "tag_name": "v1.0.1",
          "name": "HexIt v1.0.1",
          "body": "Fixed drop shadow clamping.",
          "html_url": "https://github.com/chintaning/HexIt/releases/tag/v1.0.1",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "checksums.txt",
              "browser_download_url": "https://github.com/chintaning/HexIt/releases/download/v1.0.1/checksums.txt",
              "size": 128
            },
            {
              "name": "HexIt-v1.0.1-macOS-arm64.zip",
              "browser_download_url": "https://github.com/chintaning/HexIt/releases/download/v1.0.1/HexIt-v1.0.1-macOS-arm64.zip",
              "size": 850000
            }
          ]
        }
        """

        let evaluated = try UpdateChecker.evaluateRelease(
            data: Data(json.utf8),
            currentVersionString: "1.0.0"
        )
        let update = try #require(evaluated)

        #expect(update.version == AppVersion(major: 1, minor: 0, patch: 1))
        #expect(update.tagName == "v1.0.1")
        #expect(update.releaseNotes == "Fixed drop shadow clamping.")
        #expect(update.downloadURL.lastPathComponent == "HexIt-v1.0.1-macOS-arm64.zip")
        #expect(update.assetSize == 850000)
    }

    @Test("Returns nil when current version matches or exceeds release")
    func upToDateWhenEqualOrNewer() throws {
        let json = """
        {
          "tag_name": "v1.0.0",
          "html_url": "https://github.com/chintaning/HexIt/releases/tag/v1.0.0",
          "assets": [
            {
              "name": "HexIt-v1.0.0-macOS-arm64.zip",
              "browser_download_url": "https://github.com/chintaning/HexIt/releases/download/v1.0.0/HexIt-v1.0.0-macOS-arm64.zip",
              "size": 830000
            }
          ]
        }
        """

        #expect(try UpdateChecker.evaluateRelease(data: Data(json.utf8), currentVersionString: "1.0.0") == nil)
        #expect(try UpdateChecker.evaluateRelease(data: Data(json.utf8), currentVersionString: "1.1.0") == nil)
    }

    @Test("Throws missingZipAsset when newer release has no zip file")
    func throwsWhenZipMissing() throws {
        let json = """
        {
          "tag_name": "v1.0.2",
          "html_url": "https://github.com/chintaning/HexIt/releases/tag/v1.0.2",
          "assets": []
        }
        """

        #expect(throws: UpdateCheckError.missingZipAsset("v1.0.2")) {
            try UpdateChecker.evaluateRelease(data: Data(json.utf8), currentVersionString: "1.0.0")
        }
    }
}
