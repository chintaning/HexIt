import Foundation
import Observation

public enum ToastBehavior: String, CaseIterable, Codable, Sendable {
    case always = "Always"
    case eyedropperOnly = "Eyedropper Only"
    case off = "Off"
}

public enum MenuBarIconStyle: String, CaseIterable, Codable, Sendable {
    case purpleHash = "Purple #"
    case monochromeHash = "Adaptive Monochrome #"
    case eyedropper = "Eyedropper"
}

@MainActor
@Observable
public final class HexItSettings {
    private enum Keys {
        static let includeHashPrefix = "hexit.includeHashPrefix"
        static let uppercaseHex = "hexit.uppercaseHex"
        static let defaultCopyFormat = "hexit.defaultCopyFormat"
        static let showRecentPicks = "hexit.showRecentPicks"
        static let monitorClipboardHex = "hexit.monitorClipboardHex"
        static let toastBehavior = "hexit.toastBehavior"
        static let menuBarIconStyle = "hexit.menuBarIconStyle"
        static let isHotKeyEnabled = "hexit.isHotKeyEnabled"
        static let hotKey = "hexit.hotKey"
        static let isTrayHotKeyEnabled = "hexit.isTrayHotKeyEnabled"
        static let trayHotKey = "hexit.trayHotKey"
    }

    private let defaults: UserDefaults

    public var includeHashPrefix: Bool {
        didSet { defaults.set(includeHashPrefix, forKey: Keys.includeHashPrefix) }
    }

    public var uppercaseHex: Bool {
        didSet { defaults.set(uppercaseHex, forKey: Keys.uppercaseHex) }
    }

    public var defaultCopyFormat: ColorCopyFormat {
        didSet { defaults.set(defaultCopyFormat.rawValue, forKey: Keys.defaultCopyFormat) }
    }

    public var showRecentPicks: Bool {
        didSet { defaults.set(showRecentPicks, forKey: Keys.showRecentPicks) }
    }

    public var monitorClipboardHex: Bool {
        didSet {
            defaults.set(monitorClipboardHex, forKey: Keys.monitorClipboardHex)
            onClipboardMonitorChanged?()
        }
    }

    public var toastBehavior: ToastBehavior {
        didSet { defaults.set(toastBehavior.rawValue, forKey: Keys.toastBehavior) }
    }

    public var menuBarIconStyle: MenuBarIconStyle {
        didSet {
            defaults.set(menuBarIconStyle.rawValue, forKey: Keys.menuBarIconStyle)
            onMenuBarIconChanged?()
        }
    }

    public var isHotKeyEnabled: Bool {
        didSet {
            defaults.set(isHotKeyEnabled, forKey: Keys.isHotKeyEnabled)
            onHotKeyChanged?()
        }
    }

    public var hotKey: HotKeyCombo {
        didSet {
            if let data = try? JSONEncoder().encode(hotKey) {
                defaults.set(data, forKey: Keys.hotKey)
            }
            onHotKeyChanged?()
        }
    }

    public var isTrayHotKeyEnabled: Bool {
        didSet {
            defaults.set(isTrayHotKeyEnabled, forKey: Keys.isTrayHotKeyEnabled)
            onHotKeyChanged?()
        }
    }

    public var trayHotKey: HotKeyCombo {
        didSet {
            if let data = try? JSONEncoder().encode(trayHotKey) {
                defaults.set(data, forKey: Keys.trayHotKey)
            }
            onHotKeyChanged?()
        }
    }

    public var onHotKeyChanged: (() -> Void)?
    public var onClipboardMonitorChanged: (() -> Void)?
    public var onMenuBarIconChanged: (() -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if defaults.object(forKey: Keys.includeHashPrefix) != nil {
            self.includeHashPrefix = defaults.bool(forKey: Keys.includeHashPrefix)
        } else {
            self.includeHashPrefix = true
        }

        if defaults.object(forKey: Keys.uppercaseHex) != nil {
            self.uppercaseHex = defaults.bool(forKey: Keys.uppercaseHex)
        } else {
            self.uppercaseHex = true
        }

        if let rawFormat = defaults.string(forKey: Keys.defaultCopyFormat),
           let parsedFormat = ColorCopyFormat(rawValue: rawFormat) {
            self.defaultCopyFormat = parsedFormat
        } else {
            self.defaultCopyFormat = .hex
        }

        if defaults.object(forKey: Keys.showRecentPicks) != nil {
            self.showRecentPicks = defaults.bool(forKey: Keys.showRecentPicks)
        } else {
            self.showRecentPicks = true
        }

        if defaults.object(forKey: Keys.monitorClipboardHex) != nil {
            self.monitorClipboardHex = defaults.bool(forKey: Keys.monitorClipboardHex)
        } else {
            self.monitorClipboardHex = true
        }

        if let rawToast = defaults.string(forKey: Keys.toastBehavior),
           let parsedToast = ToastBehavior(rawValue: rawToast) {
            self.toastBehavior = parsedToast
        } else {
            self.toastBehavior = .always
        }

        if let rawIcon = defaults.string(forKey: Keys.menuBarIconStyle),
           let parsedIcon = MenuBarIconStyle(rawValue: rawIcon) {
            self.menuBarIconStyle = parsedIcon
        } else {
            self.menuBarIconStyle = .purpleHash
        }

        if defaults.object(forKey: Keys.isHotKeyEnabled) != nil {
            self.isHotKeyEnabled = defaults.bool(forKey: Keys.isHotKeyEnabled)
        } else {
            self.isHotKeyEnabled = true
        }

        if let data = defaults.data(forKey: Keys.hotKey),
           let decoded = try? JSONDecoder().decode(HotKeyCombo.self, from: data) {
            self.hotKey = decoded
        } else {
            self.hotKey = .defaultEyedropper
        }

        if defaults.object(forKey: Keys.isTrayHotKeyEnabled) != nil {
            self.isTrayHotKeyEnabled = defaults.bool(forKey: Keys.isTrayHotKeyEnabled)
        } else {
            self.isTrayHotKeyEnabled = true
        }

        if let data = defaults.data(forKey: Keys.trayHotKey),
           let decoded = try? JSONDecoder().decode(HotKeyCombo.self, from: data) {
            self.trayHotKey = decoded
        } else {
            self.trayHotKey = .defaultTrayToggle
        }
    }

    public func resetHotKeyToDefault() {
        hotKey = .defaultEyedropper
        isHotKeyEnabled = true
    }

    public func resetTrayHotKeyToDefault() {
        trayHotKey = .defaultTrayToggle
        isTrayHotKeyEnabled = true
    }
}
