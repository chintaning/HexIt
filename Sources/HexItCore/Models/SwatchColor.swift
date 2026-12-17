import Foundation

public struct SwatchColor: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var hex: String
    public var label: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        hex: String,
        label: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.hex = ColorConverter.normalizeHex(hex) ?? hex.uppercased()
        let trimmedLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.label = (trimmedLabel?.isEmpty == false) ? trimmedLabel : nil
        self.createdAt = createdAt
    }
}
