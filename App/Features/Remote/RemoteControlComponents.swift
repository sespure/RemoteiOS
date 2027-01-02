// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import SwiftUI
import WebOSClient

// MARK: - Hardware command button

/// Circular or rounded glass hardware key that sends a single `RemoteCommand`.
struct RemoteCommandButton<S: Shape>: View {
    @Environment(WebOSStore.self) private var store

    let command: RemoteCommand
    let identifier: String
    let accessibilityLabel: LocalizedStringKey
    let accessibilityHint: LocalizedStringKey
    let theme: RemoteiOSTheme
    let glass: GlassToken
    let shape: S
    var systemImage: String?
    var text: LocalizedStringKey?
    var iconFont: Font = RemoteiOSTypography.headline
    var width: CGFloat? = 56
    var height: CGFloat = 56
    var isEnabled: Bool = true
    var paintSpillColor: Color? = nil
    var paintSpillScale: CGFloat = 1.5
    var allowsPaintSpill: Bool = true

    @State private var pressTick = 0

    var body: some View {
        Button {
            guard isEnabled else { return }
            pressTick &+= 1
            Task {
                _ = await store.sendCommand(command)
            }
        } label: {
            labelContent
                .frame(maxWidth: width == nil ? .infinity : nil)
                .frame(width: width, height: height)
                .contentShape(shape)
        }
        .buttonStyle(
            RemoteGlassButtonStyle(
                token: glass,
                shape: shape,
                isEnabled: isEnabled,
                paintSpillColor: paintSpillColor,
                paintSpillScale: paintSpillScale,
                allowsPaintSpill: allowsPaintSpill
            )
        )
        .contentShape(shape)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(accessibilityHint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }

    @ViewBuilder
    private var labelContent: some View {
        if let systemImage {
            Image(systemName: systemImage)
                .font(iconFont)
                .foregroundStyle(theme.colors.primaryText)
                .accessibilityHidden(true)
        } else if let text {
            Text(text)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .accessibilityHidden(true)
        }
    }
}

extension RemoteCommandButton where S == ConcentricRectangle {
    init(
        command: RemoteCommand,
        identifier: String,
        accessibilityLabel: LocalizedStringKey,
        accessibilityHint: LocalizedStringKey,
        theme: RemoteiOSTheme,
        glass: GlassToken,
        systemImage: String? = nil,
        text: LocalizedStringKey? = nil,
        iconFont: Font = RemoteiOSTypography.headline,
        width: CGFloat? = 56,
        height: CGFloat = 56,
        isEnabled: Bool = true,
        paintSpillColor: Color? = nil,
        paintSpillScale: CGFloat = 1.5,
        allowsPaintSpill: Bool = true
    ) {
        self.command = command
        self.identifier = identifier
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityHint = accessibilityHint
        self.theme = theme
        self.glass = glass
        self.shape = RemoteiOSShape.concentric
        self.systemImage = systemImage
        self.text = text
        self.iconFont = iconFont
        self.width = width
        self.height = height
        self.isEnabled = isEnabled
        self.paintSpillColor = paintSpillColor
        self.paintSpillScale = paintSpillScale
        self.allowsPaintSpill = allowsPaintSpill
    }
}

/// Custom-action glass button for local toggle commands such as Mute and Play/Pause.
struct RemoteToggleGlassButton<S: Shape>: View {
    let identifier: String
    let accessibilityLabel: LocalizedStringKey
    let accessibilityHint: LocalizedStringKey
    let theme: RemoteiOSTheme
    let glass: GlassToken
    let shape: S
    let systemImage: String
    var width: CGFloat? = 56
    var height: CGFloat = 56
    var isEnabled: Bool = true
    var paintSpillColor: Color? = nil
    var paintSpillScale: CGFloat = 1.5
    var allowsPaintSpill: Bool = true
    let action: () -> Void

    @State private var pressTick = 0

