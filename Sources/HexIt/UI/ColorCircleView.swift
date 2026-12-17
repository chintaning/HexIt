import HexItCore
import SwiftUI

struct ColorCircleView: View {
    let swatch: SwatchColor
    let diameter: CGFloat
    let includeHashPrefix: Bool
    var uppercaseHex: Bool = true
    var defaultCopyFormat: ColorCopyFormat = .hex
    var brandsForPromotion: [BrandPalette] = []
    var dragPayload: String?
    var onCopy: ((String, String) -> Void)?
    var onRecordRecent: ((String) -> Void)?
    var onHoverChange: ((SwatchColor?) -> Void)?
    var onEditHex: ((String) -> Bool)?
    var onRenameLabel: ((String?) -> Void)?
    var onPromoteToBrand: ((UUID) -> Void)?
    var onRemove: (() -> Void)?
    var onPopoverStateChanged: ((Bool) -> Void)?

    @ViewState private var isHovered = false
    @ViewState private var showCopiedCheck = false
    @ViewState private var pulseScale: CGFloat = 1.0
    @ViewState private var isEditingHex = false
    @ViewState private var hexDraft = ""
    @ViewState private var hexEditInvalid = false
    @ViewState private var isEditingLabel = false
    @ViewState private var labelDraft = ""
    @ViewState private var resetCheckTask: Task<Void, Never>?

    var body: some View {
        Button {
            copyFormatted(defaultCopyFormat)
            triggerCopyPulse()
        } label: {
            ZStack {
                Circle()
                    .fill(swiftUIColor)
                    .frame(width: diameter, height: diameter)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.20), lineWidth: 1)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5)
                            .padding(1)
                    )

                if showCopiedCheck {
                    Image(systemName: "checkmark")
                        .font(.system(size: diameter * 0.42, weight: .bold))
                        .foregroundStyle(isLightSwatch ? Color.black.opacity(0.85) : Color.white)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .scaleEffect(pulseScale * (isHovered ? 1.10 : 1.0))
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: isHovered)
            .animation(.spring(response: 0.24, dampingFraction: 0.65), value: pulseScale)
            .animation(.easeOut(duration: 0.16), value: showCopiedCheck)
        }
        .buttonStyle(.plain)
        .help(tooltipText)
        .onHover { hovering in
            isHovered = hovering
            onHoverChange?(hovering ? swatch : nil)
        }
        .onDrag {
            let payload = dragPayload ?? "hexit-color:\(swatch.hex)"
            return NSItemProvider(object: payload as NSString)
        }
        .contextMenu {
            Button("Copy \(ColorConverter.displayHex(swatch.hex, includeHashPrefix: includeHashPrefix))") {
                copyFormatted(.hex)
                triggerCopyPulse()
            }
            Button("Copy RGB") {
                copyFormatted(.rgb)
                triggerCopyPulse()
            }
            Button("Copy HSL") {
                copyFormatted(.hsl)
                triggerCopyPulse()
            }
            Button("Copy SwiftUI") {
                copyFormatted(.swiftUI)
                triggerCopyPulse()
            }
            Button("Copy CSS") {
                copyFormatted(.css)
                triggerCopyPulse()
            }

            if !brandsForPromotion.isEmpty, let onPromoteToBrand {
                Divider()
                Menu("Add to Brand") {
                    ForEach(brandsForPromotion) { brand in
                        Button(brand.name) {
                            onPromoteToBrand(brand.id)
                        }
                    }
                }
            }

            if onEditHex != nil || onRenameLabel != nil {
                Divider()
                if onEditHex != nil {
                    Button("Edit Hex…") {
                        hexDraft = swatch.hex
                        hexEditInvalid = false
                        isEditingHex = true
                        onPopoverStateChanged?(true)
                    }
                }
                if onRenameLabel != nil {
                    Button(swatch.label == nil ? "Add Label…" : "Edit Label…") {
                        labelDraft = swatch.label ?? ""
                        isEditingLabel = true
                        onPopoverStateChanged?(true)
                    }
                }
            }

            if let onRemove {
                Divider()
                Button("Remove", role: .destructive) {
                    onRemove()
                }
            }
        }
        .popover(isPresented: $isEditingHex, arrowEdge: .bottom) {
            HexEditorPopover(
                draft: $hexDraft,
                isInvalid: $hexEditInvalid,
                onSave: {
                    if onEditHex?(hexDraft) == true {
                        isEditingHex = false
                        onPopoverStateChanged?(false)
                    } else {
                        hexEditInvalid = true
                    }
                },
                onCancel: {
                    isEditingHex = false
                    onPopoverStateChanged?(false)
                }
            )
        }
        .onChange(of: isEditingHex) { _, newValue in
            onPopoverStateChanged?(newValue || isEditingLabel)
        }
        .popover(isPresented: $isEditingLabel, arrowEdge: .bottom) {
            LabelEditorPopover(
                hex: swatch.hex,
                draft: $labelDraft,
                onSave: {
                    onRenameLabel?(labelDraft)
                    isEditingLabel = false
                    onPopoverStateChanged?(false)
                },
                onCancel: {
                    isEditingLabel = false
                    onPopoverStateChanged?(false)
                }
            )
        }
        .onChange(of: isEditingLabel) { _, newValue in
            onPopoverStateChanged?(newValue || isEditingHex)
        }
    }

    private var swiftUIColor: Color {
        if let nsColor = ColorConverter.nsColor(fromHex: swatch.hex) {
            return Color(nsColor: nsColor)
        }
        return .clear
    }

    private var isLightSwatch: Bool {
        ColorConverter.isLightColor(hex: swatch.hex)
    }

    private var displayHex: String {
        ColorConverter.displayHex(
            swatch.hex,
            includeHashPrefix: includeHashPrefix,
            uppercase: uppercaseHex
        )
    }

    private var tooltipText: String {
        if let label = swatch.label, !label.isEmpty {
            return "\(label) · \(displayHex)"
        }
        return displayHex
    }

    private func copyFormatted(_ format: ColorCopyFormat) {
        let value = ColorConverter.formatted(
            swatch.hex,
            label: swatch.label,
            format: format,
            includeHashPrefix: includeHashPrefix,
            uppercase: uppercaseHex
        )
        ClipboardService.copy(value)
        onRecordRecent?(swatch.hex)
        onCopy?("Copied \(value)", swatch.hex)
    }

    private func triggerCopyPulse() {
        resetCheckTask?.cancel()
        pulseScale = 0.88
        showCopiedCheck = true

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            pulseScale = 1.06
            try? await Task.sleep(for: .milliseconds(110))
            pulseScale = 1.0
        }

        resetCheckTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(850))
            guard !Task.isCancelled else { return }
            showCopiedCheck = false
        }
    }
}

