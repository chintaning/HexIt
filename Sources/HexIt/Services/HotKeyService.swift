import Carbon.HIToolbox
import Foundation
import HexItCore
import Observation

@MainActor
@Observable
final class HotKeyService {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var isSuspended = false
    private var currentCombo: HotKeyCombo = .defaultEyedropper
    private var currentEnabled: Bool = true

    private let hotKeyID = EventHotKeyID(signature: 0x48584954, id: 1) // 'HXIT'
    var onTrigger: (() -> Void)?
    private(set) var registrationError: String?

    init() {
        installEventHandlerIfNeeded()
    }

    func update(combo: HotKeyCombo, enabled: Bool) {
        currentCombo = combo
        currentEnabled = enabled
        applyRegistration()
    }

    func suspendForRecording() {
        isSuspended = true
        unregisterCurrentHotKey()
    }

    func resumeAfterRecording() {
        isSuspended = false
        applyRegistration()
    }

    func tearDown() {
        unregisterCurrentHotKey()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func applyRegistration() {
        unregisterCurrentHotKey()
        registrationError = nil

        guard currentEnabled, !isSuspended else { return }

        var ref: EventHotKeyRef?
        let carbonModifiers = Self.carbonModifierFlags(from: currentCombo.modifiers)
        let status = RegisterEventHotKey(
            currentCombo.keyCode,
            carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )

        if status == noErr, let ref {
            hotKeyRef = ref
        } else {
            registrationError = "Could not register shortcut \(currentCombo.displayString) (error \(status)). It may be used by another app."
        }
    }

    private func unregisterCurrentHotKey() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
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
                if pressedID.signature == service.hotKeyID.signature &&
                    pressedID.id == service.hotKeyID.id {
                    service.onTrigger?()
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