    var body: some View {
        Button {
            guard isEnabled else { return }
            pressTick &+= 1
            action()
        } label: {
            Image(systemName: systemImage)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .frame(maxWidth: width == nil ? .infinity : nil)
                .frame(width: width, height: height)
                .contentShape(shape)
                .accessibilityHidden(true)
        }
        .buttonStyle(
            RemoteGlassButtonStyle(
                token: glass,
                shape: shape,
                isEnabled: isEnabled,
                paintSpillColor: paintSpillColor,
                paintSpillScale: paintSpillScale,
                allowsPaintSpill: allowsPaintSpill
            )
        )
        .contentShape(shape)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(accessibilityHint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }
}

// MARK: - Circular real-remote D-Pad

/// Annular-sector wedge shape for the 4 directional arrows of `CircularDPadView`.
/// Uses crisp unrounded edges along the arrow boundaries (`cornerRadius = 0`).
struct DPadArcSegmentShape: Shape {
    let centerAngle: Angle
    let innerRadiusRatio: CGFloat
    let outerMargin: CGFloat
    let halfGap: CGFloat
    let cornerRadius: CGFloat

    init(
        centerAngle: Angle,
        innerRadiusRatio: CGFloat = 0.48,
        outerMargin: CGFloat = 2,
        halfGap: CGFloat = 2.5,
        cornerRadius: CGFloat = 0
    ) {
        self.centerAngle = centerAngle
        self.innerRadiusRatio = innerRadiusRatio
        self.outerMargin = outerMargin
        self.halfGap = halfGap
        self.cornerRadius = cornerRadius
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let maxRadius = min(rect.width, rect.height) / 2
        let outerRadius = max(0, maxRadius - outerMargin)
        let innerRadius = max(0, min(outerRadius - 12, maxRadius * innerRadiusRatio))
        guard outerRadius > innerRadius else { return Path() }

        let safeHalfGap = min(halfGap, innerRadius * 0.45)
        let theta1 = centerAngle.radians - (.pi / 4)
        let theta2 = centerAngle.radians + (.pi / 4)

        let u1 = CGPoint(x: cos(theta1), y: sin(theta1))
        let n1 = CGPoint(x: -sin(theta1), y: cos(theta1))
        let u2 = CGPoint(x: cos(theta2), y: sin(theta2))
        let n2 = CGPoint(x: sin(theta2), y: -cos(theta2))

        let tOuter = sqrt(max(0, outerRadius * outerRadius - safeHalfGap * safeHalfGap))
        let tInner = sqrt(max(0, innerRadius * innerRadius - safeHalfGap * safeHalfGap))

        let outerAngleGap = asin(min(0.45, safeHalfGap / outerRadius))
        let innerAngleGap = asin(min(0.45, safeHalfGap / innerRadius))

        func pointOnCircle(_ radius: CGFloat, _ angle: Double) -> CGPoint {
            CGPoint(
                x: center.x + radius * cos(angle),
                y: center.y + radius * sin(angle)
            )
        }

        func pointOnEdge1(_ t: CGFloat) -> CGPoint {
            CGPoint(
                x: center.x + t * u1.x + safeHalfGap * n1.x,
                y: center.y + t * u1.y + safeHalfGap * n1.y
            )
        }

        func pointOnEdge2(_ t: CGFloat) -> CGPoint {
            CGPoint(
                x: center.x + t * u2.x + safeHalfGap * n2.x,
                y: center.y + t * u2.y + safeHalfGap * n2.y
            )
        }

        if cornerRadius <= 0 {
            let oStart = theta1 + outerAngleGap
            let oEnd = theta2 - outerAngleGap
            let iStart = theta1 + innerAngleGap
            let iEnd = theta2 - innerAngleGap

            var path = Path()
            path.move(to: pointOnEdge1(tInner))
            path.addLine(to: pointOnEdge1(tOuter))
            path.addArc(
                center: center,
                radius: outerRadius,
                startAngle: .radians(oStart),
                endAngle: .radians(oEnd),
                clockwise: false
            )
            path.addLine(to: pointOnEdge2(tInner))
            path.addArc(
                center: center,
                radius: innerRadius,
                startAngle: .radians(iEnd),
                endAngle: .radians(iStart),
                clockwise: true
            )
            path.closeSubpath()
            return path
        }

        let cr = min(cornerRadius, max(0, (tOuter - tInner) * 0.35))
        let oPad = outerRadius > 0 ? cr / outerRadius : 0
        let iPad = innerRadius > 0 ? cr / innerRadius : 0

        let oStart = theta1 + outerAngleGap + oPad
        let oEnd = theta2 - outerAngleGap - oPad
        let iStart = theta1 + innerAngleGap + iPad
        let iEnd = theta2 - innerAngleGap - iPad

        let cOuter1 = pointOnCircle(outerRadius, theta1 + outerAngleGap)
        let cOuter2 = pointOnCircle(outerRadius, theta2 - outerAngleGap)
        let cInner2 = pointOnCircle(innerRadius, theta2 - innerAngleGap)
        let cInner1 = pointOnCircle(innerRadius, theta1 + innerAngleGap)

        let startPoint = pointOnEdge1(tInner + cr)

        var path = Path()
        path.move(to: startPoint)
        path.addLine(to: pointOnEdge1(tOuter - cr))
        path.addQuadCurve(to: pointOnCircle(outerRadius, oStart), control: cOuter1)
        path.addArc(
            center: center,
            radius: outerRadius,
            startAngle: .radians(oStart),
            endAngle: .radians(oEnd),
            clockwise: false
        )
        path.addQuadCurve(to: pointOnEdge2(tOuter - cr), control: cOuter2)
        path.addLine(to: pointOnEdge2(tInner + cr))
        path.addQuadCurve(to: pointOnCircle(innerRadius, iEnd), control: cInner2)
        path.addArc(
            center: center,
            radius: innerRadius,
            startAngle: .radians(iEnd),
            endAngle: .radians(iStart),
            clockwise: true
        )
        path.addQuadCurve(to: startPoint, control: cInner1)
        path.closeSubpath()
        return path
    }
}

/// Real-remote circular clickpad: 4 accent-tinted annular-sector arrow buttons
/// with sharp unrounded edges and a full circular OK button filling the interior.
struct CircularDPadView: View {
    @Environment(WebOSStore.self) private var store

