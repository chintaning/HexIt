import AppKit
import Foundation

public enum ColorCopyFormat: String, CaseIterable, Codable, Sendable {
    case hex = "Hex"
    case rgb = "RGB"
    case hsl = "HSL"
    case swiftUI = "SwiftUI"
    case css = "CSS"
}

public enum BrandExportFormat: String, CaseIterable, Sendable {
    case css = "CSS Variables"
    case swiftUI = "SwiftUI Color Extension"
    case hexList = "Hex List"
}

public enum ColorConverter {
    /// Normalizes `#RGB`, `RGB`, `#RRGGBB`, or `RRGGBB` into `#RRGGBB` uppercase.
    public static func normalizeHex(_ input: String) -> String? {
        var raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("#") {
            raw.removeFirst()
        }
        guard raw.count == 3 || raw.count == 6 else {
            return nil
        }
        guard raw.allSatisfy({ $0.isHexDigit }) else {
            return nil
        }
        if raw.count == 3 {
            raw = raw.map { "\($0)\($0)" }.joined()
        }
        return "#" + raw.uppercased()
    }

    /// Strict hex parsing for background clipboard monitoring: accepts `#RGB`, `#RRGGBB`, or
    /// 6-digit `RRGGBB`, while ignoring unprefixed 3-character words/numbers like `ace` or `404`.
    public static func normalizeClipboardHex(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 7 else {
            return nil
        }
        if trimmed.hasPrefix("#") {
            return normalizeHex(trimmed)
        }
        guard trimmed.count == 6 else {
            return nil
        }
        return normalizeHex(trimmed)
    }

