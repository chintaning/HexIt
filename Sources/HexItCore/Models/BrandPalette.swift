import Foundation

public struct BrandPalette: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var colors: [SwatchColor]
    public var fonts: [BrandFont]
    public let createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, name, colors, fonts, createdAt
    }

    public init(
        id: UUID = UUID(),
        name: String,
        colors: [SwatchColor] = [],
        fonts: [BrandFont] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.colors = colors
        self.fonts = fonts
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.colors = try container.decodeIfPresent([SwatchColor].self, forKey: .colors) ?? []
        self.fonts = try container.decodeIfPresent([BrandFont].self, forKey: .fonts) ?? []
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
    }
}
