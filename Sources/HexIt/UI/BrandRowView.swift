import HexItCore
import SwiftUI
import UniformTypeIdentifiers

struct BrandRowView: View {
    let brand: BrandPalette
    let allBrands: [BrandPalette]
    let includeHashPrefix: Bool
    let onPickFromScreen: () -> Void
    let onAddHex: (String) -> Bool
    let onRenameBrand: (String) -> Void
    let onDeleteBrand: () -> Void
    let onExportBrand: (BrandExportFormat) -> Void
    let onPromoteRecentPick: (UUID) -> Void
    let onAddColorToBrand: (String, String?, UUID) -> Void
    let onRecordRecent: (String) -> Void
    let onEditColorHex: (UUID, String) -> Bool
    let onRenameColorLabel: (UUID, String?) -> Void
    let onRemoveColor: (UUID) -> Void
    let onCopyFeedback: (String, String) -> Void
    let onPopoverStateChanged: (Bool) -> Void

    @ViewState private var isHovered = false
    @ViewState private var isDropTargeted = false
    @ViewState private var isRenaming = false
    @ViewState private var renameDraft = ""
    @ViewState private var isAddingHex = false
    @ViewState private var hexDraft = ""
    @ViewState private var hexError = false
    @ViewState private var hoveredSwatch: SwatchColor?

    @FocusState private var renameFocused: Bool
    @FocusState private var hexFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            brandHeader

            if isAddingHex {
                inlineHexEntry
            }

            swatchStrip
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(isDropTargeted ? 0.11 : (isHovered ? 0.055 : 0.03)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.06),
                    lineWidth: isDropTargeted ? 1.25 : 0.5
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onDrop(of: [.utf8PlainText, .plainText, .text], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .contextMenu {
            brandMenuItems
        }
    }

    // MARK: - Header