private struct HexEditorPopover: View {
    @Binding var draft: String
    @Binding var isInvalid: Bool
    let onSave: () -> Void
    let onCancel: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Edit Hex")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Circle()
                    .fill(previewColor ?? Color.primary.opacity(0.12))
                    .frame(width: 18, height: 18)
                    .overlay(
                        Circle().strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.75)
                    )

                TextField("#3B82F6", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 132)
                    .focused($isFocused)
                    .onSubmit(onSave)
                    .onChange(of: draft) { _, _ in
                        isInvalid = false
                    }
            }

            if isInvalid {
                Text("Enter a valid 3 or 6-digit hex code.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.red)
            }

            HStack {
                Button("Cancel", action: onCancel)
                    .controlSize(.small)
                Spacer()
                Button("Save", action: onSave)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(ColorConverter.normalizeHex(draft) == nil)
            }
        }
        .padding(10)
        .onAppear {
            isFocused = true
        }
    }

    private var previewColor: Color? {
        guard let normalized = ColorConverter.normalizeHex(draft),
              let nsColor = ColorConverter.nsColor(fromHex: normalized) else {
            return nil
        }
        return Color(nsColor: nsColor)
    }
}

private struct LabelEditorPopover: View {
    let hex: String
    @Binding var draft: String
    let onSave: () -> Void
    let onCancel: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Label for \(hex)")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)

            TextField("e.g. Primary, Accent", text: $draft)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
                .frame(width: 170)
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
