import SwiftUI

/// Property wrapper delegating to `SwiftUI.State` so `@State`-style view storage compiles
/// cleanly under Command Line Tools without requiring Xcode's `SwiftUIMacros` plugin.
@MainActor
@propertyWrapper
struct ViewState<Value>: DynamicProperty {
    private var storage: State<Value>

    init(wrappedValue: Value) {
        self.storage = State(wrappedValue: wrappedValue)
    }

    var wrappedValue: Value {
        get { storage.wrappedValue }
        nonmutating set { storage.wrappedValue = newValue }
    }

    var projectedValue: Binding<Value> {
        storage.projectedValue
    }
}

/// Rounded squircle with a smooth Apple-style curved top popover notch pointing to the menu bar icon.
struct PopoverSquircleShape: InsettableShape, Sendable {
    var cornerRadius: CGFloat = 24
    var arrowHeight: CGFloat = 9
    var arrowHalfWidth: CGFloat = 16
    var arrowCenterX: CGFloat?
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> PopoverSquircleShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard insetRect.width > 0, insetRect.height > arrowHeight else {
            return Path(insetRect)
        }

        let r = max(0, min(cornerRadius - insetAmount, min(insetRect.width, insetRect.height - arrowHeight) / 2))
        let topY = insetRect.minY + arrowHeight
        let tipY = insetRect.minY
        let bottomY = insetRect.maxY
        let leftX = insetRect.minX
        let rightX = insetRect.maxX

        let minArrowX = leftX + r + arrowHalfWidth + 4
        let maxArrowX = rightX - r - arrowHalfWidth - 4
        let rawMidX = arrowCenterX.map { leftX + $0 - insetAmount } ?? insetRect.midX
        let midX = minArrowX <= maxArrowX ? min(max(rawMidX, minArrowX), maxArrowX) : insetRect.midX

        var path = Path()

        // Start at top edge after top-left corner
        path.move(to: CGPoint(x: leftX + r, y: topY))

        // Top edge leading to notch
        path.addLine(to: CGPoint(x: midX - arrowHalfWidth, y: topY))

        // Smooth curved bell notch up to peak and back down
        path.addCurve(
            to: CGPoint(x: midX, y: tipY),
            control1: CGPoint(x: midX - arrowHalfWidth * 0.50, y: topY),
            control2: CGPoint(x: midX - arrowHalfWidth * 0.30, y: tipY)
        )
        path.addCurve(
            to: CGPoint(x: midX + arrowHalfWidth, y: topY),
            control1: CGPoint(x: midX + arrowHalfWidth * 0.30, y: tipY),
            control2: CGPoint(x: midX + arrowHalfWidth * 0.50, y: topY)
        )

        // Continue along top edge to top-right corner
        path.addLine(to: CGPoint(x: rightX - r, y: topY))
        path.addArc(
            tangent1End: CGPoint(x: rightX, y: topY),
            tangent2End: CGPoint(x: rightX, y: topY + r),
            radius: r
        )

        // Right edge to bottom-right corner
        path.addLine(to: CGPoint(x: rightX, y: bottomY - r))
        path.addArc(
            tangent1End: CGPoint(x: rightX, y: bottomY),
            tangent2End: CGPoint(x: rightX - r, y: bottomY),
            radius: r
        )

        // Bottom edge to bottom-left corner
        path.addLine(to: CGPoint(x: leftX + r, y: bottomY))
        path.addArc(
            tangent1End: CGPoint(x: leftX, y: bottomY),
            tangent2End: CGPoint(x: leftX, y: bottomY - r),
            radius: r
        )

        // Left edge to top-left corner
        path.addLine(to: CGPoint(x: leftX, y: topY + r))
        path.addArc(
            tangent1End: CGPoint(x: leftX, y: topY),
            tangent2End: CGPoint(x: leftX + r, y: topY),
            radius: r
        )

        path.closeSubpath()
        return path
    }
}

extension View {
    @ViewBuilder
    func popoverSquircleLiquidGlass(
        cornerRadius: CGFloat = 24,
        arrowHeight: CGFloat = 9,
        arrowCenterX: CGFloat? = nil
    ) -> some View {
        let shape = PopoverSquircleShape(
            cornerRadius: cornerRadius,
            arrowHeight: arrowHeight,
            arrowCenterX: arrowCenterX
        )
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                )
        }
    }

    @ViewBuilder
    func interactiveCapsuleGlass(isEmphasized: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            self
                .background(
                    Color.primary.opacity(isEmphasized ? 0.12 : 0.07),
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                )
        }
    }
}

struct AdaptiveGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 8, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}