    let diameter: CGFloat
    let theme: RemoteiOSTheme
    let isEnabled: Bool

    @State private var pressTick = 0

    private let innerRadiusRatio: CGFloat = 0.48
    private let outerMargin: CGFloat = 2
    private let centerGap: CGFloat = 6

    private var centerButtonDiameter: CGFloat {
        let innerRadius = (diameter / 2) * innerRadiusRatio
        return max(44, (innerRadius - centerGap) * 2)
    }

    private var chevronRadius: CGFloat {
        let outerRadius = (diameter / 2) - outerMargin
        let innerRadius = (diameter / 2) * innerRadiusRatio
        return (outerRadius + innerRadius) / 2
    }

    var body: some View {
        // Keep each segment independent (no shared GlassEffectContainer) so
        // pressing one directional arrow never lights up the entire D-Pad.
        ZStack {
            segmentButton(
                command: .up,
                angle: .degrees(-90),
                systemImage: "chevron.up",
                identifier: "remote.dpad.up",
                accessibilityLabel: "Up",
                accessibilityHint: "Moves focus up on the TV"
            )
            segmentButton(
                command: .right,
                angle: .degrees(0),
                systemImage: "chevron.right",
                identifier: "remote.dpad.right",
                accessibilityLabel: "Right",
                accessibilityHint: "Moves focus right on the TV"
            )
            segmentButton(
                command: .down,
                angle: .degrees(90),
                systemImage: "chevron.down",
                identifier: "remote.dpad.down",
                accessibilityLabel: "Down",
                accessibilityHint: "Moves focus down on the TV"
            )
            segmentButton(
                command: .left,
                angle: .degrees(180),
                systemImage: "chevron.left",
                identifier: "remote.dpad.left",
                accessibilityLabel: "Left",
                accessibilityHint: "Moves focus left on the TV"
            )
            centerOKButton
        }
        .frame(width: diameter, height: diameter)
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("D-Pad"))
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }

