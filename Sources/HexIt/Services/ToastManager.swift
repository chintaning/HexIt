import AppKit
import HexItCore
import Observation
import SwiftUI

@MainActor
@Observable
final class ToastState {
    var message: String = ""
    var swatchHex: String = "#3B82F6"
    var isPresented: Bool = false
}

@MainActor
final class ToastManager {
    private let state = ToastState()
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(message: String, swatchHex: String, duration: Duration = .milliseconds(1200)) {
        dismissTask?.cancel()

        state.message = message
        state.swatchHex = swatchHex
        state.isPresented = false

        let panel = ensurePanel()
        positionPanel(panel)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            state.isPresented = true
        }

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                self.state.isPresented = false
            }
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            self.panel?.orderOut(nil)
        }
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel {
            return existing
        }

        let created = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        created.level = .statusBar
        created.backgroundColor = .clear
        created.isOpaque = false
        created.hasShadow = false
        created.ignoresMouseEvents = true
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let hostingView = NSHostingView(rootView: ToastPillView(state: state))
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        created.contentView = hostingView

        self.panel = created
        return created
    }

    private func positionPanel(_ panel: NSPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? NSScreen.main
        guard let screen = targetScreen else { return }

        let width: CGFloat = 380
        let height: CGFloat = 100
        let visible = screen.visibleFrame
        let x = visible.midX - width / 2
        let y = visible.maxY - height + 14
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}

private struct ToastPillView: View {
    let state: ToastState

    var body: some View {
        ZStack {
            if state.isPresented {
                pillContent
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
    }

    @ViewBuilder
    private var pillContent: some View {
        let label = HStack(spacing: 8) {
            Circle()
                .fill(swatchColor)
                .frame(width: 12, height: 12)
                .overlay(
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.75)
                )

            Text(state.message)
                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: 300)

        if #available(macOS 26.0, *) {
            label
                .glassEffect(.regular, in: .capsule)
                .shadow(color: .black.opacity(0.16), radius: 10, x: 0, y: 4)
                .padding(24)
        } else {
            label
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.18), radius: 10, x: 0, y: 4)
                .padding(24)
        }
    }

    private var swatchColor: Color {
        if let nsColor = ColorConverter.nsColor(fromHex: state.swatchHex) {
            return Color(nsColor: nsColor)
        }
        return .accentColor
    }
}
