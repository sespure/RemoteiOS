// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import UIKit
import WebOSClient

/// Full-height interactive gesture surface with a static semantic fill, subtle
/// grid and corner ticks, a floating quick-action strip, and VoiceOver direct
/// interaction. The surface visual is never glass; only the quick-action strip
/// buttons use `.glassClearOverlay` inside one `GlassCluster`.
struct TouchpadGestureSurface: View {
    let connectionState: ConnectionState
    let isMuted: Bool
    let onPointerDelta: @MainActor (CGPoint) -> Void
    let onPointerEnd: @MainActor () -> Void
    let onTap: @MainActor () -> Void
    let onScrollDelta: @MainActor (CGPoint) -> Void
    let onScrollEnd: @MainActor () -> Void
    let onBack: @MainActor () -> Void
    let onHome: @MainActor () -> Void
    let onToggleMute: @MainActor () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @Environment(\.isCompactHeight) private var isCompactHeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isConnected: Bool {
        connectionState == .connected
    }

    private var minimumHeight: CGFloat {
        if dynamicTypeSize.isAccessibilitySize {
            return isCompactHeight ? 120 : 160
        }
        return isCompactHeight ? 160 : 220
    }

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        ZStack {
            gestureLayer(theme: theme)

            if !isConnected {
                connectionOverlay(theme: theme)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, RemoteiOSSpacing.xl)
                    .padding(.bottom, isCompactHeight ? RemoteiOSSpacing.xxl : RemoteiOSSpacing.huge)
                    .allowsHitTesting(false)
                    .remoteTransition()
            }

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                quickStrip(theme: theme)
                    .padding(.bottom, isCompactHeight ? RemoteiOSSpacing.sm : RemoteiOSSpacing.md)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minHeight: minimumHeight)
        .remoteAnimation(RemoteMotion.quick, value: isConnected)
    }

    // MARK: - Gesture layer

    private func gestureLayer(theme: RemoteiOSTheme) -> some View {
        ZStack {
            TouchpadSurfaceVisual(theme: theme)
            TouchpadGestureBridge(
                isEnabled: isConnected,
                onPointerDelta: onPointerDelta,
                onPointerEnd: onPointerEnd,
                onTap: onTap,
                onScrollDelta: onScrollDelta,
                onScrollEnd: onScrollEnd
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Touchpad surface"))
        .accessibilityHint(Text("Activate to control the pointer directly, or use the accessible controls below"))
        .accessibilityIdentifier("touchpad.surface")
        .accessibilityDirectTouch(true, options: .requiresActivation)
    }

    // MARK: - Connection overlay

    private var connectionMessage: LocalizedStringKey {
        switch connectionState {
        case .connected:
            return ""
        case .disconnected:
            return "Connect to your TV in Remote or TV Manager to use the touchpad."
        case .connecting:
            return "Connecting to the TV. Touchpad controls unlock once the session is ready."
        case .pairingPromptWaiting:
            return "Accept the pairing prompt on your TV to finish connecting."
        case .reconnecting:
            return "Reconnecting to the TV. Touchpad controls return once the session is restored."
        case .failed:
            return "The connection failed. Review the error above and try again."
        }
    }

    private func connectionOverlay(theme: RemoteiOSTheme) -> some View {
        let status = ShellConnectionStatus(connectionState: connectionState)
        let statusTint = status.tint(in: theme)
        return VStack(spacing: RemoteiOSSpacing.sm) {
            Image(systemName: "wifi.exclamationmark")
                .font(RemoteiOSTypography.title)
                .foregroundStyle(statusTint)
                .accessibilityHidden(true)
            Text(status.label)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(theme.colors.primaryText)
            Text(connectionMessage)
                .font(RemoteiOSTypography.footnote)
                .foregroundStyle(theme.colors.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .remoteCardSurface(padding: isCompactHeight ? RemoteiOSSpacing.md : RemoteiOSSpacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("touchpad.connectionHint")
    }

    // MARK: - Quick-action strip

    private var muteLabel: LocalizedStringKey {
        isMuted ? "Unmute" : "Mute"
    }

    private var muteHint: LocalizedStringKey {
        isMuted ? "Unmutes the TV" : "Mutes the TV"
    }

    private func quickStrip(theme: RemoteiOSTheme) -> some View {
        GlassCluster(spacing: RemoteiOSLayout.glassClusterSpacing) {
            TouchpadActionButton(
                systemImage: "chevron.backward",
                token: .glassClearOverlay,
                label: "Back",
                hint: "Goes back on the TV",
                identifier: "touchpad.quick.back",
                isEnabled: isConnected,
                action: onBack
            )
            TouchpadActionButton(
                systemImage: "house.fill",
                token: .glassClearOverlay,
                label: "Home",
                hint: "Opens the TV home screen",
                identifier: "touchpad.quick.home",
                isEnabled: isConnected,
                action: onHome
            )
            TouchpadActionButton(
                systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                token: .glassClearOverlay,
                label: muteLabel,
                hint: muteHint,
                identifier: "touchpad.quick.mute",
                isEnabled: isConnected,
                action: onToggleMute
            )
        }
        .hardwareClusterLayout()
    }
}

// MARK: - Surface visual

/// Static semantic fill with a subtle grid, corner ticks, and a center reticle.
/// Purely decorative and read by the surrounding surface accessibility element.
private struct TouchpadSurfaceVisual: View {
    let theme: RemoteiOSTheme

    var body: some View {
        let shape = RemoteiOSShape.card
        ZStack {
            shape.fill(theme.colors.cardFill.opacity(theme.colorScheme == .dark ? 0.94 : 0.92))

            Canvas { context, size in
                drawGrid(in: &context, size: size)
            }
            .clipShape(shape)
            .accessibilityHidden(true)

            Image(systemName: "scope")
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(theme.colors.tertiaryText.opacity(0.45))
                .accessibilityHidden(true)
        }
        .clipShape(shape)
        .overlay {
            shape.stroke(
                theme.cardBorderColor,
                lineWidth: theme.contrast == .increased ? 2 : 1
            )
        }
        .accessibilityHidden(true)
    }

    private func drawGrid(in context: inout GraphicsContext, size: CGSize) {
        let inset: CGFloat = 16
        guard size.width > inset * 2, size.height > inset * 2 else { return }

        let spacing: CGFloat = 32
        var gridPath = Path()

        var x = inset + spacing
        while x < size.width - inset {
            gridPath.move(to: CGPoint(x: x, y: inset))
            gridPath.addLine(to: CGPoint(x: x, y: size.height - inset))
            x += spacing
        }

        var y = inset + spacing
        while y < size.height - inset {
            gridPath.move(to: CGPoint(x: inset, y: y))
            gridPath.addLine(to: CGPoint(x: size.width - inset, y: y))
            y += spacing
        }

        context.stroke(gridPath, with: .color(theme.colors.separator), lineWidth: 1)

        let tick: CGFloat = 18
        let topLeft = (
            CGPoint(x: inset, y: inset + tick),
            CGPoint(x: inset, y: inset),
            CGPoint(x: inset + tick, y: inset)
        )
        let topRight = (
            CGPoint(x: size.width - inset - tick, y: inset),
            CGPoint(x: size.width - inset, y: inset),
            CGPoint(x: size.width - inset, y: inset + tick)
        )
        let bottomLeft = (
            CGPoint(x: inset, y: size.height - inset - tick),
            CGPoint(x: inset, y: size.height - inset),
            CGPoint(x: inset + tick, y: size.height - inset)
        )
        let bottomRight = (
            CGPoint(x: size.width - inset - tick, y: size.height - inset),
            CGPoint(x: size.width - inset, y: size.height - inset),
            CGPoint(x: size.width - inset, y: size.height - inset - tick)
        )

        var ticks = Path()
        for corner in [topLeft, topRight, bottomLeft, bottomRight] {
            ticks.move(to: corner.0)
            ticks.addLine(to: corner.1)
            ticks.addLine(to: corner.2)
        }

        context.stroke(
            ticks,
            with: .color(theme.accentColor.opacity(theme.contrast == .increased ? 0.95 : 0.8)),
            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        )
    }
}

// MARK: - Shared glass action button

/// Icon-only glass button with a 44pt hit target, full VoiceOver label/hint,
/// press haptic, and disabled styling. Applies its own `.remoteGlass` token and
/// is intended to live inside exactly one `GlassCluster`.
struct TouchpadActionButton: View {
    let systemImage: String
    let token: GlassToken
    let label: LocalizedStringKey
    let hint: LocalizedStringKey
    let identifier: String
    let isEnabled: Bool
    let action: @MainActor () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accentChoice) private var accentChoice
    @State private var feedbackTrigger = 0

    var body: some View {
        let theme = RemoteiOSTheme(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast,
            accent: accentChoice
        )
        Button {
            feedbackTrigger &+= 1
            action()
        } label: {
            Image(systemName: systemImage)
                .font(RemoteiOSTypography.headline)
                .foregroundStyle(isEnabled ? theme.colors.primaryText : theme.colors.tertiaryText)
                .frame(
                    width: RemoteiOSLayout.minimumHitTarget,
                    height: RemoteiOSLayout.minimumHitTarget
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .remoteHitTarget()
        .remoteGlass(token)
        .disabled(!isEnabled)
        .accessibilityLabel(Text(label))
        .accessibilityHint(Text(hint))
        .accessibilityIdentifier(identifier)
        .remoteSensoryFeedback(.press, trigger: feedbackTrigger)
        .remoteAnimation(RemoteMotion.quick, value: isEnabled)
    }
}

// MARK: - UIKit gesture bridge

/// Transparent UIKit bridge hosting three recognizers on one view:
/// one-finger pan (pointer move), two-finger pan (scroll), and one-finger tap
/// (click). All callbacks run on the main actor.
@MainActor
private struct TouchpadGestureBridge: UIViewRepresentable {
    let isEnabled: Bool
    let onPointerDelta: @MainActor (CGPoint) -> Void
    let onPointerEnd: @MainActor () -> Void
    let onTap: @MainActor () -> Void
    let onScrollDelta: @MainActor (CGPoint) -> Void
    let onScrollEnd: @MainActor () -> Void

    func makeUIView(context: Context) -> TouchpadGestureCatcherView {
        let view = TouchpadGestureCatcherView()
        configure(view)
        return view
    }

    func updateUIView(_ uiView: TouchpadGestureCatcherView, context: Context) {
        configure(uiView)
    }

    private func configure(_ view: TouchpadGestureCatcherView) {
        view.onPointerDelta = onPointerDelta
        view.onPointerEnd = onPointerEnd
        view.onTap = onTap
        view.onScrollDelta = onScrollDelta
        view.onScrollEnd = onScrollEnd
        view.setInteractionEnabled(isEnabled)
    }
}

@MainActor
private final class TouchpadGestureCatcherView: UIView {
    var onPointerDelta: (@MainActor (CGPoint) -> Void)?
    var onPointerEnd: (@MainActor () -> Void)?
    var onTap: (@MainActor () -> Void)?
    var onScrollDelta: (@MainActor (CGPoint) -> Void)?
    var onScrollEnd: (@MainActor () -> Void)?

    private let pointerPan = UIPanGestureRecognizer()
    private let scrollPan = UIPanGestureRecognizer()
    private let tapRecognizer = UITapGestureRecognizer()

    private var lastPointerTranslation: CGPoint = .zero
    private var lastScrollTranslation: CGPoint = .zero
    private var isPointerGestureActive = false
    private var isScrollGestureActive = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = true
        isAccessibilityElement = false
        configureRecognizers()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setInteractionEnabled(_ enabled: Bool) {
        guard isUserInteractionEnabled != enabled else { return }
        isUserInteractionEnabled = enabled
        if !enabled {
            resetPointerState()
            resetScrollState()
        }
    }

    private func configureRecognizers() {
        pointerPan.minimumNumberOfTouches = 1
        pointerPan.maximumNumberOfTouches = 1
        pointerPan.addTarget(self, action: #selector(handlePointerPan(_:)))
        addGestureRecognizer(pointerPan)

        scrollPan.minimumNumberOfTouches = 2
        scrollPan.maximumNumberOfTouches = 2
        scrollPan.addTarget(self, action: #selector(handleScrollPan(_:)))
        addGestureRecognizer(scrollPan)

        tapRecognizer.numberOfTapsRequired = 1
        tapRecognizer.numberOfTouchesRequired = 1
        tapRecognizer.addTarget(self, action: #selector(handleTap(_:)))
        addGestureRecognizer(tapRecognizer)
    }

    private func resetPointerState() {
        lastPointerTranslation = .zero
        isPointerGestureActive = false
        pointerPan.setTranslation(.zero, in: self)
    }

    private func resetScrollState() {
        lastScrollTranslation = .zero
        isScrollGestureActive = false
        scrollPan.setTranslation(.zero, in: self)
    }

    @objc private func handlePointerPan(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began:
            isPointerGestureActive = true
            lastPointerTranslation = .zero
        case .changed:
            guard isPointerGestureActive else { return }
            let translation = recognizer.translation(in: self)
            let delta = CGPoint(
                x: translation.x - lastPointerTranslation.x,
                y: translation.y - lastPointerTranslation.y
            )
            lastPointerTranslation = translation
            if delta.x != 0 || delta.y != 0 {
                onPointerDelta?(delta)
            }
        case .ended, .cancelled, .failed:
            let wasActive = isPointerGestureActive
            resetPointerState()
            if wasActive {
                onPointerEnd?()
            }
        default:
            break
        }
    }

    @objc private func handleScrollPan(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began:
            isScrollGestureActive = true
            lastScrollTranslation = .zero
        case .changed:
            guard isScrollGestureActive else { return }
            let translation = recognizer.translation(in: self)
            let delta = CGPoint(
                x: translation.x - lastScrollTranslation.x,
                y: translation.y - lastScrollTranslation.y
            )
            lastScrollTranslation = translation
            if delta.x != 0 || delta.y != 0 {
                onScrollDelta?(delta)
            }
        case .ended, .cancelled, .failed:
            let wasActive = isScrollGestureActive
            resetScrollState()
            if wasActive {
                onScrollEnd?()
            }
        default:
            break
        }
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        onTap?()
    }
}
