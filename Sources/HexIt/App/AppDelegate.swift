import AppKit
import HexItCore
import Observation
import SwiftUI

@MainActor
@Observable
final class PanelAnchorState {
    var arrowCenterX: CGFloat?
}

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
    private var updateService: UpdateService!

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var isInternalOverlayActive = false
    private let panelAnchorState = PanelAnchorState()

    private let squircleSize = NSSize(width: 276, height: 405)
    private let panelPadding: CGFloat = 44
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
        hotKeyService.onTrigger = { [weak self] action in
            switch action {
            case .eyedropper:
                self?.triggerGlobalEyedropper()
            case .toggleTray:
                self?.togglePanel()
            }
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

        settings.onMenuBarIconChanged = { [weak self] in
            self?.applyStatusItemIcon()
        }

        updateService = UpdateService()

        setupStatusItem()
        setupSquirclePanel()
        settingsWindowController = SettingsWindowController(
            store: store,
            settings: settings,
            hotKeyService: hotKeyService,
            updateService: updateService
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

        applyStatusItemIcon()

        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func applyStatusItemIcon() {
        guard let button = statusItem?.button else { return }
        switch settings.menuBarIconStyle {
        case .purpleHash:
            button.image = makeMenuBarHashIcon(
                color: NSColor(srgbRed: 0.545, green: 0.361, blue: 0.965, alpha: 1.0),
                isTemplate: false
            )
        case .monochromeHash:
            button.image = makeMenuBarHashIcon(color: .labelColor, isTemplate: true)
        case .eyedropper:
            if let image = NSImage(systemSymbolName: "eyedropper.halffull", accessibilityDescription: "HexIt")
                ?? NSImage(systemSymbolName: "eyedropper", accessibilityDescription: "HexIt") {
                image.isTemplate = true
                button.image = image
            }
        }
    }

    private func makeMenuBarHashIcon(color: NSColor, isTemplate: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            color.setStroke()
            color.setFill()

            let path = NSBezierPath()
            path.lineWidth = 1.45
            path.lineCapStyle = .round

            let cx: CGFloat = 9.0
            let cy: CGFloat = 9.0
            let dxPerDy: CGFloat = 0.24
            let vx: CGFloat = 4.25
            let hy: CGFloat = 4.15
            let vHalfH: CGFloat = 6.55
            let hHalfW: CGFloat = 6.65

            let vShift = dxPerDy * vHalfH
            let hShift = dxPerDy * hy

            // Wide-spaced slanted vertical strokes
            path.move(to: NSPoint(x: cx - vx - vShift, y: cy - vHalfH))
            path.line(to: NSPoint(x: cx - vx + vShift, y: cy + vHalfH))

            path.move(to: NSPoint(x: cx + vx - vShift, y: cy - vHalfH))
            path.line(to: NSPoint(x: cx + vx + vShift, y: cy + vHalfH))

            // Wide-spaced horizontal strokes
            path.move(to: NSPoint(x: cx - hHalfW + hShift, y: cy + hy))
            path.line(to: NSPoint(x: cx + hHalfW + hShift, y: cy + hy))

            path.move(to: NSPoint(x: cx - hHalfW - hShift, y: cy - hy))
            path.line(to: NSPoint(x: cx + hHalfW - hShift, y: cy - hy))

            path.stroke()

            // Inner skewed rounded square matching the app icon's center jewel
            if let cgCtx = NSGraphicsContext.current?.cgContext {
                let halfW: CGFloat = 4.35 / 2.0
                let halfH: CGFloat = 4.20 / 2.0
                let topShift = dxPerDy * halfH
                let cornerR: CGFloat = 0.95

                let topLeft = CGPoint(x: cx - halfW + topShift, y: cy + halfH)
                let topRight = CGPoint(x: cx + halfW + topShift, y: cy + halfH)
                let botRight = CGPoint(x: cx + halfW - topShift, y: cy - halfH)
                let botLeft = CGPoint(x: cx - halfW - topShift, y: cy - halfH)

                let jewelPath = CGMutablePath()
                jewelPath.move(to: CGPoint(x: (topLeft.x + topRight.x) / 2.0, y: topLeft.y))
                jewelPath.addArc(tangent1End: topRight, tangent2End: botRight, radius: cornerR)
                jewelPath.addArc(tangent1End: botRight, tangent2End: botLeft, radius: cornerR)
                jewelPath.addArc(tangent1End: botLeft, tangent2End: topLeft, radius: cornerR)
                jewelPath.addArc(tangent1End: topLeft, tangent2End: topRight, radius: cornerR)
                jewelPath.closeSubpath()

                cgCtx.addPath(jewelPath)
                cgCtx.fillPath()
            }

            return true
        }
        image.isTemplate = isTemplate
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
            anchorState: panelAnchorState,
            onPickColorForPanel: { [weak self] brandID in
                self?.pickColorFromPanel(targetBrandID: brandID)
            },
            onCopyFeedback: { [weak self] message, hex in
                guard let self, self.settings.toastBehavior == .always else { return }
                self.toastManager.show(message: message, swatchHex: hex)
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
        if settings.isTrayHotKeyEnabled {
            let base = squirclePanel.isVisible ? "Hide HexIt" : "Open HexIt"
            toggleItem.title = "\(base) (\(settings.trayHotKey.displayString))"
        }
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
        var squircleY = buttonScreenRect.minY - squircleSize.height - 4

        if let visible = targetScreen?.visibleFrame {
            squircleX = min(max(squircleX, visible.minX + 8), visible.maxX - squircleSize.width - 8)
            squircleY = max(squircleY, visible.minY + 8)
        }

        panelAnchorState.arrowCenterX = buttonScreenRect.midX - squircleX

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
                self?.handleOutsideClickIfNeeded(at: NSEvent.mouseLocation)
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            if event.window == self.squirclePanel {
                let screenPoint = NSEvent.mouseLocation
                let visibleSquircleFrame = self.squirclePanel.frame.insetBy(
                    dx: self.panelPadding,
                    dy: self.panelPadding
                )
                if !visibleSquircleFrame.contains(screenPoint) &&
                    !self.eyedropperService.isSampling &&
                    !self.isInternalOverlayActive {
                    self.closePanel()
                    return nil
                }
            }
            return event
        }
    }

    private func handleOutsideClickIfNeeded(at clickPoint: NSPoint) {
        guard squirclePanel.isVisible,
              !eyedropperService.isSampling,
              !isInternalOverlayActive else {
            return
        }
        if let statusRect = statusItemScreenRect(), statusRect.contains(clickPoint) {
            return
        }
        let visibleSquircleFrame = squirclePanel.frame.insetBy(
            dx: panelPadding,
            dy: panelPadding
        )
        if !visibleSquircleFrame.contains(clickPoint) {
            closePanel()
        }
    }

    private func stopOutsideClickMonitor() {
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseMonitor = nil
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
            eyedropperCombo: settings.hotKey,
            eyedropperEnabled: settings.isHotKeyEnabled,
            trayCombo: settings.trayHotKey,
            trayEnabled: settings.isTrayHotKeyEnabled
        )
    }
}
