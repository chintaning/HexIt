import Foundation
import Observation

private struct PaletteDocument: Codable {
    var version: Int
    var brands: [BrandPalette]
    var recentPicks: [SwatchColor]
}

@MainActor
@Observable
public final class PaletteStore {
    public static let maxRecentPicks = 12

    public private(set) var brands: [BrandPalette] = []
    public private(set) var recentPicks: [SwatchColor] = []
    public let storageURL: URL

    public static var defaultStorageURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("HexIt", isDirectory: true)
            .appendingPathComponent("palettes.json", isDirectory: false)
    }

    public init(storageURL: URL = PaletteStore.defaultStorageURL) {
        self.storageURL = storageURL
        load()
    }

    // MARK: - Brand CRUD

    @discardableResult
    public func addBrand(name: String) -> BrandPalette? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let brand = BrandPalette(name: trimmed)
        brands.append(brand)
        save()
        return brand
    }

    public func renameBrand(id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = brands.firstIndex(where: { $0.id == id }) else {
            return
        }
        brands[index].name = trimmed
        save()
    }

    public func deleteBrand(id: UUID) {
        brands.removeAll { $0.id == id }
        save()
    }

    // MARK: - Brand Colors

    @discardableResult
    public func addColor(hex: String, label: String? = nil, toBrand brandID: UUID) -> SwatchColor? {
        guard let normalized = ColorConverter.normalizeHex(hex),
              let brandIndex = brands.firstIndex(where: { $0.id == brandID }) else {
            return nil
        }
        let swatch = SwatchColor(hex: normalized, label: label)
        brands[brandIndex].colors.append(swatch)
        save()
        return swatch
    }

    public func updateColorLabel(colorID: UUID, inBrand brandID: UUID, label: String?) {
        guard let brandIndex = brands.firstIndex(where: { $0.id == brandID }),
              let colorIndex = brands[brandIndex].colors.firstIndex(where: { $0.id == colorID }) else {
            return
        }
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        brands[brandIndex].colors[colorIndex].label = (trimmed?.isEmpty == false) ? trimmed : nil
        save()
    }

    @discardableResult
    public func updateColorHex(colorID: UUID, inBrand brandID: UUID, hex: String) -> Bool {
        guard let normalized = ColorConverter.normalizeHex(hex),
              let brandIndex = brands.firstIndex(where: { $0.id == brandID }),
              let colorIndex = brands[brandIndex].colors.firstIndex(where: { $0.id == colorID }) else {
            return false
        }
        brands[brandIndex].colors[colorIndex].hex = normalized
        save()
        return true
    }

    public func removeColor(colorID: UUID, fromBrand brandID: UUID) {
        guard let brandIndex = brands.firstIndex(where: { $0.id == brandID }) else {
            return
        }
        brands[brandIndex].colors.removeAll { $0.id == colorID }
        save()
    }

    // MARK: - Brand Fonts

    @discardableResult
    public func addFont(familyName: String, role: String? = nil, toBrand brandID: UUID) -> BrandFont? {
        let trimmed = familyName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let brandIndex = brands.firstIndex(where: { $0.id == brandID }) else {
            return nil
        }
        let font = BrandFont(familyName: trimmed, role: role)
        brands[brandIndex].fonts.append(font)
        save()
        return font
    }

    public func updateFontRole(fontID: UUID, inBrand brandID: UUID, role: String?) {
        guard let brandIndex = brands.firstIndex(where: { $0.id == brandID }),
              let fontIndex = brands[brandIndex].fonts.firstIndex(where: { $0.id == fontID }) else {
            return
        }
        let trimmed = role?.trimmingCharacters(in: .whitespacesAndNewlines)
        brands[brandIndex].fonts[fontIndex].role = (trimmed?.isEmpty == false) ? trimmed : nil
        save()
    }

    public func removeFont(fontID: UUID, fromBrand brandID: UUID) {
        guard let brandIndex = brands.firstIndex(where: { $0.id == brandID }) else {
            return
        }
        brands[brandIndex].fonts.removeAll { $0.id == fontID }
        save()
    }

    // MARK: - Recent Picks

    @discardableResult
    public func recordRecentPick(hex: String) -> SwatchColor? {
        guard let normalized = ColorConverter.normalizeHex(hex) else {
            return nil
        }
        recentPicks.removeAll { $0.hex == normalized }
        let pick = SwatchColor(hex: normalized)
        recentPicks.insert(pick, at: 0)
        if recentPicks.count > Self.maxRecentPicks {
            recentPicks = Array(recentPicks.prefix(Self.maxRecentPicks))
        }
        save()
        return pick
    }

    @discardableResult
    public func promoteRecentPick(_ pickID: UUID, toBrand brandID: UUID, removeFromRecent: Bool = false) -> SwatchColor? {
        guard let pick = recentPicks.first(where: { $0.id == pickID }) else {
            return nil
        }
        let added = addColor(hex: pick.hex, label: pick.label, toBrand: brandID)
        if added != nil && removeFromRecent {
            recentPicks.removeAll { $0.id == pickID }
            save()
        }
        return added
    }

    public func removeRecentPick(id: UUID) {
        recentPicks.removeAll { $0.id == id }
        save()
    }

    public func clearRecentPicks() {
        recentPicks.removeAll()
        save()
    }

    // MARK: - Backup Import / Export

    public func exportBackupData() throws -> Data {
        let doc = PaletteDocument(version: 1, brands: brands, recentPicks: recentPicks)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(doc)
    }

    @discardableResult
    public func importBackupData(_ data: Data) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let doc = try decoder.decode(PaletteDocument.self, from: data)

        var importedCount = 0
        for brand in doc.brands {
            if let existingIdx = brands.firstIndex(where: { $0.id == brand.id }) {
                brands[existingIdx] = brand
            } else {
                brands.append(brand)
            }
            importedCount += 1
        }

        for pick in doc.recentPicks.reversed() {
            if let normalized = ColorConverter.normalizeHex(pick.hex) {
                recentPicks.removeAll { $0.hex == normalized }
                recentPicks.insert(SwatchColor(id: pick.id, hex: normalized, label: pick.label, createdAt: pick.createdAt), at: 0)
            }
        }
        if recentPicks.count > Self.maxRecentPicks {
            recentPicks = Array(recentPicks.prefix(Self.maxRecentPicks))
        }

        save()
        return importedCount
    }

    // MARK: - Persistence

    private func load() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else {
            return
        }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let doc = try decoder.decode(PaletteDocument.self, from: data)
            self.brands = doc.brands
            self.recentPicks = doc.recentPicks
        } catch {
            // Keep empty in-memory state if file is unreadable/corrupted
        }
    }

    private func save() {
        do {
            let directory = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let doc = PaletteDocument(version: 1, brands: brands, recentPicks: recentPicks)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(doc)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Disk write errors are non-fatal for in-memory UI state
        }
    }
}
