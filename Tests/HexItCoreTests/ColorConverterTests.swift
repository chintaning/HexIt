import AppKit
import Foundation
import Testing
@testable import HexItCore

@Suite("ColorConverter")
struct ColorConverterTests {
    @Test("Normalizes 3-digit and 6-digit hex inputs")
    func normalizeHexVariants() {
        #expect(ColorConverter.normalizeHex("#3b82f6") == "#3B82F6")
        #expect(ColorConverter.normalizeHex("3b82f6") == "#3B82F6")
        #expect(ColorConverter.normalizeHex("  #f0a \n") == "#FF00AA")
        #expect(ColorConverter.normalizeHex("abc") == "#AABBCC")
        #expect(ColorConverter.normalizeHex("") == nil)
        #expect(ColorConverter.normalizeHex("#12345") == nil)
        #expect(ColorConverter.normalizeHex("#GGGGGG") == nil)
    }

    @Test("Parses strict clipboard hex without false-positive 3-letter words")
    func normalizeClipboardHex() {
        #expect(ColorConverter.normalizeClipboardHex("#3b82f6") == "#3B82F6")
        #expect(ColorConverter.normalizeClipboardHex("3b82f6") == "#3B82F6")
        #expect(ColorConverter.normalizeClipboardHex(" #f0a ") == "#FF00AA")
        #expect(ColorConverter.normalizeClipboardHex("bad") == nil)
        #expect(ColorConverter.normalizeClipboardHex("404") == nil)
        #expect(ColorConverter.normalizeClipboardHex("hello world") == nil)
    }

    @Test("Converts Display P3 NSColor accurately to sRGB hex")
    func convertsDisplayP3ToSRGB() {
        let pureRedSRGB = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        #expect(ColorConverter.hex(from: pureRedSRGB) == "#FF0000")

        let brandBlue = NSColor(srgbRed: 59.0 / 255.0, green: 130.0 / 255.0, blue: 246.0 / 255.0, alpha: 1)
        #expect(ColorConverter.hex(from: brandBlue) == "#3B82F6")

        #expect(ColorConverter.hex(from: NSColor.white) == "#FFFFFF")
        #expect(ColorConverter.hex(from: NSColor.black) == "#000000")
    }

    @Test("Formats Hex, RGB, HSL, SwiftUI, and CSS outputs")
    func formatsOutputs() {
        #expect(ColorConverter.formatted("#3B82F6", format: .hex, includeHashPrefix: true) == "#3B82F6")
        #expect(ColorConverter.formatted("#3B82F6", format: .hex, includeHashPrefix: true, uppercase: false) == "#3b82f6")
        #expect(ColorConverter.formatted("#3B82F6", format: .hex, includeHashPrefix: false) == "3B82F6")
        #expect(ColorConverter.formatted("#3B82F6", format: .hex, includeHashPrefix: false, uppercase: false) == "3b82f6")
        #expect(ColorConverter.formatted("#3B82F6", format: .rgb, includeHashPrefix: true) == "rgb(59, 130, 246)")
        #expect(ColorConverter.formatted("#3B82F6", format: .hsl, includeHashPrefix: true) == "hsl(217, 91%, 60%)")
        #expect(
            ColorConverter.formatted("#3B82F6", format: .swiftUI, includeHashPrefix: true)
                == "Color(red: 0.231, green: 0.510, blue: 0.965)"
        )
        #expect(
            ColorConverter.formatted("#3B82F6", label: "Brand Primary", format: .css, includeHashPrefix: true)
                == "--brand-primary: #3B82F6;"
        )
    }

    @Test("Exports brand palette as CSS, SwiftUI, and Hex List")
    func exportsBrand() {
        let brand = BrandPalette(
            name: "Acme UI",
            colors: [
                SwatchColor(hex: "#3B82F6", label: "Primary"),
                SwatchColor(hex: "#10B981")
            ]
        )

        let css = ColorConverter.exportBrand(brand, format: .css, includeHashPrefix: true)
        #expect(css.contains(":root {"))
        #expect(css.contains("--primary: #3B82F6;"))
        #expect(css.contains("--acme-ui-2: #10B981;"))

        let swiftUI = ColorConverter.exportBrand(brand, format: .swiftUI, includeHashPrefix: true)
        #expect(swiftUI.contains("enum AcmeUi {"))
        #expect(swiftUI.contains("static let primary = Color(red: 0.231, green: 0.510, blue: 0.965)"))
        #expect(swiftUI.contains("static let color2 = Color(red: 0.063, green: 0.725, blue: 0.506)"))

        let hexList = ColorConverter.exportBrand(brand, format: .hexList, includeHashPrefix: false)
        #expect(hexList == "Primary: 3B82F6\n10B981")
    }

    @Test("Formats and exports brand fonts")
    func formatsAndExportsFonts() {
        let font = BrandFont(familyName: "Inter", role: "Body")
        #expect(ColorConverter.formattedFont(font, format: .name) == "Inter")
        #expect(ColorConverter.formattedFont(font, format: .css) == "font-family: 'Inter', sans-serif;")
        #expect(ColorConverter.formattedFont(font, format: .swiftUI) == "Font.custom(\"Inter\", size: 16)")

        let mono = BrandFont(familyName: "JetBrains Mono", role: "Code")
        #expect(ColorConverter.formattedFont(mono, format: .css) == "font-family: 'JetBrains Mono', monospace;")

        let brand = BrandPalette(
            name: "Studio",
            colors: [SwatchColor(hex: "#3B82F6", label: "Primary")],
            fonts: [font, mono]
        )
        let css = ColorConverter.exportBrand(brand, format: .css, includeHashPrefix: true)
        #expect(css.contains("--primary: #3B82F6;"))
        #expect(css.contains("--font-body: 'Inter', sans-serif;"))
        #expect(css.contains("--font-code: 'JetBrains Mono', monospace;"))
    }

    @Test("Detects light vs dark colors for contrast checkmarks")
    func luminanceCheck() {
        #expect(ColorConverter.isLightColor(hex: "#FFFFFF") == true)
        #expect(ColorConverter.isLightColor(hex: "#FACC15") == true)
        #expect(ColorConverter.isLightColor(hex: "#000000") == false)
        #expect(ColorConverter.isLightColor(hex: "#1E293B") == false)
    }
}