    private var brandHeader: some View {
        HStack(spacing: 6) {
            if isRenaming {
                TextField("Brand name", text: $renameDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .focused($renameFocused)
                    .onSubmit {
                        commitRename()
                    }
                    .onExitCommand {
                        isRenaming = false
                    }
            } else {
                Text(brand.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            if let hoveredSwatch {
                let hexText = ColorConverter.displayHex(hoveredSwatch.hex, includeHashPrefix: includeHashPrefix)
                let text = hoveredSwatch.label.map { "\($0) · \(hexText)" } ?? hexText
                Text(text)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Color.primary.opacity(0.08), in: Capsule())
            } else if isHovered {
                Menu {
                    brandMenuItems
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Brand options")
            }

            Menu {
                Button {
                    onPickFromScreen()
                } label: {
                    Label("Pick from Screen", systemImage: "eyedropper")
                }

                Button {
                    openInlineHexEntry()
                } label: {
                    Label("Paste or Type Hex", systemImage: "number")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .background(Color.primary.opacity(isHovered ? 0.08 : 0.04), in: Circle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Add color to \(brand.name)")
        }
        .frame(height: 22)
    }

    @ViewBuilder
    private var brandMenuItems: some View {
        Button("Rename") {
            renameDraft = brand.name
            isRenaming = true
            DispatchQueue.main.async {
                renameFocused = true
            }
        }

        Menu("Export") {
            Button("Copy CSS Variables") {
                onExportBrand(.css)
            }
            Button("Copy SwiftUI Color Extension") {
                onExportBrand(.swiftUI)
            }
            Button("Copy Hex List") {
                onExportBrand(.hexList)
            }
        }
        .disabled(brand.colors.isEmpty)

        Divider()

        Button("Delete Brand", role: .destructive) {
            onDeleteBrand()
        }
    }

    // MARK: - Inline Hex Entry

    private var inlineHexEntry: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(previewColorFromDraft ?? Color.primary.opacity(0.12))
                .frame(width: 14, height: 14)
                .overlay(
                    Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.75)
                )

            TextField("#3B82F6", text: $hexDraft)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, design: .monospaced))
                .focused($hexFocused)
                .onSubmit {
                    submitHexDraft()
                }
                .onExitCommand {
                    closeInlineHexEntry()
                }
                .onChange(of: hexDraft) { _, _ in
                    hexError = false
                }

            Button {
                if let clip = ClipboardService.currentString(),
                   let normalized = ColorConverter.normalizeHex(clip) {
                    hexDraft = normalized
                    submitHexDraft()
                } else if let clip = ClipboardService.currentString() {
                    hexDraft = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                    hexError = true
                }
            } label: {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Paste hex from clipboard")

            Button {
                closeInlineHexEntry()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(hexError ? Color.red.opacity(0.7) : Color.primary.opacity(0.1), lineWidth: 0.75)
        )
    }

    private var previewColorFromDraft: Color? {
        guard let normalized = ColorConverter.normalizeHex(hexDraft),
              let nsColor = ColorConverter.nsColor(fromHex: normalized) else {
            return nil
        }
        return Color(nsColor: nsColor)
    }

    // MARK: - Swatches

    @ViewBuilder
    private var swatchStrip: some View {
        if brand.colors.isEmpty {
            HStack(spacing: 6) {
                Text("Click + or drag a color here")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(.vertical, 4)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(brand.colors) { swatch in
                        ColorCircleView(
                            swatch: swatch,
                            diameter: 26,
                            includeHashPrefix: includeHashPrefix,
                            brandsForPromotion: allBrands.filter { $0.id != brand.id },
                            dragPayload: "hexit-color:\(swatch.hex)",
                            onCopy: onCopyFeedback,
                            onRecordRecent: onRecordRecent,
                            onHoverChange: { hovered in
                                hoveredSwatch = hovered
                            },
                            onEditHex: { newHex in
                                onEditColorHex(swatch.id, newHex)
                            },
                            onRenameLabel: { newLabel in
                                onRenameColorLabel(swatch.id, newLabel)
                            },
                            onPromoteToBrand: { targetBrandID in
                                onAddColorToBrand(swatch.hex, swatch.label, targetBrandID)
                            },
                            onRemove: {
                                onRemoveColor(swatch.id)
                            },
                            onPopoverStateChanged: onPopoverStateChanged
                        )
                    }
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 4)
            }
        }
    }

    // MARK: - Actions

    private func openInlineHexEntry() {
        hexDraft = ""
        hexError = false
        if let clip = ClipboardService.currentString(),
           let normalized = ColorConverter.normalizeHex(clip) {
            hexDraft = normalized
        }
        withAnimation(.easeOut(duration: 0.16)) {
            isAddingHex = true
        }
        DispatchQueue.main.async {
            hexFocused = true
        }
    }

    private func closeInlineHexEntry() {
        withAnimation(.easeOut(duration: 0.14)) {
            isAddingHex = false
        }
        hexDraft = ""
        hexError = false
    }

    private func submitHexDraft() {
        if onAddHex(hexDraft) {
            closeInlineHexEntry()
        } else {
            hexError = true
        }
    }

    private func commitRename() {
        let trimmed = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            onRenameBrand(trimmed)
        }
        isRenaming = false
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.canLoadObject(ofClass: NSString.self) }) else {
            return false
        }
        provider.loadObject(ofClass: NSString.self) { item, _ in
            guard let raw = item as? String else { return }
            Task { @MainActor in
                if raw.hasPrefix("hexit-pick:") {
                    let parts = raw.split(separator: ":", maxSplits: 2)
                    if parts.count >= 2, let pickID = UUID(uuidString: String(parts[1])) {
                        onPromoteRecentPick(pickID)
                        return
                    }
                    if parts.count == 3 {
                        _ = onAddHex(String(parts[2]))
                        return
                    }
                }
                if raw.hasPrefix("hexit-color:") {
                    let hex = String(raw.dropFirst("hexit-color:".count))
                    _ = onAddHex(hex)
                    return
                }
                _ = onAddHex(raw)
            }
        }
        return true
    }
}
