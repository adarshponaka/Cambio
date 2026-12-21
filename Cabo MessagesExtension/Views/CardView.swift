import SwiftUI
import CaboEngine

/// A playing card: face up, face down, or an empty slot outline. Turning face up or down plays a 3D flip,
/// after `flipDelay` seconds.
struct CardView: View {
    let face: SlotFace
    let width: CGFloat
    var highlight: SlotHighlight = .none
    var dimmed = false
    var flipDelay: Double = 0

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The last card shown face up, so the first half of a flip back down still shows it.
    @State private var lastCard: Card?

    private var height: CGFloat { width * 1.4 }
    private var corner: CGFloat { width * 0.13 }

    private var faceUpCard: Card? {
        if case .up(let card) = face { return card }
        return nil
    }

    var body: some View {
        ZStack {
            if case .empty = face {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(palette.emptySlot, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            } else {
                FlipCard(angle: faceUpCard == nil ? 180 : 0) {
                    if let card = faceUpCard ?? lastCard {
                        CardFace(card: card, width: width)
                    } else {
                        CardBack(width: width)
                    }
                } back: {
                    CardBack(width: width)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.42).delay(flipDelay), value: faceUpCard)
                .shadow(color: .black.opacity(dimmed ? 0 : (palette.isDark ? 0.35 : 0.14)), radius: width * 0.06, y: width * 0.035)
            }
        }
        .frame(width: width, height: height)
        .overlay(ring)
        .shadow(color: glowColor, radius: highlight == .none ? 0 : 8)
        .opacity(dimmed ? 0.35 : 1)
        .onAppear { if let card = faceUpCard { lastCard = card } }
        .onChange(of: faceUpCard) { card in
            if let card = card { lastCard = card }
        }
    }

    @ViewBuilder private var ring: some View {
        switch highlight {
        case .none:
            EmptyView()
        case .target:
            RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(palette.target, lineWidth: 2.5)
        case .picked:
            RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(palette.picked, lineWidth: 3)
        case .lastMove:
            RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(palette.lastMove, lineWidth: 2.5)
        }
    }

    private var glowColor: Color {
        switch highlight {
        case .none: return .clear
        case .target: return palette.target.opacity(0.6)
        case .picked: return palette.picked.opacity(0.7)
        case .lastMove: return palette.lastMove.opacity(0.7)
        }
    }
}

// MARK: - Moving cards

private struct CardNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// When set, cards with the same id glide between places on the table instead of popping.
    var cardNamespace: Namespace.ID? {
        get { self[CardNamespaceKey.self] }
        set { self[CardNamespaceKey.self] = newValue }
    }
}

/// A card that keeps its identity as it moves around the table: from the deck to your hand, from a slot to the
/// discard pile, between players. It scales smoothly between the sizes of the places it travels through.
/// Only positions are shared, never faces, so this reveals nothing a player couldn't see at a real table.
struct TravelCard: View {
    let id: Int?
    let face: SlotFace
    let width: CGFloat
    var highlight: SlotHighlight = .none
    var dimmed = false
    var flipDelay: Double = 0

    @Environment(\.cardNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let card = ScaledCard(face: face, width: width, highlight: highlight, dimmed: dimmed, flipDelay: flipDelay)
        if let id = id, let namespace = namespace, !reduceMotion {
            card
                .matchedGeometryEffect(id: id, in: namespace)
                .frame(width: width, height: width * 1.4)
        } else {
            card.frame(width: width, height: width * 1.4)
        }
    }
}

/// Draws the card at `width` and scales it to whatever frame it's given, so size changes in flight stay crisp.
private struct ScaledCard: View {
    let face: SlotFace
    let width: CGFloat
    let highlight: SlotHighlight
    let dimmed: Bool
    let flipDelay: Double

