import SwiftUI
import CaboEngine

// MARK: - Palette

/// Every color the UI uses, by role. Views read it from the environment (`\.palette`).
///
/// The look is "Midnight Table": a dark room, an oval felt table on a leather rail with gold trim, navy card
/// backs with gold trim, and one flat gold accent.
struct Palette {
    let isDark: Bool
    /// The room around the table.
    let roomCenter: Color
    let roomEdge: Color
    /// The felt, from its lit center out to its edge.
    let feltLight: Color
    let feltMid: Color
    let feltDark: Color
    let rail: Color
    let railTrim: Color
    let text: Color
    let secondaryText: Color
    /// Panels on the room: your hand's tray, lobby rows, sheets.
    let surface: Color
    let surfaceStroke: Color
    let surfaceShadow: Color
    /// Popovers over the table (opening peek, results).
    let overlaySurface: Color
    let accent: Color
    /// Text and icons on an accent-filled button.
    let onAccent: Color
    /// Secondary buttons and chips.
    let secondaryFill: Color
    /// Card highlight rings.
    let target: Color
    let picked: Color
    let lastMove: Color
    let success: Color
    let failure: Color
    let badge: Color
    let cardBackTop: Color
    let cardBackBottom: Color
    let cardBackTrim: Color
    let cardFace: Color
    let cardEdge: Color
    let cardInk: Color
    let cardRed: Color
    let emptySlot: Color
}

extension Palette {
    static let midnightTable = Palette(
        isDark: true,
        roomCenter: Color(hex: 0x102119), roomEdge: Color(hex: 0x070E0B),
        feltLight: Color(hex: 0x1F7550), feltMid: Color(hex: 0x145236), feltDark: Color(hex: 0x0D3A27),
        rail: Color(hex: 0x1C1712), railTrim: Color(hex: 0xF2B544).opacity(0.35),
        text: Color(hex: 0xF5F5F2), secondaryText: Color(hex: 0xF5F5F2).opacity(0.66),
        surface: Color(hex: 0x0F1814), surfaceStroke: .white.opacity(0.07), surfaceShadow: .black.opacity(0.35),
        overlaySurface: Color(hex: 0x111A16),
        accent: Color(hex: 0xF2B544), onAccent: Color(hex: 0x1A1205), secondaryFill: Color(hex: 0x16201B),
        target: Color(hex: 0xF2B544), picked: Color(hex: 0x5EEAD4), lastMove: Color(hex: 0x9BB7FF),
        success: Color(hex: 0x5BE49B), failure: Color(hex: 0xFF6B6B), badge: Color(hex: 0xE5484D),
        cardBackTop: Color(hex: 0x22305F), cardBackBottom: Color(hex: 0x141C3B), cardBackTrim: Color(hex: 0xF2B544).opacity(0.6),
        cardFace: .white, cardEdge: .black.opacity(0.08), cardInk: Color(hex: 0x15171C), cardRed: Color(hex: 0xD7263D),
        emptySlot: .white.opacity(0.2)
    )
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette.midnightTable
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum Theme {
    /// SF Pro at a text style, so it scales with Dynamic Type.
    static func font(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style).weight(weight)
    }
}

// MARK: - Room and table

/// The dark room, a little lighter where the table stands.
struct AppBackground: View {
    @Environment(\.palette) private var palette

    var body: some View {
        RadialGradient(colors: [palette.roomCenter, palette.roomEdge], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 560)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

/// The oval felt table: felt with a lit center, a soft inner shadow, a leather rail and a thin gold trim.
struct FeltTable: ViewModifier {
    @Environment(\.palette) private var palette
    static let railWidth: CGFloat = 9

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { geo in
                let size = geo.size
                let corner = CGSize(width: min(size.width * 0.34, 130), height: min(size.height * 0.38, 120))
                let rail = FeltTable.railWidth
                let outer = CGSize(width: corner.width + rail, height: corner.height + rail)
                let felt = RoundedRectangle(cornerSize: corner, style: .continuous)
                ZStack {
                    RoundedRectangle(cornerSize: outer, style: .continuous)
                        .fill(palette.rail)
                        .overlay(RoundedRectangle(cornerSize: outer, style: .continuous).stroke(palette.railTrim, lineWidth: 1))
                        .padding(-rail)
                        .shadow(color: .black.opacity(0.6), radius: 20, y: 12)
                    felt.fill(RadialGradient(
                        colors: [palette.feltLight, palette.feltMid, palette.feltDark],
                        center: UnitPoint(x: 0.5, y: 0.45),
                        startRadius: 0,
                        endRadius: max(size.width, size.height) * 0.62
                    ))
                    // Inner shadow where the felt meets the rail.
                    felt.stroke(Color.black.opacity(0.5), lineWidth: 26)
                        .blur(radius: 16)
                        .clipShape(felt)
                }
            }
        )
    }
}

extension View {
    func feltTable() -> some View { modifier(FeltTable()) }
}

/// The bubble's backdrop: the room with the felt glowing on the left, where the cards are.
struct BubbleBackground: View {
    @Environment(\.palette) private var palette

    var body: some View {
        RadialGradient(
            colors: [Color(hex: 0x1A5A3D), Color(hex: 0x0D2A1E), palette.roomEdge],
            center: UnitPoint(x: 0.25, y: 0.5),
            startRadius: 0,
            endRadius: 260
        )
    }
}

/// "Cambio" with a small mark: a navy card back behind a white card.
struct Wordmark: View {
    @Environment(\.palette) private var palette
    var size: CGFloat = 22

