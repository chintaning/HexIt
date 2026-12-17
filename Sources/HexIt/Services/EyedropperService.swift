import AppKit
import HexItCore

@MainActor
final class EyedropperService {
    private let store: PaletteStore
    private let settings: HexItSettings
    private let toastManager: ToastManager

    private(set) var isSampling = false

    init(store: PaletteStore, settings: HexItSettings, toastManager: ToastManager) {
        self.store = store
        self.settings = settings
        self.toastManager = toastManager
    }

    func pickColor(targetBrandID: UUID? = nil, completion: (@MainActor () -> Void)? = nil) {
        guard !isSampling else { return }
        isSampling = true

        NSColorSampler().show { [weak self] pickedColor in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSampling = false

                if let pickedColor,
                   let normalizedHex = ColorConverter.hex(from: pickedColor) {
                    let formatted = ColorConverter.displayHex(
                        normalizedHex,
                        includeHashPrefix: self.settings.includeHashPrefix,
                        uppercase: self.settings.uppercaseHex
                    )
                    ClipboardService.copy(formatted)

                    if let targetBrandID {
                        self.store.addColor(hex: normalizedHex, toBrand: targetBrandID)
                    }
                    self.store.recordRecentPick(hex: normalizedHex)

                    if self.settings.toastBehavior != .off {
                        self.toastManager.show(
                            message: "Copied \(formatted)",
                            swatchHex: normalizedHex
                        )
                    }
                }

                completion?()
            }
        }
    }
}