    var body: some View {
        GeometryReader { geo in
            CardView(face: face, width: width, highlight: highlight, dimmed: dimmed, flipDelay: flipDelay)
                .scaleEffect(geo.size.width / width)
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

// MARK: - Faces

/// Rotates around the vertical axis. 0° shows the front, 180° the back; the swap happens edge-on at 90°.
private struct FlipCard<Front: View, Back: View>: View, Animatable {
    var angle: Double
    @ViewBuilder var front: () -> Front
    @ViewBuilder var back: () -> Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            if angle < 90 {
                front()
            } else {
                // Undo the mirror so the back reads the right way round.
                back().rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            }
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }
}

private struct CardFace: View {
    @Environment(\.palette) private var palette
    let card: Card
    let width: CGFloat

    var body: some View {
        let color = card.isRed ? palette.cardRed : palette.cardInk
        let corner = width * 0.13
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous).fill(palette.cardFace)
            RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(palette.cardEdge, lineWidth: 1)

            if card.isJoker {
                joker(color)
            } else if width >= 48 {
                center(color)
                // One upright index only: a rotated 9 in the other corner reads as a 6.
                cornerIndex(color)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(width * 0.08)
            } else {
                VStack(spacing: -width * 0.04) {
                    Text(card.rankName).font(.system(size: width * 0.38, weight: .semibold))
                    Text(card.symbol).font(.system(size: width * 0.32))
                }
                .foregroundColor(color)
            }

            if card.value <= 0 && width >= 40 {
                // Red Kings (−1) and Jokers (0) score differently from what's printed. A small hint so players
                // don't have to remember. (Too cramped on tiny cards.)
                Text(Points.text(card.value))
                    .font(.system(size: max(9, width * 0.15), weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, width * 0.05)
                    .background(Capsule().fill(color))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(width * 0.07)
            }
        }
    }

    /// A big star, with JOKER spelled down the corner on larger cards.
    @ViewBuilder private func joker(_ color: Color) -> some View {
        if width >= 48 {
            Image(systemName: "star.fill")
                .font(.system(size: width * 0.4))
                .foregroundColor(color)
                .offset(x: width * 0.07, y: width * 0.04)
            VStack(spacing: -width * 0.035) {
                ForEach(Array("JOKER".enumerated()), id: \.offset) { _, letter in
                    Text(String(letter))
                }
            }
            .font(.system(size: width * 0.13, weight: .bold))
            .foregroundColor(color)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, width * 0.09)
            .padding(.top, width * 0.07)
        } else {
            VStack(spacing: width * 0.04) {
                Image(systemName: "star.fill").font(.system(size: width * 0.36))
                Text("JOKER")
                    .font(.system(size: width * 0.17, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .foregroundColor(color)
            .padding(.horizontal, width * 0.06)
        }
    }

    @ViewBuilder private func center(_ color: Color) -> some View {
        switch card.rank {
        case 11, 12, 13:
            // Court cards: a tinted panel with the letter, so they stand apart from number cards at a glance.
            ZStack {
                RoundedRectangle(cornerRadius: width * 0.07, style: .continuous)
                    .fill(color.opacity(0.08))
                VStack(spacing: -width * 0.03) {
                    Text(card.rankName)
                        .font(.system(size: width * 0.4, weight: .semibold))
                    Text(card.symbol)
                        .font(.system(size: width * 0.19))
                }
                .foregroundColor(color)
            }
            .padding(.top, width * 0.28)
            .padding(.bottom, width * 0.12)
            .padding(.horizontal, width * 0.16)
        case 1:
            Text(card.symbol)
                .font(.system(size: width * 0.6))
                .foregroundColor(color)
                .offset(y: width * 0.06)
        default:
            Text(card.symbol)
                .font(.system(size: width * 0.48))
                .foregroundColor(color)
                .offset(x: width * 0.06, y: width * 0.1)
        }
    }

    private func cornerIndex(_ color: Color) -> some View {
        VStack(spacing: -width * 0.02) {
            Text(card.rankName).font(.system(size: width * 0.26, weight: .semibold))
            Text(card.symbol).font(.system(size: width * 0.18))
        }
        .foregroundColor(color)
    }
}

/// Navy with a fine gold trim and a soft sheen, like the sample. No letters, so nothing reads backwards mid-flip.
private struct CardBack: View {
    @Environment(\.palette) private var palette
    let width: CGFloat

    var body: some View {
        let corner = width * 0.13
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [palette.cardBackTop, palette.cardBackBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: corner * 0.6, style: .continuous)
                .stroke(palette.cardBackTrim, lineWidth: max(0.8, width * 0.016))
                .padding(max(2.5, width * 0.075))
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.10), .clear], startPoint: .top, endPoint: .center))
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        }
    }
}
