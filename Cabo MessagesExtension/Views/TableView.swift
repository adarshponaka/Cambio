import SwiftUI
import CaboEngine

/// The expanded game table, Midnight Table style: a slim top bar, then an oval felt table with the opponents'
/// seats and the deck / discard / drawn card, then your hand on its tray and the action bar. Cards keep their
/// identity across the table so they glide when they move, and card sizes adapt to the space Messages gives us
/// so everything fits without scrolling.
struct TableView: View {
    @EnvironmentObject var game: GameController
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var cardSpace

    /// Opening a finished game: start face down, then flip everything up.
    @State private var holdReveal = false
    /// The results panel waits until the cards have flipped.
    @State private var resultsReady = false
    /// During the opening deal: how many cards have landed so far.
    @State private var dealt: Int?
    @State private var dealToken = UUID()

    private var isFinished: Bool { game.table?.step == .finished }

    var body: some View {
        if let table = game.table {
            let order = dealOrder(table)
            let undealt = dealt.map { Set(order.dropFirst($0)) } ?? []
            GeometryReader { geo in
                let sizes = CardSizes(table: table, area: geo.size, typeSize: typeSize)
                ScrollView(.vertical, showsIndicators: false) {
                    let gap = sizes.spacing
                    VStack(spacing: gap.section) {
                        TopBar(table: table)
                        VStack(spacing: gap.felt) {
                            OpponentsRow(table: table, cardWidth: sizes.opponent)
                            Spacer(minLength: 4)
                            CenterArea(table: table, cardWidth: sizes.center, undealtCards: undealt.compactMap { table.displayState.card(at: $0)?.id })
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, gap.feltTop)
                        .padding(.bottom, gap.feltBottom)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .feltTable()
                        .padding(FeltTable.railWidth)
                        MyHandPanel(table: table, cardWidth: sizes.mine)
                            .zIndex(1) // the toast floats over the table
                        ActionBar(table: table)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(minHeight: geo.size.height)
                }
            }
            .environment(\.cardNamespace, cardSpace)
            .environment(\.holdFaceDown, holdReveal && isFinished)
            .environment(\.undealtSlots, undealt)
            .overlay {
                if isFinished && resultsReady && game.showsResults {
                    ZStack {
                        Color.black.opacity(0.5).ignoresSafeArea()
                        GameOverView(table: table)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .overlay {
                if table.isOpeningPeek && dealt == nil {
                    PeekOverlay(table: table)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .onAppear {
                startDealIfNew(table)
                guard isFinished else { return }
                holdReveal = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    holdReveal = false
                }
                showResultsSoon()
            }
            .onChange(of: table.state.id) { _ in
                if let table = game.table { startDealIfNew(table) }
            }
            .onChange(of: isFinished) { finished in
                if finished {
                    showResultsSoon()
                } else {
                    resultsReady = false
                    holdReveal = false
                }
            }
        }
    }

    private func showResultsSoon() {
        resultsReady = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                resultsReady = true
            }
        }
    }

    // MARK: Opening deal

    /// Deal order: one card to each player in turn, four times round, you last.
    private func dealOrder(_ table: TableModel) -> [CardRef] {
        let s = table.displayState
        let seats = table.opponentOrder + (table.myIndex.map { [$0] } ?? [])
        return (0..<GameState.handSize).flatMap { slot in
            seats.compactMap { p in
                let ref = CardRef(p: p, s: slot)
                return s.card(at: ref) == nil ? nil : ref
            }
        }
    }

    /// The first time a player sees a new game, the cards fly from the deck to everyone's seats.
    private func startDealIfNew(_ table: TableModel) {
        guard table.isOpeningPeek, !reduceMotion else {
            dealt = nil
            return
        }
        let token = UUID()
        dealToken = token
        let total = dealOrder(table).count
        dealt = 0
        for landed in 1...max(total, 1) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 + Double(landed) * 0.07) {
                guard dealToken == token else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
                    dealt = landed
                }
                if landed >= total {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        guard dealToken == token else { return }
                        withAnimation(.easeOut(duration: 0.25)) { dealt = nil }
                    }
                }
            }
        }
    }
}

