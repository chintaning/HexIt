import Foundation

public enum FontCopyFormat: String, CaseIterable, Sendable {
    case name = "Font Name"
    case css = "CSS font-family"
    case swiftUI = "SwiftUI Font"
}

public struct BrandFont: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var familyName: String
    public var role: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        familyName: String,
        role: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.familyName = familyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedRole = role?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.role = (trimmedRole?.isEmpty == false) ? trimmedRole : nil
        self.createdAt = createdAt
    }
}