    var body: some View {
        HStack(spacing: size * 0.34) {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                    .fill(LinearGradient(colors: [palette.cardBackTop, palette.cardBackBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.12, style: .continuous).stroke(palette.accent.opacity(0.7), lineWidth: 1))
                    .frame(width: size * 0.62, height: size * 0.86)
                    .rotationEffect(.degrees(-12))
                    .offset(x: -size * 0.12)
                RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                    .fill(palette.cardFace)
                    .frame(width: size * 0.62, height: size * 0.86)
                    .overlay(Text("♦").font(.system(size: size * 0.42)).foregroundColor(palette.cardRed))
                    .rotationEffect(.degrees(8))
                    .offset(x: size * 0.1)
            }
            .frame(width: size * 0.95, height: size)
            Text("Cambio")
                .font(.system(size: size, weight: .semibold))
                .tracking(-0.3)
                .foregroundColor(palette.text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cambio")
    }
}

// MARK: - Surfaces

extension View {
    /// A panel on the background: a quiet fill with a hairline border (and a soft shadow in light mode).
    func surface(cornerRadius: CGFloat = 16) -> some View {
        modifier(Surface(cornerRadius: cornerRadius))
    }

    /// An accent ring that slowly breathes, for whoever's turn it is.
    func turnGlow(_ active: Bool, cornerRadius: CGFloat) -> some View {
        modifier(TurnGlow(active: active, cornerRadius: cornerRadius))
    }
}

private struct Surface: ViewModifier {
    @Environment(\.palette) private var palette
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(palette.surface)
                    .shadow(color: palette.surfaceShadow, radius: 14, y: 4)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(palette.surfaceStroke, lineWidth: 1)
            )
    }
}

private struct TurnGlow: ViewModifier {
    let active: Bool
    let cornerRadius: CGFloat
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bright = false

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(palette.accent.opacity(active ? (bright ? 1 : 0.5) : 0), lineWidth: 1.5)
            )
            .shadow(color: palette.accent.opacity(active ? (bright ? 0.45 : 0.15) : 0), radius: bright ? 14 : 6)
            .onAppear { startBreathing() }
            .onChange(of: active) { _ in startBreathing() }
    }

    private func startBreathing() {
        guard active, !reduceMotion else {
            bright = active
            return
        }
        bright = false
        withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
            bright = true
        }
    }
}

// MARK: - Buttons

/// A solid, flat button. Primary is filled with the accent; secondary is a quiet tint.
struct AppButtonStyle: ButtonStyle {
    var primary = false
    /// Stretch to the available width, for a screen's main call to action.
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, primary: primary, fullWidth: fullWidth)
    }

    private struct StyledButton: View {
        @Environment(\.palette) private var palette
        @Environment(\.isEnabled) private var isEnabled
        let configuration: Configuration
        let primary: Bool
        let fullWidth: Bool

        var body: some View {
            configuration.label
                .font(Theme.font(.body, .semibold))
                .lineLimit(1)
                .padding(.horizontal, 20)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: fullWidth ? 52 : 48)
                .foregroundColor(primary ? palette.onAccent : palette.text)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(primary ? palette.accent : palette.secondaryFill)
                )
                .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.4)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
        }
    }
}

/// Icon-over-label tile for the action bar. Tiles share the row equally.
struct ActionTileStyle: ButtonStyle {
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        Tile(configuration: configuration, primary: primary)
    }

    private struct Tile: View {
        @Environment(\.palette) private var palette
        let configuration: Configuration
        let primary: Bool

        var body: some View {
            configuration.label
                .labelStyle(TileLabelStyle())
                .frame(maxWidth: .infinity, minHeight: 58)
                .foregroundColor(primary ? palette.onAccent : palette.text)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(primary ? palette.accent : palette.secondaryFill)
                )
                .opacity(configuration.isPressed ? 0.82 : 1)
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
        }
    }
}

private struct TileLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 5) {
            configuration.icon
                .font(.system(size: 17, weight: .medium))
            configuration.title
                .font(Theme.font(.caption, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
    }
}

/// Small "Cambio" badge for the player who called it.
struct CaboBadge: View {
    @Environment(\.palette) private var palette

    var body: some View {
        Text("Cambio")
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.badge))
            .foregroundColor(.white)
    }
}

/// A short message that floats over the table, e.g. "Stacked the 9♥".
struct Toast: View {
    @Environment(\.palette) private var palette
    let text: String
    let tone: Tone

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(color)
            Text(text)
                .font(Theme.font(.subheadline, .semibold))
                .foregroundColor(palette.text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(palette.surfaceStroke, lineWidth: 1))
        .shadow(color: .black.opacity(palette.isDark ? 0.4 : 0.12), radius: 12, y: 4)
    }

    private var icon: String {
        switch tone {
        case .success: return "checkmark.circle.fill"
        case .failure: return "xmark.circle.fill"
        case .info: return "info.circle.fill"
        }
    }

    private var color: Color {
        switch tone {
        case .success: return palette.success
        case .failure: return palette.failure
        case .info: return palette.accent
        }
    }
}

/// Side-to-side shake, for a wrong guess. Animate `shakes` up by 1 for one shake.
struct Shake: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(shakes * .pi * 4), y: 0))
    }
}

/// Lays children out in rows, wrapping when a row is full. Each row is centered.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(maxWidth: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map { $0.width }.max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(maxWidth: bounds.width, subviews: subviews) {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let widthWithItem = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if widthWithItem > maxWidth && !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
