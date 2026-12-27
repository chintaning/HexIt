import HexItCore
import SwiftUI

struct HexItPanelView: View {
    let store: PaletteStore
    let settings: HexItSettings
    let anchorState: PanelAnchorState
    let onPickColorForPanel: (UUID?) -> Void
    let onCopyFeedback: (String, String) -> Void
    let onOpenSettings: () -> Void
    let onQuit: () -> Void
    let onPopoverStateChanged: (Bool) -> Void

    @ViewState private var isCreatingBrand = false
    @ViewState private var newBrandName = ""
    @ViewState private var isRecentExpanded = true
    @ViewState private var hoveredRecentSwatch: SwatchColor?
    @FocusState private var brandFieldFocused: Bool

    var body: some View {
        AdaptiveGlassContainer(spacing: 8) {
            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 16)
                    .padding(.top, 23)
                    .padding(.bottom, 10)

                if isCreatingBrand {
                    inlineBrandCreator
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if settings.showRecentPicks {
                    recentPicksSection
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                }

                Divider()
                    .opacity(0.22)
                    .padding(.horizontal, 16)

                brandsContent
            }
            .frame(width: 276, height: 405)
            .popoverSquircleLiquidGlass(
                cornerRadius: 24,
                arrowHeight: 9,
                arrowCenterX: anchorState.arrowCenterX
            )
            .shadow(color: .black.opacity(0.20), radius: 16, x: 0, y: 8)
        }
        .padding(44)
        .frame(width: 364, height: 493)
        .background(Color.clear)
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Text("HexIt")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)

                Menu {
                    Button("Settings…", action: onOpenSettings)
                    Divider()
                    Button("Quit HexIt", role: .destructive, action: onQuit)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Settings & Options")
            }

            Spacer()

            Button {
                onPickColorForPanel(nil)
            } label: {
                Image(systemName: "eyedropper")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 26, height: 24)
                    .interactiveCapsuleGlass()
            }
            .buttonStyle(.plain)
            .help(eyedropperTooltip)

            Button {
                toggleBrandCreator()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                    Text("Brand")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .interactiveCapsuleGlass(isEmphasized: true)
            }
            .buttonStyle(.plain)
            .help("Create a new brand palette")
        }
    }

    private var eyedropperTooltip: String {
        if settings.isHotKeyEnabled {
            return "Pick Color from Screen (\(settings.hotKey.displayString))"
        }
        return "Pick Color from Screen"
    }

    // MARK: - Inline Brand Creator

    private var inlineBrandCreator: some View {
        HStack(spacing: 6) {
            TextField("Brand name…", text: $newBrandName)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($brandFieldFocused)
                .onSubmit {
                    submitNewBrand()
                }
                .onExitCommand {
                    cancelBrandCreator()
                }

            Button {
                submitNewBrand()
            } label: {
                Image(systemName: "return")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(newBrandName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button {
                cancelBrandCreator()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
        )
    }

    // MARK: - Recent Picks Strip

    private var recentPicksSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isRecentExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isRecentExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.tertiary)
                        Text("RECENT PICKS")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.5)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if let hoveredRecentSwatch {
                    hoverHexPill(for: hoveredRecentSwatch)
                } else if !store.recentPicks.isEmpty && isRecentExpanded {
                    Button("Clear") {
                        withAnimation(.easeOut(duration: 0.15)) {
                            store.clearRecentPicks()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
                }
            }
            .frame(height: 18)
            .padding(.horizontal, 2)

            if isRecentExpanded {
                if store.recentPicks.isEmpty {
                    Text(
                        settings.isHotKeyEnabled
                            ? "Press \(settings.hotKey.displayString) or copy a hex"
                            : "Click the eyedropper or copy a hex"
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 2)
                    .padding(.vertical, 4)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(store.recentPicks) { pick in
                                ColorCircleView(
                                    swatch: pick,
                                    diameter: 22,
                                    includeHashPrefix: settings.includeHashPrefix,
                                    uppercaseHex: settings.uppercaseHex,
                                    defaultCopyFormat: settings.defaultCopyFormat,
                                    brandsForPromotion: store.brands,
                                    dragPayload: "hexit-pick:\(pick.id.uuidString):\(pick.hex)",
                                    onCopy: onCopyFeedback,
                                    onHoverChange: { swatch in
                                        hoveredRecentSwatch = swatch
                                    },
                                    onPromoteToBrand: { brandID in
                                        store.promoteRecentPick(pick.id, toBrand: brandID)
                                    },
                                    onRemove: {
                                        store.removeRecentPick(id: pick.id)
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
        }
    }

    private func hoverHexPill(for swatch: SwatchColor) -> some View {
        let hexText = ColorConverter.displayHex(
            swatch.hex,
            includeHashPrefix: settings.includeHashPrefix,
            uppercase: settings.uppercaseHex
        )
        let text = swatch.label.map { "\($0) · \(hexText)" } ?? hexText
        return Text(text)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Color.primary.opacity(0.08), in: Capsule())
    }

    // MARK: - Brand List

    @ViewBuilder
    private var brandsContent: some View {
        if store.brands.isEmpty {
            VStack(spacing: 10) {
                Spacer()

                HStack(spacing: -6) {
                    Circle().fill(Color(red: 0.23, green: 0.51, blue: 0.96)).frame(width: 16, height: 16)
                    Circle().fill(Color(red: 0.96, green: 0.36, blue: 0.48)).frame(width: 16, height: 16)
                    Circle().fill(Color(red: 0.98, green: 0.75, blue: 0.14)).frame(width: 16, height: 16)
                }
                .padding(.bottom, 2)

                Text("No brand palettes yet")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Text("Group colors by brand or project.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)

                Button {
                    openBrandCreator()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                        Text("Add Brand")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .interactiveCapsuleGlass(isEmphasized: true)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)

                Spacer()
            }
            .padding(.horizontal, 16)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 9) {
                    ForEach(store.brands) { brand in
                        BrandRowView(
                            brand: brand,
                            allBrands: store.brands,
                            includeHashPrefix: settings.includeHashPrefix,
                            uppercaseHex: settings.uppercaseHex,
                            defaultCopyFormat: settings.defaultCopyFormat,
                            onPickFromScreen: {
                                onPickColorForPanel(brand.id)
                            },
                            onAddHex: { input in
                                store.addColor(hex: input, toBrand: brand.id) != nil
                            },
                            onRenameBrand: { newName in
                                store.renameBrand(id: brand.id, to: newName)
                            },
                            onDeleteBrand: {
                                store.deleteBrand(id: brand.id)
                            },
                            onExportBrand: { format in
                                let exported = ColorConverter.exportBrand(
                                    brand,
                                    format: format,
                                    includeHashPrefix: settings.includeHashPrefix,
                                    uppercase: settings.uppercaseHex
                                )
                                ClipboardService.copy(exported)
                                let firstHex = brand.colors.first?.hex ?? "#3B82F6"
                                onCopyFeedback("Exported \(brand.name)", firstHex)
                            },
                            onPromoteRecentPick: { pickID in
                                store.promoteRecentPick(pickID, toBrand: brand.id)
                            },
                            onAddColorToBrand: { hex, label, targetBrandID in
                                store.addColor(hex: hex, label: label, toBrand: targetBrandID)
                            },
                            onRecordRecent: { hex in
                                if settings.monitorClipboardHex {
                                    store.recordRecentPick(hex: hex)
                                }
                            },
                            onEditColorHex: { colorID, newHex in
                                store.updateColorHex(colorID: colorID, inBrand: brand.id, hex: newHex)
                            },
                            onRenameColorLabel: { colorID, label in
                                store.updateColorLabel(colorID: colorID, inBrand: brand.id, label: label)
                            },
                            onRemoveColor: { colorID in
                                store.removeColor(colorID: colorID, fromBrand: brand.id)
                            },
                            onAddFont: { family in
                                store.addFont(familyName: family, toBrand: brand.id)
                            },
                            onUpdateFontRole: { fontID, role in
                                store.updateFontRole(fontID: fontID, inBrand: brand.id, role: role)
                            },
                            onRemoveFont: { fontID in
                                store.removeFont(fontID: fontID, fromBrand: brand.id)
                            },
                            onCopyFeedback: onCopyFeedback,
                            onPopoverStateChanged: onPopoverStateChanged
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
        }
    }

    // MARK: - Brand Creator Actions

    private func toggleBrandCreator() {
        if isCreatingBrand {
            cancelBrandCreator()
        } else {
            openBrandCreator()
        }
    }

    private func openBrandCreator() {
        newBrandName = ""
        withAnimation(.easeOut(duration: 0.16)) {
            isCreatingBrand = true
        }
        DispatchQueue.main.async {
            brandFieldFocused = true
        }
    }

    private func cancelBrandCreator() {
        withAnimation(.easeOut(duration: 0.14)) {
            isCreatingBrand = false
        }
        newBrandName = ""
    }

    private func submitNewBrand() {
        guard store.addBrand(name: newBrandName) != nil else {
            return
        }
        cancelBrandCreator()
    }
}