/// Card widths for this screen. Cards get whatever height is left after the text, buttons and table frame on
/// screen right now, and many columns shrink them to fit the width.
struct CardSizes {
    let opponent: CGFloat
    let center: CGFloat
    let mine: CGFloat
    let spacing: TableSpacing

    /// Small labels next to cards (names, pile labels) stop growing here so the cards keep their room;
    /// the instruction line and buttons keep scaling.
    static let largestLabelSize = DynamicTypeSize.xxLarge

    // Card widths at full size. Their heights (1.4x) add up to `cardStackHeight`.
    private static let base = (opponent: CGFloat(32), center: CGFloat(58), mine: CGFloat(70))
    private static let cardStackHeight = 1.4 * (2 * base.opponent + base.center + 2 * base.mine) + 12

    init(table: TableModel, area: CGSize, typeSize: DynamicTypeSize) {
        let width = area.width - 32
        let s = table.displayState
        let text = CardSizes.textScale(typeSize)
        var spacing = TableSpacing.roomy
        var textHeight = CardSizes.fixedHeight(table, width: width, text: text, spacing: spacing)
        if (area.height - textHeight) / CardSizes.cardStackHeight < 0.75 {
            // Short screen: close up the gaps before the cards get small.
            spacing = .tight
            textHeight = CardSizes.fixedHeight(table, width: width, text: text, spacing: spacing)
        }
        self.spacing = spacing
        // Cards don't grow with text, so big accessibility text sizes shrink them further before falling back to scrolling.
        let minimum: CGFloat = typeSize.isAccessibilitySize ? 0.45 : 0.6
        let scale = min(1, max(minimum, (area.height - textHeight) / CardSizes.cardStackHeight))

        // Opponents sit along the top of the oval, where the felt is narrower than the screen: leave room for the
        // rail, the table's padding and its curved corners. Each seat has padding; seats and columns have gaps.
        let opponents = table.opponentOrder
        let columns = opponents.map { HandLayout.columnCount(slotCount: s.players[$0].hand.count) }
        let rowWidth = width - 2 * FeltTable.railWidth - 28 - 60
        let fixed = CGFloat(opponents.count) * 12 + CGFloat(max(opponents.count - 1, 0)) * 10
            + CGFloat(columns.map { max($0 - 1, 0) }.reduce(0, +)) * 4
        let fitOpponent = (rowWidth - fixed) / CGFloat(max(columns.reduce(0, +), 1))
        opponent = max(16, min(CardSizes.base.opponent * scale, fitOpponent))

        center = CardSizes.base.center * scale

        let myColumns = table.myIndex.map { HandLayout.columnCount(slotCount: s.players[$0].hand.count) } ?? 2
        let fitMine = (width - 28 - CGFloat(max(myColumns - 1, 0)) * 8) / CGFloat(max(myColumns, 1))
        mine = max(32, min(CardSizes.base.mine * scale, fitMine))
    }

    /// Roughly how much bigger text is at this Dynamic Type size than at the default (body 17pt).
    static func textScale(_ size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .xSmall: return 0.82
        case .small: return 0.88
        case .medium: return 0.94
        case .large: return 1
        case .xLarge: return 1.12
        case .xxLarge: return 1.24
        case .xxxLarge: return 1.36
        case .accessibility1: return 1.65
        case .accessibility2: return 1.95
        case .accessibility3: return 2.35
        case .accessibility4: return 2.75
        case .accessibility5: return 3.1
        @unknown default: return 1
        }
    }

    /// Height of everything on the table that isn't a card, following the layout above. `text` scales the text
    /// parts for the current Dynamic Type size. (The feedback toast floats, so it takes no room.)
    private static func fixedHeight(_ table: TableModel, width: CGFloat, text: CGFloat, spacing: TableSpacing) -> CGFloat {
        let s = table.displayState
        let finished = s.phase == .finished
        let label = min(text, textScale(largestLabelSize))
        var height: CGFloat = 16 + 4 * text + 30 + 3 * spacing.section // outer padding, rounding slack, top bar, gaps between the four sections
        // Rail, table padding, the gaps around the table's two spacers, and the top spacer's minimum.
        height += 2 * FeltTable.railWidth + spacing.feltTop + spacing.feltBottom + 3 * spacing.felt + 4
        height += 12 + 16 * label + 4 + (finished ? 4 + 15 * label : 0) // seat padding, name, result line
        height += 5 + 14 * label // pile labels
        if let line = feltLine(table) {
            height += 8 + 16 * text * lines(line, width: width - 50, pointsPerCharacter: 6.6 * text)
        }
        height += 26 + 14 * label // "You" label and hand tray padding
        height += 24 * text * lines(table.instruction, width: width, pointsPerCharacter: 9 * text)
        if !table.buttons.isEmpty || finished { height += 8 + max(58, 30 + 18 * text) } // one row of action tiles
        return height
    }

    private static func lines(_ text: String, width: CGFloat, pointsPerCharacter: CGFloat) -> CGFloat {
        max(1, ceil(CGFloat(text.count) * pointsPerCharacter / width))
    }
}

