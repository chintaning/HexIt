import AppKit
import HexItCore
import SwiftUI

struct SettingsView: View {
    let store: PaletteStore
    @Bindable var settings: HexItSettings
    let hotKeyService: HotKeyService

    @ViewState private var launchAtLogin = LaunchAtLoginService.isEnabled
    @ViewState private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section("Eyedropper Hotkey") {
                Toggle("Enable global eyedropper hotkey", isOn: $settings.isHotKeyEnabled)

                HStack {
                    Text("Shortcut")
                    Spacer()
                    HotKeyRecorderControl(
                        combo: $settings.hotKey,
                        isEnabled: settings.isHotKeyEnabled,
                        hotKeyService: hotKeyService
                    )
                    Button("Reset") {
                        settings.resetHotKeyToDefault()
                    }
                    .controlSize(.small)
                    .disabled(
                        settings.isHotKeyEnabled &&
                        settings.hotKey == .defaultEyedropper
                    )
                }
                .opacity(settings.isHotKeyEnabled ? 1.0 : 0.5)

                if let error = hotKeyService.registrationError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Swatches & Layout") {
                Toggle("Include # prefix when copying hex", isOn: $settings.includeHashPrefix)
                Toggle("Show Recent Picks strip", isOn: $settings.showRecentPicks)
                Toggle("Add copied hex codes to Recents", isOn: $settings.monitorClipboardHex)
            }

            Section("General") {
                Toggle("Launch HexIt at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        launchAtLoginError = nil
                        do {
                            try LaunchAtLoginService.setEnabled(newValue)
                        } catch {
                            launchAtLogin = LaunchAtLoginService.isEnabled
                            launchAtLoginError = "Run HexIt.app from Applications or a signed bundle to manage Launch at Login."
                        }
                    }

                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Text("Palettes File")
                    Spacer()
                    Button("Reveal in Finder") {
                        let target = FileManager.default.fileExists(atPath: store.storageURL.path)
                            ? store.storageURL
                            : store.storageURL.deletingLastPathComponent()
                        NSWorkspace.shared.activateFileViewerSelecting([target])
                    }
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 400, height: 345)
        .onAppear {
            launchAtLogin = LaunchAtLoginService.isEnabled
        }
    }
}

private struct HotKeyRecorderControl: View {
    @Binding var combo: HotKeyCombo
    let isEnabled: Bool
    let hotKeyService: HotKeyService

    @ViewState private var isRecording = false
    @ViewState private var keyMonitor: Any?

    var body: some View {
        Button {
            if isRecording {
                stopRecording()
            } else {
                startRecording()
            }
        } label: {
            Text(isRecording ? "Type shortcut…" : combo.displayString)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .frame(minWidth: 96)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
        }
        .buttonStyle(.bordered)
        .tint(isRecording ? .accentColor : nil)
        .disabled(!isEnabled)
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        isRecording = true
        hotKeyService.suspendForRecording()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Esc cancels recording
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }

            let modifiers = HotKeyModifiers(nsEventFlags: event.modifierFlags)
            // Require at least one modifier key (Cmd, Option, Control, or Shift) so plain typing isn't bound
            guard !modifiers.isEmpty else {
                NSSound.beep()
                return nil
            }

            combo = HotKeyCombo(keyCode: UInt32(event.keyCode), modifiers: modifiers)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if isRecording {
            isRecording = false
            hotKeyService.resumeAfterRecording()
        }
    }
}

private extension HotKeyModifiers {
    init(nsEventFlags: NSEvent.ModifierFlags) {
        var result: HotKeyModifiers = []
        if nsEventFlags.contains(.command) { result.insert(.command) }
        if nsEventFlags.contains(.shift)   { result.insert(.shift) }
        if nsEventFlags.contains(.option)  { result.insert(.option) }
        if nsEventFlags.contains(.control) { result.insert(.control) }
        self = result
    }
}
