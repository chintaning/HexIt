import AppKit
import HexItCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let store: PaletteStore
    @Bindable var settings: HexItSettings
    let hotKeyService: HotKeyService
    let updateService: UpdateService

    @ViewState private var launchAtLogin = LaunchAtLoginService.isEnabled
    @ViewState private var launchAtLoginError: String?
    @ViewState private var backupStatusMessage: String?

    var body: some View {
        Form {
            Section("Shortcuts") {
                Toggle("Enable eyedropper hotkey", isOn: $settings.isHotKeyEnabled)

                HStack {
                    Text("Eyedropper shortcut")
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

                if let error = hotKeyService.registrationErrors[.eyedropper] {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Toggle("Enable tray toggle hotkey", isOn: $settings.isTrayHotKeyEnabled)

                HStack {
                    Text("Open / close tray")
                    Spacer()
                    HotKeyRecorderControl(
                        combo: $settings.trayHotKey,
                        isEnabled: settings.isTrayHotKeyEnabled,
                        hotKeyService: hotKeyService
                    )
                    Button("Reset") {
                        settings.resetTrayHotKeyToDefault()
                    }
                    .controlSize(.small)
                    .disabled(
                        settings.isTrayHotKeyEnabled &&
                        settings.trayHotKey == .defaultTrayToggle
                    )
                }
                .opacity(settings.isTrayHotKeyEnabled ? 1.0 : 0.5)

                if let error = hotKeyService.registrationErrors[.toggleTray] {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Copy & Formatting") {
                Picker("Click swatch copies", selection: $settings.defaultCopyFormat) {
                    ForEach(ColorCopyFormat.allCases, id: \.self) { format in
                        Text(format.rawValue).tag(format)
                    }
                }

                Toggle("Include # prefix when copying hex", isOn: $settings.includeHashPrefix)
                Toggle("Uppercase hex letters (#3B82F6)", isOn: $settings.uppercaseHex)
                Toggle("Add copied hex codes to Recents", isOn: $settings.monitorClipboardHex)
            }

            Section("Appearance & Tray") {
                Picker("Menu bar icon", selection: $settings.menuBarIconStyle) {
                    ForEach(MenuBarIconStyle.allCases, id: \.self) { style in
                        Text(style.rawValue).tag(style)
                    }
                }

                Picker("Copy toast pill", selection: $settings.toastBehavior) {
                    ForEach(ToastBehavior.allCases, id: \.self) { behavior in
                        Text(behavior.rawValue).tag(behavior)
                    }
                }

                Toggle("Show Recent Picks strip", isOn: $settings.showRecentPicks)
            }

            Section("General & Backup") {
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
                    Text("Palettes Backup")
                    Spacer()
                    Button("Import…") {
                        importBackup()
                    }
                    .controlSize(.small)

                    Button("Export…") {
                        exportBackup()
                    }
                    .controlSize(.small)

                    Button("Reveal") {
                        let target = FileManager.default.fileExists(atPath: store.storageURL.path)
                            ? store.storageURL
                            : store.storageURL.deletingLastPathComponent()
                        NSWorkspace.shared.activateFileViewerSelecting([target])
                    }
                    .controlSize(.small)
                    .help("Reveal palettes.json in Finder")
                }

                if let backupStatusMessage {
                    Text(backupStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Updates") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Version \(updateService.currentVersionString)")
                            .font(.body)
                        Text("Checks GitHub Releases (chintaning/HexIt)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check for Updates") {
                        Task {
                            await updateService.checkForUpdates()
                        }
                    }
                    .controlSize(.small)
                    .disabled(updateService.isBusy)
                }

                updateStatusView
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 615)
        .onAppear {
            launchAtLogin = LaunchAtLoginService.isEnabled
        }
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "HexIt-palettes.json"
        panel.title = "Export HexIt Palettes"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try store.exportBackupData()
            try data.write(to: url, options: .atomic)
            backupStatusMessage = "Exported backup to \(url.lastPathComponent)."
        } catch {
            backupStatusMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Import HexIt Palettes"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let count = try store.importBackupData(data)
            backupStatusMessage = "Imported \(count) brand(s)."
        } catch {
            backupStatusMessage = "Import failed: invalid palettes JSON."
        }
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updateService.status {
        case .idle:
            EmptyView()

        case .checking:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Checking for updates…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        case .upToDate(let version):
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("You're up to date (v\(version)).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        case .available(let update):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("HexIt v\(update.version.description) is available")
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Button("Release Notes") {
                        NSWorkspace.shared.open(update.releasePageURL)
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }

                if !update.releaseNotes.isEmpty {
                    ScrollView {
                        Text(update.releaseNotes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 68)
                }

                HStack {
                    if update.assetSize > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(update.assetSize), countStyle: .file))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button("Install & Relaunch") {
                        Task {
                            await updateService.downloadAndInstall(update)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 4) {
                if let progress {
                    ProgressView(value: progress)
                    Text("Downloading update… \(Int((progress * 100).rounded()))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView()
                        .controlSize(.small)
                    Text("Downloading update…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

        case .installing:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Installing update and relaunching…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        case .failed(let message):
            HStack {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                Spacer()
                Button("Open Releases") {
                    NSWorkspace.shared.open(UpdateChecker.defaultReleasesPageURL)
                }
                .controlSize(.small)
            }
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
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }

            let modifiers = HotKeyModifiers(nsEventFlags: event.modifierFlags)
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
