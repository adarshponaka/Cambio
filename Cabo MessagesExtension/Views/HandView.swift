import SwiftUI
import CaboEngine

/// One player's cards in the column-major 2-row grid: column c holds slot 2c on top and 2c+1 below.
struct HandView: View {
    let table: TableModel
    let player: Int
    let cardWidth: CGFloat
    var spacing: CGFloat = 6

    var body: some View {
        let players = table.displayState.players
        let count = players.indices.contains(player) ? players[player].hand.count : 0
        HStack(spacing: spacing) {
            ForEach(0..<HandLayout.columnCount(slotCount: count), id: \.self) { column in
                VStack(spacing: spacing) {
                    ForEach(0..<2, id: \.self) { row in
                        let slot = HandLayout.slot(column: column, row: row)
                        if slot < count {
                            SlotView(table: table, ref: CardRef(p: player, s: slot), width: cardWidth)
                        } else {
                            Color.clear.frame(width: cardWidth, height: cardWidth * 1.4)
                        }
                    }
                }
            }
        }
    }
}

/// One slot: draws the card as the table model says and forwards taps.
struct SlotView: View {
    @EnvironmentObject var game: GameController
    @Environment(\.holdFaceDown) private var holdFaceDown
    @Environment(\.undealtSlots) private var undealtSlots
    let table: TableModel
    let ref: CardRef
    let width: CGFloat
    @State private var shakes: CGFloat = 0

    var body: some View {
        var face = table.face(at: ref)
        if holdFaceDown, case .up = face { face = .down }
        let highlight = table.highlight(at: ref)
        // At game over, cards flip one player at a time, left to right.
        let flipDelay = table.step == .finished ? Double(ref.p) * 0.14 + Double(ref.s) * 0.05 : 0
        let isGuess = table.shownGuess == ref
        return Group {
            if undealtSlots.contains(ref) {
                // Still in the dealer's hand.
                Color.clear
            } else {
                let cardID = table.displayState.card(at: ref)?.id
                TravelCard(
                    id: cardID,
                    face: face,
                    width: width,
                    highlight: highlight,
                    dimmed: table.isDimmed(ref),
                    flipDelay: flipDelay
                )
                // A different card in this slot is a different view, so it flies in from where it came from.
                .id(cardID)
            }
        }
        .frame(width: width, height: width * 1.4)
        .modifier(Shake(shakes: shakes))
        .contentShape(Rectangle())
        .onTapGesture { game.tap(ref) }
        .onChange(of: isGuess) { guessed in
            if guessed { withAnimation(.linear(duration: 0.45)) { shakes += 1 } }
        }
        .accessibilityElement()
        .accessibilityLabel(label(for: face))
        .accessibilityAddTraits(highlight == .target ? .isButton : [])
    }

    /// "Your card, slot 2, face down"
    private func label(for face: SlotFace) -> String {
        let owner = ref.p == table.myIndex ? "Your card" : "\(table.displayState.name(ref.p))'s card"
        let content: String
        switch face {
        case .up(let card): content = card.spokenName
        case .down: content = "face down"
        case .empty: content = "empty"
        }
        return "\(owner), slot \(ref.s + 1), \(content)"
    }
}

private struct HoldFaceDownKey: EnvironmentKey {
    static let defaultValue = false
}

private struct UndealtSlotsKey: EnvironmentKey {
    static let defaultValue: Set<CardRef> = []
}

extension EnvironmentValues {
    /// Draw face-up cards face down for now (used to play the game-over reveal).
    var holdFaceDown: Bool {
        get { self[HoldFaceDownKey.self] }
        set { self[HoldFaceDownKey.self] = newValue }
    }

    /// Slots whose card hasn't been dealt yet in the opening deal animation.
    var undealtSlots: Set<CardRef> {
        get { self[UndealtSlotsKey.self] }
        set { self[UndealtSlotsKey.self] = newValue }
    }
}