    /// Converts an `NSColor` to sRGB `#RRGGBB` for consistent hex codes on Display P3 screens.
    public static func hex(from nsColor: NSColor) -> String? {
        guard let srgb = nsColor.usingColorSpace(.sRGB) else {
            return nil
        }
        let r = Int((min(max(srgb.redComponent, 0), 1) * 255.0).rounded())
        let g = Int((min(max(srgb.greenComponent, 0), 1) * 255.0).rounded())
        let b = Int((min(max(srgb.blueComponent, 0), 1) * 255.0).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    public static func nsColor(fromHex hex: String) -> NSColor? {
        guard let (r, g, b) = rgbComponents(fromHex: hex) else {
            return nil
        }
        return NSColor(
            srgbRed: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: 1.0
        )
    }

    public static func rgbComponents(fromHex hex: String) -> (r: Int, g: Int, b: Int)? {
        guard let normalized = normalizeHex(hex) else { return nil }
        let digits = String(normalized.dropFirst())
        guard let value = UInt32(digits, radix: 16) else { return nil }
        let r = Int((value >> 16) & 0xFF)
        let g = Int((value >> 8) & 0xFF)
        let b = Int(value & 0xFF)
        return (r, g, b)
    }

    public static func hslComponents(fromHex hex: String) -> (h: Int, s: Int, l: Int)? {
        guard let (ri, gi, bi) = rgbComponents(fromHex: hex) else { return nil }
        let r = Double(ri) / 255.0
        let g = Double(gi) / 255.0
        let b = Double(bi) / 255.0

        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let delta = maxC - minC

        let l = (maxC + minC) / 2.0
        let s: Double
        if delta == 0 {
            s = 0
        } else {
            s = delta / (1.0 - abs(2.0 * l - 1.0))
        }

        var h: Double = 0
        if delta != 0 {
            if maxC == r {
                h = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
            } else if maxC == g {
                h = (b - r) / delta + 2.0
            } else {
                h = (r - g) / delta + 4.0
            }
            h *= 60.0
            if h < 0 { h += 360.0 }
        }

        return (
            h: Int(h.rounded()) % 360,
            s: Int((s * 100.0).rounded()),
            l: Int((l * 100.0).rounded())
        )
    }

    public static func isLightColor(hex: String) -> Bool {
        guard let (r, g, b) = rgbComponents(fromHex: hex) else { return false }
        let luminance = (0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)) / 255.0
        return luminance > 0.65
    }

    public static func displayHex(
        _ hex: String,
        includeHashPrefix: Bool,
        uppercase: Bool = true
    ) -> String {
        let normalized = normalizeHex(hex) ?? hex.uppercased()
        let cased = uppercase ? normalized.uppercased() : normalized.lowercased()
        if includeHashPrefix {
            return cased
        }
        return cased.hasPrefix("#") ? String(cased.dropFirst()) : cased
    }

    public static func formatted(
        _ hex: String,
        label: String? = nil,
        format: ColorCopyFormat,
        includeHashPrefix: Bool,
        uppercase: Bool = true
    ) -> String {
        let normalized = normalizeHex(hex) ?? hex.uppercased()
        let casedNormalized = uppercase ? normalized.uppercased() : normalized.lowercased()
        switch format {
        case .hex:
            return displayHex(normalized, includeHashPrefix: includeHashPrefix, uppercase: uppercase)

        case .rgb:
            guard let (r, g, b) = rgbComponents(fromHex: normalized) else { return casedNormalized }
            return "rgb(\(r), \(g), \(b))"

        case .hsl:
            guard let (h, s, l) = hslComponents(fromHex: normalized) else { return casedNormalized }
            return "hsl(\(h), \(s)%, \(l)%)"

        case .swiftUI:
            guard let (r, g, b) = rgbComponents(fromHex: normalized) else { return casedNormalized }
            return String(
                format: "Color(red: %.3f, green: %.3f, blue: %.3f)",
                Double(r) / 255.0,
                Double(g) / 255.0,
                Double(b) / 255.0
            )

        case .css:
            let slug = cssSlug(from: label) ?? "color"
            return "--\(slug): \(casedNormalized);"
        }
    }

    public static func formattedFont(_ font: BrandFont, format: FontCopyFormat) -> String {
        switch format {
        case .name:
            return font.familyName
        case .css:
            let fallback = cssFontFallback(for: font.familyName)
            return "font-family: '\(font.familyName)', \(fallback);"
        case .swiftUI:
            return "Font.custom(\"\(font.familyName)\", size: 16)"
        }
    }

    public static func exportBrand(
        _ brand: BrandPalette,
        format: BrandExportFormat,
        includeHashPrefix: Bool,
        uppercase: Bool = true
    ) -> String {
        let brandSlug = cssSlug(from: brand.name) ?? "brand"
        switch format {
        case .css:
            var lines = brand.colors.enumerated().map { index, swatch in
                let token = cssSlug(from: swatch.label) ?? "\(brandSlug)-\(index + 1)"
                let hexValue = displayHex(swatch.hex, includeHashPrefix: true, uppercase: uppercase)
                return "  --\(token): \(hexValue);"
            }
            lines += brand.fonts.enumerated().map { index, font in
                let token = cssSlug(from: font.role).map { "font-\($0)" } ?? "font-\(index + 1)"
                let fallback = cssFontFallback(for: font.familyName)
                return "  --\(token): '\(font.familyName)', \(fallback);"
            }
            return ":root {\n\(lines.joined(separator: "\n"))\n}"

        case .swiftUI:
            let typeName = swiftIdentifier(from: brand.name, capitalizeFirst: true) ?? "BrandColors"
            var lines = brand.colors.enumerated().map { index, swatch in
                let prop = swiftIdentifier(from: swatch.label, capitalizeFirst: false) ?? "color\(index + 1)"
                let expr = formatted(swatch.hex, format: .swiftUI, includeHashPrefix: true)
                return "    static let \(prop) = \(expr)"
            }
            lines += brand.fonts.enumerated().map { index, font in
                let prop = swiftIdentifier(from: font.role, capitalizeFirst: false)
                    .map { "\($0)Font" } ?? "font\(index + 1)"
                return "    static func \(prop)(size: CGFloat = 16) -> Font { .custom(\"\(font.familyName)\", size: size) }"
            }
            return "enum \(typeName) {\n\(lines.joined(separator: "\n"))\n}"

        case .hexList:
            var lines = brand.colors.map { swatch in
                let hexValue = displayHex(swatch.hex, includeHashPrefix: includeHashPrefix, uppercase: uppercase)
                if let label = swatch.label, !label.isEmpty {
                    return "\(label): \(hexValue)"
                }
                return hexValue
            }
            lines += brand.fonts.map { font in
                if let role = font.role, !role.isEmpty {
                    return "\(role): \(font.familyName)"
                }
                return font.familyName
            }
            return lines.joined(separator: "\n")
        }
    }

    private static func cssFontFallback(for familyName: String) -> String {
        let lower = familyName.lowercased()
        if lower.contains("mono") || lower.contains("code") || lower.contains("courier") {
            return "monospace"
        }
        if lower.contains("serif") && !lower.contains("sans") {
            return "serif"
        }
        return "sans-serif"
    }

    private static func cssSlug(from text: String?) -> String? {
        guard let text else { return nil }
        let lowered = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowered.isEmpty else { return nil }
        let mapped = lowered.map { ch -> Character in
            (ch.isLetter || ch.isNumber) ? ch : "-"
        }
        let collapsed = String(mapped)
            .split(separator: "-")
            .joined(separator: "-")
        return collapsed.isEmpty ? nil : collapsed
    }

    private static func swiftIdentifier(from text: String?, capitalizeFirst: Bool) -> String? {
        guard let text else { return nil }
        let words = text
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }

        var result = words.enumerated().map { index, word in
            let lower = word.lowercased()
            if index == 0 && !capitalizeFirst {
                return lower
            }
            return lower.prefix(1).uppercased() + lower.dropFirst()
        }.joined()

        if let first = result.first, first.isNumber {
            result = "_" + result
        }
        return result
    }
}