    private func segmentButton(
        command: RemoteCommand,
        angle: Angle,
        systemImage: String,
        identifier: String,
        accessibilityLabel: LocalizedStringKey,
        accessibilityHint: LocalizedStringKey
    ) -> some View {
        let shape = DPadArcSegmentShape(
            centerAngle: angle,
            innerRadiusRatio: innerRadiusRatio,
            outerMargin: outerMargin,
            cornerRadius: 0
        )
        let offsetX = cos(angle.radians) * chevronRadius
        let offsetY = sin(angle.radians) * chevronRadius

        return Button {
            guard isEnabled else { return }
            pressTick &+= 1
            Task {
                _ = await store.sendCommand(command)
            }
        } label: {
            ZStack {
                Color.clear
                Image(systemName: systemImage)
                    .font(RemoteiOSTypography.headline.weight(.bold))
                    .foregroundStyle(theme.colors.primaryText)
                    .offset(x: offsetX, y: offsetY)
                    .accessibilityHidden(true)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(shape)
        }
        .buttonStyle(
            RemoteGlassButtonStyle(
                token: .glassClearOverlay,
                shape: shape,
                isEnabled: isEnabled,
                allowsPaintSpill: true
            )
        )
        .overlay {
            shape
                .stroke(
                    theme.glassBorderColor(.glassClearOverlay),
                    lineWidth: theme.contrast == .increased ? 2 : 1
                )
                .allowsHitTesting(false)
        }
        .contentShape(shape)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(accessibilityHint))
        .accessibilityIdentifier(identifier)
    }

    private var centerOKButton: some View {
        Button {
            guard isEnabled else { return }
            pressTick &+= 1
            Task {
                _ = await store.sendCommand(.ok)
            }
        } label: {
            Text("OK")
                .font(RemoteiOSTypography.headline.weight(.bold))
                .foregroundStyle(theme.colors.primaryText)
                .frame(width: centerButtonDiameter, height: centerButtonDiameter)
                .contentShape(Circle())
        }
        .buttonStyle(
            RemoteGlassButtonStyle(
                token: .glassClearOverlay,
                shape: Circle(),
                isEnabled: isEnabled,
                paintSpillScale: 1.45,
                allowsPaintSpill: true
            )
        )
        .overlay {
            Circle()
                .stroke(
                    theme.glassBorderColor(.glassClearOverlay),
                    lineWidth: theme.contrast == .increased ? 2 : 1
                )
                .allowsHitTesting(false)
        }
        .contentShape(Circle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text("OK"))
        .accessibilityHint(Text("Selects the highlighted item on the TV"))
        .accessibilityIdentifier("remote.dpad.ok")
    }
}

// MARK: - Vertical capsule slider

/// Pure geometry helpers for the split-half Volume slider tap zones and
/// tap-versus-drag classification (M5.50).
enum RemoteVerticalSliderInteraction {
    /// Maximum touch travel in points still treated as a tap.
    static let dragThreshold: CGFloat = 6

    /// Returns `true` when touch travel reaches the drag threshold.
    static func isDrag(translation: CGSize, threshold: CGFloat = dragThreshold) -> Bool {
        let dx = translation.width
        let dy = translation.height
        return (dx * dx + dy * dy).squareRoot() >= threshold
    }

