import AppKit
import HexItCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var squirclePanel: SquirclePanel!
    private var settingsWindowController: SettingsWindowController!

    private var store: PaletteStore!
    private var settings: HexItSettings!
    private var toastManager: ToastManager!
    private var eyedropperService: EyedropperService!
    private var hotKeyService: HotKeyService!
    private var clipboardMonitorService: ClipboardMonitorService!

    private var globalMouseMonitor: Any?
    private var isInternalOverlayActive = false

    private let squircleSize = NSSize(width: 276, height: 396)
    private let panelPadding: CGFloat = 18
    private var panelSize: NSSize {
        NSSize(
            width: squircleSize.width + panelPadding * 2,
            height: squircleSize.height + panelPadding * 2
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()

        store = PaletteStore()
        settings = HexItSettings()
        toastManager = ToastManager()
        eyedropperService = EyedropperService(
            store: store,
            settings: settings,
            toastManager: toastManager
        )
        hotKeyService = HotKeyService()
        hotKeyService.onTrigger = { [weak self] in
            self?.triggerGlobalEyedropper()
        }
        settings.onHotKeyChanged = { [weak self] in
            self?.syncHotKeyRegistration()
        }
        syncHotKeyRegistration()

        clipboardMonitorService = ClipboardMonitorService(store: store, settings: settings)
        settings.onClipboardMonitorChanged = { [weak self] in
            self?.clipboardMonitorService.syncMonitoringState()
        }
        clipboardMonitorService.syncMonitoringState()

        setupStatusItem()
        setupSquirclePanel()
        settingsWindowController = SettingsWindowController(
            store: store,
            settings: settings,
            hotKeyService: hotKeyService
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyService?.tearDown()
        clipboardMonitorService?.stop()
        stopOutsideClickMonitor()
    }

    // MARK: - Setup

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }

        let icon = makeMenuBarHashIcon()
        icon.isTemplate = true
        button.image = icon

        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func makeMenuBarHashIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.labelColor.setStroke()

            let path = NSBezierPath()
            path.lineWidth = 1.65
            path.lineCapStyle = .round

            let cx: CGFloat = 9.0
            let cy: CGFloat = 9.0
            let slant: CGFloat = 1.15
            let vx: CGFloat = 2.75
            let hy: CGFloat = 2.55
            let vHalfH: CGFloat = 5.4
            let hHalfW: CGFloat = 5.5

            // Slanted vertical strokes
            path.move(to: NSPoint(x: cx - vx - slant, y: cy - vHalfH))
            path.line(to: NSPoint(x: cx - vx + slant, y: cy + vHalfH))

            path.move(to: NSPoint(x: cx + vx - slant, y: cy - vHalfH))
            path.line(to: NSPoint(x: cx + vx + slant, y: cy + vHalfH))

            // Horizontal strokes
            path.move(to: NSPoint(x: cx - hHalfW + 0.35, y: cy + hy))
            path.line(to: NSPoint(x: cx + hHalfW + 0.35, y: cy + hy))

            path.move(to: NSPoint(x: cx - hHalfW - 0.35, y: cy - hy))
            path.line(to: NSPoint(x: cx + hHalfW - 0.35, y: cy - hy))

            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    private func setupSquirclePanel() {
        let rect = NSRect(origin: .zero, size: panelSize)
        squirclePanel = SquirclePanel(contentRect: rect)
        squirclePanel.onEscape = { [weak self] in
            self?.closePanel()
        }

        let rootView = HexItPanelView(
            store: store,
            settings: settings,
            onPickColorForPanel: { [weak self] brandID in
                self?.pickColorFromPanel(targetBrandID: brandID)
            },
            onCopyFeedback: { [weak self] message, hex in
                self?.toastManager.show(message: message, swatchHex: hex)
            },
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onQuit: {
                NSApp.terminate(nil)
            },
            onPopoverStateChanged: { [weak self] isActive in
                self?.isInternalOverlayActive = isActive
            }
        )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.layer?.masksToBounds = false
        squirclePanel.contentView = hostingView
    }

    // MARK: - Actions

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showStatusItemContextMenu()
            return
        }

        togglePanel()
    }

    private func showStatusItemContextMenu() {
        let menu = NSMenu()

        let pickItem = NSMenuItem(
            title: "Pick Color",
            action: #selector(menuPickColor),
            keyEquivalent: ""
        )
        pickItem.target = self
        if settings.isHotKeyEnabled {
            pickItem.title = "Pick Color (\(settings.hotKey.displayString))"
        }
        menu.addItem(pickItem)

        let toggleItem = NSMenuItem(
            title: squirclePanel.isVisible ? "Hide HexIt" : "Open HexIt",
            action: #selector(menuTogglePanel),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(menuOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit HexIt",
            action: #selector(menuQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuPickColor() {
        triggerGlobalEyedropper()
    }

    @objc private func menuTogglePanel() {
        togglePanel()
    }

    @objc private func menuOpenSettings() {
        openSettings()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    // MARK: - Panel Lifecycle

    private func togglePanel() {
        if squirclePanel.isVisible {
            closePanel()
        } else {
            openPanel()
        }
    }

    private func openPanel() {
        clipboardMonitorService.checkNow()
        positionPanelBelowStatusItem()
        squirclePanel.alphaValue = 1
        squirclePanel.makeKeyAndOrderFront(nil)
        startOutsideClickMonitor()
    }

    private func closePanel() {
        stopOutsideClickMonitor()
        squirclePanel.orderOut(nil)
    }

    private func statusItemScreenRect() -> NSRect? {
        guard let button = statusItem.button,
              let buttonWindow = button.window else {
            return nil
        }
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        return buttonWindow.convertToScreen(buttonRectInWindow)
    }

    private func positionPanelBelowStatusItem() {
        guard let buttonScreenRect = statusItemScreenRect() else {
            return
        }

        let targetScreen = NSScreen.screens.first(where: { $0.frame.intersects(buttonScreenRect) })
            ?? NSScreen.main

        var squircleX = buttonScreenRect.midX - squircleSize.width / 2
        var squircleY = buttonScreenRect.minY - squircleSize.height - 6

        if let visible = targetScreen?.visibleFrame {
            squircleX = min(max(squircleX, visible.minX + 8), visible.maxX - squircleSize.width - 8)
            squircleY = max(squircleY, visible.minY + 8)
        }

        let panelOrigin = NSPoint(
            x: squircleX - panelPadding,
            y: squircleY - panelPadding
        )
        squirclePanel.setFrame(
            NSRect(origin: panelOrigin, size: panelSize),
            display: true
        )
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.squirclePanel.isVisible,
                      !self.eyedropperService.isSampling,
                      !self.isInternalOverlayActive else {
                    return
                }
                let clickPoint = NSEvent.mouseLocation
                // Let the status bar button's click handler toggle the panel closed cleanly
                // instead of closing on mouse-down and reopening on mouse-up.
                if let statusRect = self.statusItemScreenRect(), statusRect.contains(clickPoint) {
                    return
                }
                let visibleSquircleFrame = self.squirclePanel.frame.insetBy(
                    dx: self.panelPadding,
                    dy: self.panelPadding
                )
                if !visibleSquircleFrame.contains(clickPoint) {
                    self.closePanel()
                }
            }
        }
    }

    private func stopOutsideClickMonitor() {
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
    }

    // MARK: - Eyedropper & Settings

    private func triggerGlobalEyedropper() {
        let wasPanelVisible = squirclePanel.isVisible
        if wasPanelVisible {
            closePanel()
        }
        eyedropperService.pickColor(targetBrandID: nil) { [weak self] in
            if wasPanelVisible {
                self?.openPanel()
            }
        }
    }

    private func pickColorFromPanel(targetBrandID: UUID?) {
        closePanel()
        eyedropperService.pickColor(targetBrandID: targetBrandID) { [weak self] in
            self?.openPanel()
        }
    }

    private func openSettings() {
        closePanel()
        settingsWindowController.showSettings()
    }

    private func syncHotKeyRegistration() {
        hotKeyService.update(
            combo: settings.hotKey,
            enabled: settings.isHotKeyEnabled
        )
    }
}
