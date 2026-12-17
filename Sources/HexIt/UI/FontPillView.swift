import HexItCore
import SwiftUI

struct FontPillView: View {
    let font: BrandFont
    let onCopy: (String, String) -> Void
    let onHoverChange: (BrandFont?) -> Void
    let onEditRole: (String?) -> Void
    let onRemove: () -> Void
    let onPopoverStateChanged: (Bool) -> Void

    @ViewState private var isHovered = false
    @ViewState private var showCopiedCheck = false
    @ViewState private var pulseScale: CGFloat = 1.0
    @ViewState private var isEditingRole = false
    @ViewState private var roleDraft = ""
    @ViewState private var resetCheckTask: Task<Void, Never>?

    var body: some View {
        Button {
            copyFormatted(.name)
            triggerCopyPulse()
        } label: {
            HStack(spacing: 5) {
                if showCopiedCheck {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 16)
                } else {
                    Text("Aa")
                        .font(.custom(font.familyName, size: 11.5))
                        .foregroundStyle(.primary)
                        .frame(minWidth: 16)
                }

                Text(font.familyName)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(isHovered ? 0.10 : 0.055))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(isHovered ? 0.18 : 0.10), lineWidth: 0.5)
            )
            .scaleEffect(pulseScale)
            .animation(.spring(response: 0.22, dampingFraction: 0.65), value: pulseScale)
            .animation(.easeOut(duration: 0.14), value: isHovered)
        }
        .buttonStyle(.plain)
        .help(tooltipText)
        .onHover { hovering in
            isHovered = hovering
            onHoverChange(hovering ? font : nil)
        }
        .contextMenu {
            Button("Copy \(font.familyName)") {
                copyFormatted(.name)
                triggerCopyPulse()
            }
            Button("Copy CSS font-family") {
                copyFormatted(.css)
                triggerCopyPulse()
            }
            Button("Copy SwiftUI Font") {
                copyFormatted(.swiftUI)
                triggerCopyPulse()
            }

            Divider()

            Button(font.role == nil ? "Add Role…" : "Edit Role…") {
                roleDraft = font.role ?? ""
                isEditingRole = true
                onPopoverStateChanged(true)
            }

            Divider()

            Button("Remove", role: .destructive) {
                onRemove()
            }
        }
        .popover(isPresented: $isEditingRole, arrowEdge: .bottom) {
            FontRolePopover(
                familyName: font.familyName,
                draft: $roleDraft,
                onSave: {
                    onEditRole(roleDraft)
                    isEditingRole = false
                    onPopoverStateChanged(false)
                },
                onCancel: {
                    isEditingRole = false
                    onPopoverStateChanged(false)
                }
            )
        }
        .onChange(of: isEditingRole) { _, newValue in
            onPopoverStateChanged(newValue)
        }
    }

    private var tooltipText: String {
        if let role = font.role, !role.isEmpty {
            return "\(role) · \(font.familyName)"
        }
        return font.familyName
    }

    private func copyFormatted(_ format: FontCopyFormat) {
        let value = ColorConverter.formattedFont(font, format: format)
        ClipboardService.copy(value)
        onCopy("Copied \(font.familyName)", "#6D28D9")
    }

    private func triggerCopyPulse() {
        resetCheckTask?.cancel()
        pulseScale = 0.94
        showCopiedCheck = true

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            pulseScale = 1.03
            try? await Task.sleep(for: .milliseconds(100))
            pulseScale = 1.0
        }

        resetCheckTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(850))
            guard !Task.isCancelled else { return }
            showCopiedCheck = false
        }
    }
}

private struct FontRolePopover: View {
    let familyName: String
    @Binding var draft: String
    let onSave: () -> Void
    let onCancel: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Role for \(familyName)")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            TextField("e.g. Display, Body, Mono", text: $draft)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
                .frame(width: 175)
                .focused($isFocused)
                .onSubmit(onSave)

            HStack {
                Button("Cancel", action: onCancel)
                    .controlSize(.small)
                Spacer()
                Button("Save", action: onSave)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .onAppear {
            isFocused = true
        }
    }
}
