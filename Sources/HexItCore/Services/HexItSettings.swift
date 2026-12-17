import Foundation
import Observation

@MainActor
@Observable
public final class HexItSettings {
    private enum Keys {
        static let includeHashPrefix = "hexit.includeHashPrefix"
        static let showRecentPicks = "hexit.showRecentPicks"
        static let isHotKeyEnabled = "hexit.isHotKeyEnabled"
        static let hotKey = "hexit.hotKey"
        static let monitorClipboardHex = "hexit.monitorClipboardHex"
    }

    private let defaults: UserDefaults

    public var includeHashPrefix: Bool {
        didSet { defaults.set(includeHashPrefix, forKey: Keys.includeHashPrefix) }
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

    public var onHotKeyChanged: (() -> Void)?
    public var onClipboardMonitorChanged: (() -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if defaults.object(forKey: Keys.includeHashPrefix) != nil {
            self.includeHashPrefix = defaults.bool(forKey: Keys.includeHashPrefix)
        } else {
            self.includeHashPrefix = true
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
    }

    public func resetHotKeyToDefault() {
        hotKey = .defaultEyedropper
        isHotKeyEnabled = true
    }
}
