import Foundation

public struct BrandPalette: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var colors: [SwatchColor]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        colors: [SwatchColor] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.colors = colors
        self.createdAt = createdAt
    }
}