    /// Returns `+1` for a tap in the upper half and `-1` for the lower half.
    /// `locationY` uses top-down coordinates; the exact midpoint maps to the
    /// lower half.
    static func tapStep(locationY: CGFloat, trackHeight: CGFloat) -> Int {
        locationY < trackHeight / 2 ? 1 : -1
    }
}

/// Custom vertical capsule slider for Brightness and Volume with Liquid Glass
/// track, bottom-anchored accent fill, crisp thumb indicator, and VoiceOver
/// +/- 5% adjustment. When `lowerSystemImage` and `onStep` are provided, the
/// track is split into upper and lower halves with centered icons and tap
/// zones that step the value by +/- 1 (M5.50).
struct RemoteVerticalSlider: View {
    let title: LocalizedStringKey
    let systemImage: String
    var lowerSystemImage: String? = nil
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...100
    let identifier: String
    let accessibilityHint: LocalizedStringKey
    let theme: RemoteiOSTheme
    var isEnabled: Bool = true
    var width: CGFloat = 52
    var height: CGFloat = 236
    var onEditingChanged: (Bool) -> Void
    var onAdjust: (Int) -> Void
    var onStep: ((Int) -> Void)? = nil

    @State private var isDragging = false

    private var span: Double {
        max(1, range.upperBound - range.lowerBound)
    }

    private var normalizedValue: CGFloat {
        CGFloat(min(max((value - range.lowerBound) / span, 0), 1))
    }

    private var displayValue: Int {
        Int(min(max(value.rounded(), range.lowerBound), range.upperBound))
    }

    var body: some View {
        VStack(spacing: RemoteiOSSpacing.xs) {
            Text(verbatim: "\(displayValue)")
                .font(RemoteiOSTypography.numericCaption)
                .foregroundStyle(theme.colors.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(minWidth: width, minHeight: 18)
                .zIndex(2)
                .accessibilityHidden(true)

            sliderTrack
                .frame(width: width, height: height)
                .clipShape(Capsule())
                .zIndex(1)
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: "\(displayValue)%"))
        .accessibilityHint(Text(accessibilityHint))
        .accessibilityIdentifier(identifier)
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            switch direction {
            case .increment:
                onAdjust(5)
            case .decrement:
                onAdjust(-5)
            @unknown default:
                break
            }
        }
    }

