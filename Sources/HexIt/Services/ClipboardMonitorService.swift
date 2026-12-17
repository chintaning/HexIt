import AppKit
import HexItCore

@MainActor
final class ClipboardMonitorService {
    private let store: PaletteStore
    private let settings: HexItSettings

    private var timer: Timer?
    private var lastObservedChangeCount: Int

    init(store: PaletteStore, settings: HexItSettings) {
        self.store = store
        self.settings = settings
        self.lastObservedChangeCount = NSPasteboard.general.changeCount
    }

    func syncMonitoringState() {
        if settings.monitorClipboardHex {
            start()
        } else {
            stop()
        }
    }

    func checkNow() {
        guard settings.monitorClipboardHex else { return }
        let pasteboard = NSPasteboard.general
        let currentCount = pasteboard.changeCount
        guard currentCount != lastObservedChangeCount else { return }
        lastObservedChangeCount = currentCount

        // Skip re-parsing HexIt's own clipboard writes (e.g. CSS/SwiftUI snippets).
        if currentCount == ClipboardService.lastInternalChangeCount {
            return
        }

        if #available(macOS 15.4, *) {
            if pasteboard.accessBehavior == .alwaysDeny {
                return
            }
        }

        guard let raw = pasteboard.string(forType: .string),
              let normalized = ColorConverter.normalizeClipboardHex(raw) else {
            return
        }

        store.recordRecentPick(hex: normalized)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func start() {
        guard timer == nil else { return }
        lastObservedChangeCount = NSPasteboard.general.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkNow()
            }
        }
    }
}
