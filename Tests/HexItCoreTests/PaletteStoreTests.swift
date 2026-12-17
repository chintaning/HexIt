import Foundation
import Testing
@testable import HexItCore

@MainActor
@Suite("PaletteStore & Settings")
struct PaletteStoreTests {
    private func makeTempStorageURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("HexItTests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("palettes.json", isDirectory: false)
    }

    @Test("Persists brands and swatches to JSON and reloads")
    func persistsBrandCRUD() throws {
        let storageURL = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: storageURL.deletingLastPathComponent()) }

        let store = PaletteStore(storageURL: storageURL)
        #expect(store.brands.isEmpty)

        let brand = try #require(store.addBrand(name: "  Noting  "))
        #expect(brand.name == "Noting")

        let swatch = try #require(store.addColor(hex: "3b82f6", label: "Accent", toBrand: brand.id))
        #expect(swatch.hex == "#3B82F6")
        #expect(swatch.label == "Accent")

        store.renameBrand(id: brand.id, to: "Noting App")
        store.updateColorLabel(colorID: swatch.id, inBrand: brand.id, label: "Primary")
        #expect(store.updateColorHex(colorID: swatch.id, inBrand: brand.id, hex: "10b981") == true)
        #expect(store.updateColorHex(colorID: swatch.id, inBrand: brand.id, hex: "invalid") == false)

        let reloaded = PaletteStore(storageURL: storageURL)
        #expect(reloaded.brands.count == 1)
        #expect(reloaded.brands[0].name == "Noting App")
        #expect(reloaded.brands[0].colors.count == 1)
        #expect(reloaded.brands[0].colors[0].hex == "#10B981")
        #expect(reloaded.brands[0].colors[0].label == "Primary")

        reloaded.removeColor(colorID: swatch.id, fromBrand: brand.id)
        #expect(reloaded.brands[0].colors.isEmpty)

        reloaded.deleteBrand(id: brand.id)
        #expect(reloaded.brands.isEmpty)
    }

    @Test("Persists brand fonts and decodes legacy v1 JSON without fonts key")
    func persistsFontsAndDecodesLegacyJSON() throws {
        let storageURL = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: storageURL.deletingLastPathComponent()) }

        try FileManager.default.createDirectory(
            at: storageURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let legacyJSON = """
        {
          "version": 1,
          "brands": [
            {
              "id": "11111111-1111-1111-1111-111111111111",
              "name": "Legacy Brand",
              "colors": [],
              "createdAt": "2026-12-17T00:00:00Z"
            }
          ],
          "recentPicks": []
        }
        """
        try legacyJSON.data(using: .utf8)!.write(to: storageURL)

        let store = PaletteStore(storageURL: storageURL)
        #expect(store.brands.count == 1)
        #expect(store.brands[0].fonts.isEmpty)

        let font = try #require(store.addFont(familyName: "Inter", role: "Body", toBrand: store.brands[0].id))
        store.updateFontRole(fontID: font.id, inBrand: store.brands[0].id, role: "Heading")

        let reloaded = PaletteStore(storageURL: storageURL)
        #expect(reloaded.brands[0].fonts.count == 1)
        #expect(reloaded.brands[0].fonts[0].familyName == "Inter")
        #expect(reloaded.brands[0].fonts[0].role == "Heading")

        reloaded.removeFont(fontID: font.id, fromBrand: reloaded.brands[0].id)
        #expect(reloaded.brands[0].fonts.isEmpty)
    }

    @Test("Deduplicates recent picks and caps at maxRecentPicks")
    func recentPicksDeduplicationAndCap() throws {
        let storageURL = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: storageURL.deletingLastPathComponent()) }

        let store = PaletteStore(storageURL: storageURL)
        for index in 0..<15 {
            let hex = String(format: "#%02X0000", index)
            store.recordRecentPick(hex: hex)
        }
        #expect(store.recentPicks.count == PaletteStore.maxRecentPicks)
        #expect(store.recentPicks.first?.hex == "#0E0000")

        store.recordRecentPick(hex: "#050000")
        #expect(store.recentPicks.count == PaletteStore.maxRecentPicks)
        #expect(store.recentPicks.first?.hex == "#050000")
    }

    @Test("Promotes recent pick to a brand")
    func promotesRecentPickToBrand() throws {
        let storageURL = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: storageURL.deletingLastPathComponent()) }

        let store = PaletteStore(storageURL: storageURL)
        let brand = try #require(store.addBrand(name: "Acme"))
        let pick = try #require(store.recordRecentPick(hex: "#F43F5E"))

        let added = try #require(store.promoteRecentPick(pick.id, toBrand: brand.id))
        #expect(added.hex == "#F43F5E")
        #expect(store.brands[0].colors.map(\.hex) == ["#F43F5E"])
    }

    @Test("Settings persist hotkey enabled/disabled state and prefix toggle")
    func settingsPersistence() throws {
        let suiteName = "HexItSettingsTest-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = HexItSettings(defaults: defaults)
        #expect(settings.includeHashPrefix == true)
        #expect(settings.uppercaseHex == true)
        #expect(settings.defaultCopyFormat == .hex)
        #expect(settings.toastBehavior == .always)
        #expect(settings.menuBarIconStyle == .purpleHash)
        #expect(settings.monitorClipboardHex == true)
        #expect(settings.isHotKeyEnabled == true)
        #expect(settings.hotKey == .defaultEyedropper)
        #expect(settings.hotKey.displayString == "⇧⌘C")
        #expect(settings.isTrayHotKeyEnabled == true)
        #expect(settings.trayHotKey == .defaultTrayToggle)
        #expect(settings.trayHotKey.displayString == "⌥⌘H")

        settings.includeHashPrefix = false
        settings.uppercaseHex = false
        settings.defaultCopyFormat = .css
        settings.toastBehavior = .eyedropperOnly
        settings.menuBarIconStyle = .monochromeHash
        settings.monitorClipboardHex = false
        settings.isHotKeyEnabled = false
        settings.hotKey = HotKeyCombo(keyCode: 35, modifiers: [.option])
        settings.isTrayHotKeyEnabled = false
        settings.trayHotKey = HotKeyCombo(keyCode: 3, modifiers: [.control, .option])
        #expect(settings.hotKey.displayString == "⌥P")

        let reloaded = HexItSettings(defaults: defaults)
        #expect(reloaded.includeHashPrefix == false)
        #expect(reloaded.uppercaseHex == false)
        #expect(reloaded.defaultCopyFormat == .css)
        #expect(reloaded.toastBehavior == .eyedropperOnly)
        #expect(reloaded.menuBarIconStyle == .monochromeHash)
        #expect(reloaded.monitorClipboardHex == false)
        #expect(reloaded.isHotKeyEnabled == false)
        #expect(reloaded.hotKey == HotKeyCombo(keyCode: 35, modifiers: [.option]))
        #expect(reloaded.isTrayHotKeyEnabled == false)
        #expect(reloaded.trayHotKey == HotKeyCombo(keyCode: 3, modifiers: [.control, .option]))
    }

    @Test("Exports and imports backup JSON")
    func backupExportAndImport() throws {
        let sourceURL = makeTempStorageURL()
        let destURL = makeTempStorageURL()
        defer {
            try? FileManager.default.removeItem(at: sourceURL.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: destURL.deletingLastPathComponent())
        }

        let source = PaletteStore(storageURL: sourceURL)
        let brand = try #require(source.addBrand(name: "Noting"))
        source.addColor(hex: "#3B82F6", label: "Primary", toBrand: brand.id)
        source.addFont(familyName: "Inter", role: "Body", toBrand: brand.id)
        source.recordRecentPick(hex: "#10B981")

        let backupData = try source.exportBackupData()

        let dest = PaletteStore(storageURL: destURL)
        let count = try dest.importBackupData(backupData)
        #expect(count == 1)
        #expect(dest.brands.count == 1)
        #expect(dest.brands[0].colors.map(\.hex) == ["#3B82F6"])
        #expect(dest.brands[0].fonts.map(\.familyName) == ["Inter"])
        #expect(dest.recentPicks.map(\.hex) == ["#10B981"])
    }
}
