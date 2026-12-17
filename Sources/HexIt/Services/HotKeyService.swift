import Carbon.HIToolbox
import Foundation
import HexItCore
import Observation

enum HotKeyAction: UInt32, CaseIterable, Hashable {
    case eyedropper = 1
    case toggleTray = 2
}

@MainActor
@Observable
final class HotKeyService {
    private var hotKeyRefs: [HotKeyAction: EventHotKeyRef] = [:]
    private var eventHandlerRef: EventHandlerRef?
    private var isSuspended = false

    private var desiredConfigs: [HotKeyAction: (combo: HotKeyCombo, enabled: Bool)] = [
        .eyedropper: (.defaultEyedropper, true),
        .toggleTray: (.defaultTrayToggle, true)
    ]

    private let signature: OSType = 0x48584954 // 'HXIT'
    var onTrigger: ((HotKeyAction) -> Void)?
    private(set) var registrationErrors: [HotKeyAction: String] = [:]

    init() {
        installEventHandlerIfNeeded()
    }

    func update(
        eyedropperCombo: HotKeyCombo,
        eyedropperEnabled: Bool,
        trayCombo: HotKeyCombo,
        trayEnabled: Bool
    ) {
        desiredConfigs[.eyedropper] = (eyedropperCombo, eyedropperEnabled)
        desiredConfigs[.toggleTray] = (trayCombo, trayEnabled)
        applyRegistrations()
    }

    func suspendForRecording() {
        isSuspended = true
        unregisterAll()
    }

    func resumeAfterRecording() {
        isSuspended = false
        applyRegistrations()
    }

    func tearDown() {
        unregisterAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func applyRegistrations() {
        unregisterAll()
        registrationErrors.removeAll()

        guard !isSuspended else { return }

        for action in HotKeyAction.allCases {
            guard let config = desiredConfigs[action], config.enabled else { continue }

            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: signature, id: action.rawValue)
            let carbonModifiers = Self.carbonModifierFlags(from: config.combo.modifiers)
            let status = RegisterEventHotKey(
                config.combo.keyCode,
                carbonModifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )

            if status == noErr, let ref {
                hotKeyRefs[action] = ref
            } else {
                registrationErrors[action] = "Could not register \(config.combo.displayString) (error \(status)). It may conflict with another shortcut."
            }
        }
    }

    private func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, eventRef, userData -> OSStatus in
            guard let userData, let eventRef else {
                return OSStatus(eventNotHandledErr)
            }

            var pressedID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &pressedID
            )
            guard status == noErr else { return status }

            let service = Unmanaged<HotKeyService>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated {
                if pressedID.signature == service.signature,
                   let action = HotKeyAction(rawValue: pressedID.id) {
                    service.onTrigger?(action)
                }
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
    }

    private static func carbonModifierFlags(from modifiers: HotKeyModifiers) -> UInt32 {
        var flags: UInt32 = 0
        if modifiers.contains(.command) { flags |= UInt32(cmdKey) }
        if modifiers.contains(.shift)   { flags |= UInt32(shiftKey) }
        if modifiers.contains(.option)  { flags |= UInt32(optionKey) }
        if modifiers.contains(.control) { flags |= UInt32(controlKey) }
        return flags
    }
}