/// Gaps and padding around the felt. Short screens get the tight set so the cards keep their size.
struct TableSpacing {
    /// Between the top bar, the table, your tray and the buttons.
    let section: CGFloat
    let feltTop: CGFloat
    let feltBottom: CGFloat
    /// Between the rows on the felt.
    let felt: CGFloat

    static let roomy = TableSpacing(section: 8, feltTop: 14, feltBottom: 12, felt: 10)
    static let tight = TableSpacing(section: 6, feltTop: 10, feltBottom: 8, felt: 6)
}

/// "1st · 3 pts" at game over, or "3rd · 15 pts (+10)" for a Cambio caller who wasn't lowest.
private func resultText(_ state: GameState, player: Int) -> String? {
    guard state.phase == .finished, let score = state.scores().first(where: { $0.player == player }) else { return nil }
    let penalty = score.penalty > 0 ? " (+\(score.penalty))" : ""
    return "\(ordinal(score.place)) · \(Points.text(score.total)) pts\(penalty)"
}

/// "Cambio", whose turn it is, and the rules button.
private struct TopBar: View {
    @Environment(\.palette) private var palette
    @Environment(\.showsDebugInfo) private var showsDebugInfo
    let table: TableModel

    var body: some View {
        let s = table.displayState
        let mine = table.isMyTurn
        // After a Cambio call everyone else gets one more turn, so the pill turns red and says so.
        let lastRound = s.cabo != nil && s.phase == .playing && table.staleness == nil
        let turn = lastRound ? "last turn" : "turn"
        // The name is split off so a long one truncates instead of the "'s turn".
        let status: (name: String?, rest: String) = {
            if table.staleness != nil { return (nil, "Old move") }
            if s.phase == .finished { return (nil, "Game over") }
            if mine { return (nil, "Your \(turn)") }
            return (s.currentPlayer?.name ?? "?", "'s \(turn)")
        }()
        ZStack {
            HStack(spacing: 6) {
                Wordmark(size: 15)
                Spacer()
                #if DEBUG
                if showsDebugInfo {
                    Text("move \(table.state.seq)")
                        .font(.system(size: 9))
                        .foregroundColor(palette.secondaryText.opacity(0.5))
                }
                #endif
                RulesButton()
            }
            HStack(spacing: 0) {
                if lastRound {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.trailing, 5)
                }
                if let name = status.name {
                    Text(name).lineLimit(1)
                }
                Text(status.rest).lineLimit(1).fixedSize()
            }
            .font(Theme.font(.caption, .semibold))
            .foregroundColor(lastRound ? .white : mine ? palette.accent : palette.secondaryText)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(lastRound ? palette.badge.opacity(0.9) : mine ? Color.clear : palette.secondaryFill))
            .overlay(Capsule().stroke(palette.accent.opacity(mine && !lastRound ? 0.55 : 0), lineWidth: 1))
            .frame(maxWidth: 180)
            .id("\(status.name ?? "")\(status.rest)")
            .transition(.opacity)
            .accessibilityElement(children: .combine)
        }
        .frame(height: 30)
        .dynamicTypeSize(...CardSizes.largestLabelSize)
    }
}

