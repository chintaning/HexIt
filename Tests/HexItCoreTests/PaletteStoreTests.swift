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
        #expect(settings.monitorClipboardHex == true)
        #expect(settings.isHotKeyEnabled == true)
        #expect(settings.hotKey == .defaultEyedropper)
        #expect(settings.hotKey.displayString == "⇧⌘C")

        settings.includeHashPrefix = false
        settings.monitorClipboardHex = false
        settings.isHotKeyEnabled = false
        settings.hotKey = HotKeyCombo(keyCode: 35, modifiers: [.option])
        #expect(settings.hotKey.displayString == "⌥P")

        let reloaded = HexItSettings(defaults: defaults)
        #expect(reloaded.includeHashPrefix == false)
        #expect(reloaded.monitorClipboardHex == false)
        #expect(reloaded.isHotKeyEnabled == false)
        #expect(reloaded.hotKey == HotKeyCombo(keyCode: 35, modifiers: [.option]))
    }
}