    private var sliderTrack: some View {
        let trackShape = Capsule()
        let isDark = theme.colorScheme == .dark
        let trackBacking = theme.colors.elevatedFill.opacity(isDark ? 0.30 : 0.42)
        let borderColor = theme.colors.separator.opacity(isDark ? 0.55 : 0.45)
        let dividerColor = theme.colors.separator
        let dividerThickness: CGFloat = theme.contrast == .increased ? 1.5 : 1
        let iconColor: Color = normalizedValue > 0.82 ? theme.colors.primaryText : (isDark ? theme.colors.primaryText : theme.colors.secondaryText)
        let upperIconColor: Color = isDark || normalizedValue >= 0.75
            ? theme.colors.primaryText
            : theme.colors.secondaryText
        let lowerIconColor: Color = isDark || normalizedValue >= 0.25
            ? theme.colors.primaryText
            : theme.colors.secondaryText

        return GeometryReader { proxy in
            let trackHeight = proxy.size.height
            let fillHeight = max(0, trackHeight * normalizedValue)
            let thumbHeight: CGFloat = 4
            let thumbWidth = max(16, proxy.size.width * 0.44)
            let thumbBottomInset = min(
                max(fillHeight - 10, 8),
                max(8, trackHeight - thumbHeight - 8)
            )

            ZStack(alignment: .bottom) {
                // Native Liquid Glass track responds directly to the system
                // Liquid Glass Tinted ↔ Clear setting (M4.30).
                trackShape
                    .fill(trackBacking)
                    .remoteGlass(.glassControl, in: trackShape)

                // Accent fill growing from the bottom inside the capsule.
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                theme.accentColor.opacity(isDark ? 0.72 : 0.62),
                                theme.accentColor.opacity(isDark ? 0.45 : 0.38)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: fillHeight)
                    .animation(isDragging ? nil : .smooth(duration: 0.16), value: normalizedValue)

                // Midpoint divider for the split-half Volume slider (M5.50).
                if lowerSystemImage != nil {
                    Rectangle()
                        .fill(dividerColor)
                        .frame(
                            width: max(0, proxy.size.width - RemoteiOSSpacing.sm),
                            height: dividerThickness
                        )
                        .position(x: proxy.size.width / 2, y: trackHeight / 2)
                        .accessibilityHidden(true)
                }

                Capsule()
                    .fill(theme.colors.primaryText.opacity(isDark ? 0.82 : 0.72))
                    .frame(width: thumbWidth, height: thumbHeight)
                    .padding(.bottom, thumbBottomInset)
                    .accessibilityHidden(true)

                if let lowerSystemImage {
                    // Centered speaker icons in equal upper and lower halves (M5.50).
                    VStack(spacing: 0) {
                        Image(systemName: systemImage)
                            .font(RemoteiOSTypography.subheadline.weight(.semibold))
                            .foregroundStyle(upperIconColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Image(systemName: lowerSystemImage)
                            .font(RemoteiOSTypography.subheadline.weight(.semibold))
                            .foregroundStyle(lowerIconColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
                } else {
                    // Icon positioned in the top portion of the slider (M5.35).
                    VStack {
                        Image(systemName: systemImage)
                            .font(RemoteiOSTypography.subheadline.weight(.semibold))
                            .foregroundStyle(iconColor)
                            .padding(.top, RemoteiOSSpacing.md)
                        Spacer(minLength: 0)
                    }
                    .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .clipShape(trackShape)
            .overlay {
                trackShape
                    .stroke(borderColor, lineWidth: theme.contrast == .increased ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(trackShape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        if onStep != nil {
                            // Split-half tap zones (M5.50): defer drag updates
                            // until the touch moves beyond the tap threshold.
                            guard isDragging
                                || RemoteVerticalSliderInteraction.isDrag(translation: gesture.translation)
                            else { return }
                        }
                        if !isDragging {
                            isDragging = true
                            onEditingChanged(true)
                        }
                        updateValue(for: gesture.location.y, trackHeight: trackHeight)
                    }
                    .onEnded { gesture in
                        guard isEnabled else { return }
                        if let onStep, !isDragging {
                            // Quick tap without meaningful drag: step +/- 1
                            // without jumping to the tapped location or
                            // firing the drag-release callback.
                            onStep(
                                RemoteVerticalSliderInteraction.tapStep(
                                    locationY: gesture.location.y,
                                    trackHeight: trackHeight
                                )
                            )
                            return
                        }
                        updateValue(for: gesture.location.y, trackHeight: trackHeight)
                        isDragging = false
                        onEditingChanged(false)
                    }
            )
        }
    }

    private func updateValue(for locationY: CGFloat, trackHeight: CGFloat) {
        let fraction = 1 - min(max(locationY / max(1, trackHeight), 0), 1)
        value = (range.lowerBound + Double(fraction) * span).rounded()
    }
}

// MARK: - Corner quick-buttons

/// Single 44×44 corner quick-button (M5.68) exposing the four TV color keys
/// through a native SwiftUI `Menu` (R/G/Y/B) instead of the legacy wide row.
struct RemoteColorKeysMenuButton: View {
    @Environment(WebOSStore.self) private var store

    let theme: RemoteiOSTheme
    let isEnabled: Bool

    var body: some View {
        Menu {
            colorKeyItem(
                command: .colorRed,
                identifier: "remote.color.red",
                label: "Red",
                swatch: theme.colors.keyRed
            )
            colorKeyItem(
                command: .colorGreen,
                identifier: "remote.color.green",
                label: "Green",
                swatch: theme.colors.keyGreen
            )
            colorKeyItem(
                command: .colorYellow,
                identifier: "remote.color.yellow",
                label: "Yellow",
                swatch: theme.colors.keyYellow
            )
            colorKeyItem(
                command: .colorBlue,
                identifier: "remote.color.blue",
                label: "Blue",
                swatch: theme.colors.keyBlue
            )
        } label: {
            RemoteColorSwatchGlyph(theme: theme)
                .frame(
                    width: RemoteiOSLayout.minimumHitTarget,
                    height: RemoteiOSLayout.minimumHitTarget
                )
                .contentShape(Circle())
                .remoteGlass(.glassControl, in: Circle())
        }
        .contentShape(Circle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Color Keys"))
        .accessibilityHint(Text("Opens the TV color keys"))
        .accessibilityIdentifier("remote.colorMenu")
    }

    private func colorKeyItem(
        command: RemoteCommand,
        identifier: String,
        label: LocalizedStringKey,
        swatch: Color
    ) -> some View {
        Button {
            Task {
                _ = await store.sendCommand(command)
            }
        } label: {
            Label {
                Text(label)
            } icon: {
                Image(systemName: "circle.fill")
                    .foregroundStyle(swatch)
            }
        }
        .accessibilityIdentifier(identifier)
    }
}

/// 2×2 R/G/Y/B swatch glyph rendered directly inside the quick-button glass
/// (no nested glass effect).
private struct RemoteColorSwatchGlyph: View {
    let theme: RemoteiOSTheme

    private let dotSize: CGFloat = 9
    private let dotSpacing: CGFloat = 3

    var body: some View {
        VStack(spacing: dotSpacing) {
            HStack(spacing: dotSpacing) {
                swatch(theme.colors.keyRed)
                swatch(theme.colors.keyGreen)
            }
            HStack(spacing: dotSpacing) {
                swatch(theme.colors.keyYellow)
                swatch(theme.colors.keyBlue)
            }
        }
        .accessibilityHidden(true)
    }

    private func swatch(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: dotSize, height: dotSize)
            .overlay {
                Circle()
                    .stroke(theme.colors.primaryText.opacity(0.28), lineWidth: 1)
            }
    }
}

/// Compact anchored numeric keypad shown from the Remote deck's corner `123`
/// quick-button (M5.69). Preserves the existing digit/list/enter identifiers
/// and keeps every key at least 44×44pt.
struct RemoteNumericKeypadPopover: View {
    let theme: RemoteiOSTheme
    let isEnabled: Bool
    let onDismiss: () -> Void

    private let cellSize: CGFloat = 48
    private let spacing: CGFloat = RemoteiOSSpacing.sm

    var body: some View {
        VStack(spacing: RemoteiOSSpacing.sm) {
            HStack(spacing: RemoteiOSSpacing.sm) {
                Text("Numeric Keypad")
                    .font(RemoteiOSTypography.headline)
                    .foregroundStyle(theme.colors.primaryText)
                Spacer(minLength: RemoteiOSSpacing.sm)
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(RemoteiOSTypography.subheadline.weight(.semibold))
                        .foregroundStyle(theme.colors.primaryText)
                        .frame(
                            width: RemoteiOSLayout.minimumHitTarget,
                            height: RemoteiOSLayout.minimumHitTarget
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(RemoteGlassButtonStyle(token: .glassControl, shape: Circle()))
                .contentShape(Circle())
                .accessibilityLabel(Text("Close Numeric Keypad"))
                .accessibilityHint(Text("Closes the numeric keypad"))
                .accessibilityIdentifier("remote.numericKeypad.close")
            }

            keypadGrid
        }
        .padding(RemoteiOSSpacing.md)
    }

    private var keypadGrid: some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            VStack(spacing: spacing) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: spacing) {
                        ForEach(1...3, id: \.self) { column in
                            let digit = row * 3 + column
                            digitButton(digit)
                        }
                    }
                }
                HStack(spacing: spacing) {
                    RemoteCommandButton(
                        command: .list,
                        identifier: "remote.numeric.list",
                        accessibilityLabel: "Channel List",
                        accessibilityHint: "Opens the channel list on the TV",
                        theme: theme,
                        glass: .glassControl,
                        systemImage: "list.bullet",
                        width: cellSize,
                        height: cellSize,
                        isEnabled: isEnabled
                    )
                    digitButton(0)
                    RemoteCommandButton(
                        command: .ok,
                        identifier: "remote.digit.enter",
                        accessibilityLabel: "Enter",
                        accessibilityHint: "Confirms the entry on the TV",
                        theme: theme,
                        glass: .glassPrimary,
                        systemImage: "return",
                        width: cellSize,
                        height: cellSize,
                        isEnabled: isEnabled
                    )
                }
            }
        }
        .hardwareClusterLayout()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Numeric Keypad"))
    }

    private func digitButton(_ digit: Int) -> some View {
        RemoteCommandButton(
            command: .digit(digit),
            identifier: "remote.digit.\(digit)",
            accessibilityLabel: "Digit \(digit)",
            accessibilityHint: "Enters \(digit) on the TV",
            theme: theme,
            glass: .glassControl,
            text: LocalizedStringKey(String(digit)),
            width: cellSize,
            height: cellSize,
            isEnabled: isEnabled
        )
    }
}

// MARK: - Glass action button

/// Full-width pill-shaped glass button used for connection and power actions.
struct RemoteActionButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let identifier: String
    let hint: LocalizedStringKey
    let glass: GlassToken
    let theme: RemoteiOSTheme
    var isLoading: Bool = false
    var isEnabled: Bool = true
    let action: () -> Void