/// Opponents' seats along the top of the table. Card sizes are chosen so the row always fits.
private struct OpponentsRow: View {
    let table: TableModel
    let cardWidth: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(table.opponentOrder, id: \.self) { p in
                OpponentSeat(table: table, player: p, cardWidth: cardWidth)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct OpponentSeat: View {
    @Environment(\.palette) private var palette
    let table: TableModel
    let player: Int
    let cardWidth: CGFloat

    var body: some View {
        let s = table.displayState
        let isTurn = s.phase == .playing && s.turn == player
        let isWinner = s.phase == .finished && s.winners.contains(player)
        let columns = HandLayout.columnCount(slotCount: s.players[player].hand.count)
        let gridWidth = CGFloat(columns) * cardWidth + CGFloat(max(columns - 1, 0)) * 4
        VStack(spacing: 4) {
            Text(s.name(player))
                .font(Theme.font(.caption, .semibold))
                .foregroundColor(isTurn ? palette.accent : palette.text)
                .lineLimit(1)
                .frame(maxWidth: max(gridWidth, 56))
            HandView(table: table, player: player, cardWidth: cardWidth, spacing: 4)
            if let result = resultText(s, player: player) {
                Text(result)
                    .font(Theme.font(.caption2, .semibold))
                    .foregroundColor(isWinner ? palette.accent : palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: max(gridWidth, 56))
            }
        }
        .dynamicTypeSize(...CardSizes.largestLabelSize)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(isTurn ? 0.18 : 0.10)))
        .turnGlow(isTurn, cornerRadius: 12)
        .overlay(alignment: .top) {
            if s.cabo == player {
                CaboBadge().offset(y: -10)
            }
        }
    }
}

/// Deck, discard pile, the card you drew, the last move and the Cambio warning, in the middle of the felt.
private struct CenterArea: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette
    let table: TableModel
    let cardWidth: CGFloat
    /// Cards still waiting to be dealt; they sit on the deck until they fly out.
    let undealtCards: [Int]

    var body: some View {
        let s = table.displayState
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 16) {
                Pile(label: "Deck · \(s.deck.count)") {
                    ZStack {
                        if s.deck.count >= 2 {
                            let under = s.deck[s.deck.count - 2]
                            TravelCard(id: under, face: .down, width: cardWidth)
                                .offset(x: 2.5, y: 2.5)
                                .id(under)
                                .zIndex(0)
                        }
                        if let top = s.deck.last {
                            TravelCard(id: top, face: .down, width: cardWidth, highlight: table.canTapDeck ? .target : .none)
                                .id(top)
                                .zIndex(1)
                        } else {
                            CardView(face: .empty, width: cardWidth)
                        }
                        ForEach(undealtCards, id: \.self) { id in
                            TravelCard(id: id, face: .down, width: cardWidth)
                        }
                        .zIndex(2)
                    }
                }
                .onTapGesture { game.tapDeck() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Deck, \(s.deck.count) cards")
                .accessibilityAddTraits(table.canTapDeck ? .isButton : [])

                Pile(label: "Discard") {
                    ZStack {
                        if s.discard.count >= 2 {
                            let under = s.discard[s.discard.count - 2]
                            TravelCard(id: under, face: .up(Card(under)), width: cardWidth)
                                .rotationEffect(.degrees(-7))
                                .id(under)
                                .zIndex(0) // a card leaving the pile stays underneath
                        }
                        if let top = s.topDiscard {
                            TravelCard(id: top.id, face: .up(top), width: cardWidth, highlight: table.canTapDiscard ? .target : .none)
                                .id(top.id)
                                .zIndex(1)
                        } else {
                            CardView(face: .empty, width: cardWidth)
                        }
                    }
                }
                .onTapGesture { game.tapDiscard() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(s.topDiscard.map { "Discard pile, \($0.spokenName)" } ?? "Discard pile, empty")
                .accessibilityAddTraits(table.canTapDiscard ? .isButton : [])

                // Your drawn card. Only exists on your own turn, so only you see it; it flies in from where it was
                // drawn. The spot is kept all turn so the deck and discard pile never shift under your finger.
                if table.isMyTurn {
                    if let held = table.heldCard {
                        Pile(label: table.heldPower.map { "You drew · \($0.title)" } ?? "You drew") {
                            TravelCard(id: held.id, face: .up(held), width: cardWidth)
                                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                                .id(held.id)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("You drew the \(held.spokenName)")
                    } else {
                        Pile(label: "Drawn") {
                            RoundedRectangle(cornerRadius: cardWidth * 0.13, style: .continuous)
                                .strokeBorder(palette.emptySlot, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                                .frame(width: cardWidth, height: cardWidth * 1.4)
                        }
                        .opacity(0.7)
                        .accessibilityHidden(true)
                    }
                }
            }

            if let text = feltLine(table) {
                Text(text)
                    .font(Theme.font(.footnote))
                    .foregroundColor(palette.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .id(text)
                    .transition(.opacity)
            }
        }
    }
}

/// The line under the piles: the last move, or at game over, why the game ended.
private func feltLine(_ table: TableModel) -> String? {
    let s = table.displayState
    if s.phase == .lobby { return nil }
    if s.phase == .finished, let penalty = s.penaltyText(for: table.playerID) { return penalty }
    if s.phase == .finished, !s.endReasonText.isEmpty { return s.endReasonText }
    return table.lastMoveText
}

private struct Pile<Content: View>: View {
    @Environment(\.palette) private var palette
    let label: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 5) {
            content()
            Text(label)
                .font(Theme.font(.caption2, .medium))
                .foregroundColor(palette.secondaryText)
                .lineLimit(1)
                .fixedSize()
                .dynamicTypeSize(...CardSizes.largestLabelSize)
        }
        .contentShape(Rectangle())
    }
}