    @State private var pressTick = 0

    var body: some View {
        Button {
            guard isEnabled else { return }
            pressTick &+= 1
            action()
        } label: {
            Label {
                Text(title)
            } icon: {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: systemImage)
                }
            }
            .labelStyle(.titleAndIcon)
            .font(RemoteiOSTypography.headline)
            .foregroundStyle(theme.colors.primaryText)
            .multilineTextAlignment(.center)
            .padding(.horizontal, RemoteiOSSpacing.lg)
            .padding(.vertical, RemoteiOSSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: RemoteiOSLayout.minimumHitTarget)
            .contentShape(RemoteiOSShape.concentric)
        }
        .buttonStyle(RemoteGlassButtonStyle(token: glass, isEnabled: isEnabled))
        .contentShape(RemoteiOSShape.concentric)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }
}

// MARK: - Icon-only glass button

/// Compact icon-only glass action for persistent chrome such as TV Manager.
struct RemoteIconActionButton: View {
    let systemImage: String
    let accessibilityLabel: LocalizedStringKey
    let hint: LocalizedStringKey
    let identifier: String
    let glass: GlassToken
    let theme: RemoteiOSTheme
    let action: () -> Void

    @State private var pressTick = 0

    var body: some View {
        Button {
            pressTick &+= 1
            action()
        } label: {
            Image(systemName: systemImage)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
                .frame(
                    minWidth: RemoteiOSLayout.minimumHitTarget,
                    minHeight: RemoteiOSLayout.minimumHitTarget
                )
                .contentShape(RemoteiOSShape.concentric)
                .accessibilityHidden(true)
        }
        .buttonStyle(RemoteGlassButtonStyle(token: glass))
        .contentShape(RemoteiOSShape.concentric)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: pressTick)
    }
}

// MARK: - Adaptive action row

/// Lays out glass action buttons side by side, or vertically at accessibility
/// text sizes so labels remain readable without truncation.
struct RemoteAdaptiveActionRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: RemoteiOSLayout.glassClusterSpacing))
            : AnyLayout(HStackLayout(spacing: RemoteiOSLayout.glassClusterSpacing))
        layout {
            content
        }
    }
}