/// Your hand, on its own tray below the table.
private struct MyHandPanel: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette
    let table: TableModel
    let cardWidth: CGFloat

    var body: some View {
        let s = table.displayState
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Text("You")
                    .font(Theme.font(.caption, .semibold))
                    .foregroundColor(table.isMyTurn ? palette.accent : palette.secondaryText)
                if let me = table.myIndex, s.cabo == me { CaboBadge() }
                if let me = table.myIndex, let result = resultText(s, player: me) {
                    Text("· \(result)")
                        .font(Theme.font(.caption, .semibold))
                        .foregroundColor(s.winners.contains(me) ? palette.accent : palette.secondaryText)
                }
            }
            .dynamicTypeSize(...CardSizes.largestLabelSize)
            if let me = table.myIndex {
                HandView(table: table, player: me, cardWidth: cardWidth, spacing: 8)
                    .padding(6) // room for highlight glows
            } else if game.canClaimSeat {
                SeatPicker(state: s)
            } else {
                Text("You're watching this game.")
                    .font(Theme.font(.subheadline))
                    .foregroundColor(palette.secondaryText)
                    .padding(.vertical, 8)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity)
        .surface(cornerRadius: 20)
        .turnGlow(table.isMyTurn, cornerRadius: 20)
        .overlay(alignment: .top) {
            if let flash = table.flash {
                Toast(text: flash, tone: table.flashTone)
                    .padding(.horizontal, 12)
                    .offset(y: -24)
                    .id(flash)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Simulator only: Messages there keeps changing participant IDs, so let a player take their seat back.
struct SeatPicker: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette
    let state: GameState

    var body: some View {
        VStack(spacing: 8) {
            Text("Which player are you?")
                .font(Theme.font(.subheadline, .semibold))
                .foregroundColor(palette.text)
            Text("Simulator only: Messages gave this side a new ID.")
                .font(.caption)
                .foregroundColor(palette.secondaryText)
            FlowLayout(spacing: 8) {
                ForEach(state.players) { player in
                    Button("I'm \(player.name)") { game.claimSeat(player.id) }
                        .buttonStyle(AppButtonStyle())
                }
            }
        }
        .padding(10)
    }
}

private struct ShowsDebugInfoKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// Debug builds show the move number in the top bar; App Store screenshots turn it off.
    var showsDebugInfo: Bool {
        get { self[ShowsDebugInfoKey.self] }
        set { self[ShowsDebugInfoKey.self] = newValue }
    }
}
