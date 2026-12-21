import Foundation

// MARK: - Presentation types

/// How one slot looks to the local player.
public enum SlotFace: Equatable {
    case up(Card)
    case down
    case empty
}

public enum SlotHighlight: Equatable {
    case none
    /// Can be tapped in the current step.
    case target
    /// Already picked, e.g. the first card of a blind swap.
    case picked
    /// Involved in the last move.
    case lastMove
}

/// The buttons the action bar can show.
public enum TableAction: String, CaseIterable, Codable {
    case gotIt, drawFromDeck, takeDiscard, callCabo, startStacking, doneStacking
    case discardHeld, usePower, putBack, back, doneRevealing, endTurn
    /// After a black King's look: keep your own cards.
    case dontSwap
}

public struct TableButton: Equatable {
    public let action: TableAction
    public let title: String
    public let isPrimary: Bool

    init(_ action: TableAction, _ title: String, primary: Bool = false) {
        self.action = action
        self.title = title
        self.isPrimary = primary
    }
}

/// What the UI should play after a step (haptics).
public enum Feedback: String, Codable {
    case select, success, failure
}

/// How to color the feedback line.
public enum Tone: String, Codable {
    case info, success, failure
}

/// What the app has to do after a step.
public struct TableUpdate: Equatable {
    /// The turn (or the game) is over: send this state as a message.
    public var send: GameState?
    public var feedback: Feedback?
    /// Remember that this player has done their opening peek.
    public var markPeeked: Bool

    public init(send: GameState? = nil, feedback: Feedback? = nil, markPeeked: Bool = false) {
        self.send = send
        self.feedback = feedback
        self.markPeeked = markPeeked
    }
}

// MARK: - Table model

/// One player's view of the table. It holds their turn in progress and decides what they can see, what they can
/// tap, what the instruction line says and which buttons appear. Pure logic, so it's covered by `swift test`;
/// the app only draws it.
public struct TableModel: Codable, Equatable {

    /// Where the local player is, which drives the instruction line, buttons and tap targets.
    public enum Step: Equatable {
        /// An old bubble: someone has moved on since. Read-only.
        case stale
        case notPlaying
        case waiting(String)
        case openingPeek
        case beforeMain
        case holding(Source, Power?)
        case choosingTargets(Power, [CardRef])
        case revealing(CardRef, Card)
        /// A black King's look: this card is face up; tap one of yours to swap for it, or don't swap.
        case trading(CardRef, Card)
        case stacking
        case giving(to: Int)
        case afterMain
        case finished
    }

    /// UI-only sub-states. Everything else comes from the engine.
    public enum Mode: Codable, Equatable {
        case normal
        case stacking
        case choosingTargets([CardRef])
        case revealing(CardRef)
    }

    /// Why a table is read-only: it came from an old bubble.
    public enum Staleness: String, Codable {
        /// A later move in this game exists.
        case newerMove
        /// This game was replaced by a rematch.
        case rematch
    }

    public let playerID: String
    /// Set when this table shows an old bubble. Nothing can be done on a stale table.
    public private(set) var staleness: Staleness?
    /// The state from the latest message.
    public private(set) var state: GameState
    /// Working copy during this player's turn. Nil when it isn't their turn.
    public private(set) var engine: Engine?
    public private(set) var mode: Mode = .normal
    /// Cards this player looked at with a peek or spy, shown until they tap Done.
    public private(set) var revealed: [CardRef: Int] = [:]
    /// A card this player wrongly stacked. Everyone learns it from the log, so it's shown face up for a moment.
    public private(set) var shownGuess: CardRef?
    public private(set) var hasPeeked: Bool
    /// Feedback from the last step, e.g. "Wrong — it was the 9♥. Penalty card!"
    public private(set) var flash: String?
    public private(set) var flashTone: Tone = .info

    public init(state: GameState, playerID: String, hasPeeked: Bool, staleness: Staleness? = nil) {
        self.playerID = playerID
        self.state = state
        self.hasPeeked = hasPeeked
        self.staleness = staleness
        apply(state)
    }

    // MARK: Basic queries

    /// The in-progress turn if there is one, else the message state.
    public var displayState: GameState { engine?.state ?? state }
    public var myIndex: Int? { state.index(of: playerID) }
    public var isHost: Bool { state.host == playerID }
    public var isMyTurn: Bool { engine?.isTurn(of: playerID) ?? false }
    public var isOpeningPeek: Bool { state.phase == .playing && myIndex != nil && !hasPeeked && staleness == nil }

    /// The card this player drew and hasn't placed yet. Only ever set on their own turn.
    public var heldCard: Card? { isMyTurn ? engine?.heldCard : nil }
    public var heldPower: Power? { isMyTurn ? engine?.heldPower : nil }

    /// Opponents in turn order, starting with the player after me.
    public var opponentOrder: [Int] {
        let count = displayState.players.count
        guard let me = myIndex else { return Array(0..<count) }
        return (1..<max(count, 1)).map { (me + $0) % count }
    }

    public var step: Step {
        if staleness != nil { return .stale }
        let s = displayState
        switch s.phase {
        case .lobby: return .notPlaying
        case .finished: return .finished
        case .playing: break
        }
        if isOpeningPeek { return .openingPeek }
        guard let e = engine, e.isTurn(of: playerID) else {
            return .waiting(s.currentPlayer?.name ?? "")
        }
        if let give = e.turnState.pendingGive { return .giving(to: give.p) }
        if let look = e.turnState.pendingLook, let card = e.state.card(at: look) { return .trading(look, card) }
        if case .revealing(let ref) = mode, let id = revealed[ref] { return .revealing(ref, Card(id)) }
        if e.heldCard != nil, let source = e.turnState.heldFrom {
            if case .choosingTargets(let picked) = mode, let power = e.heldPower {
                return .choosingTargets(power, picked)
            }
            return .holding(source, e.heldPower)
        }
        if mode == .stacking && e.canStack { return .stacking }
        return e.turnState.mainDone ? .afterMain : .beforeMain
    }

    /// True while the player is choosing a card to tap.
    public var isPicking: Bool {
        switch step {
        case .holding, .choosingTargets, .trading, .stacking, .giving: return true
        default: return false
        }
    }

    // MARK: Cards

    /// Cards the player can tap right now.
    public var validTargets: Set<CardRef> {
        guard let me = myIndex else { return [] }
        let occupied = displayState.occupiedRefs
        switch step {
        case .holding, .giving, .trading, .choosingTargets(.peek, _):
            return Set(occupied.filter { $0.p == me })
        case .choosingTargets(.spy, _), .choosingTargets(.lookAndSwap, _):
            return Set(occupied.filter { $0.p != me })
        case .choosingTargets(.swap, let picked):
            return Set(occupied).subtracting(picked)
        case .stacking:
            return Set(occupied)
        default:
            return []
        }
    }

    public func isPicked(_ ref: CardRef) -> Bool {
        if case .choosingTargets(let picked) = mode { return picked.contains(ref) }
        return ref == lookedAt
    }

    /// The card being looked at with a black King, until the player swaps for it or doesn't.
    private var lookedAt: CardRef? {
        isMyTurn ? engine?.turnState.pendingLook : nil
    }

    /// What a slot looks like to this player. Cards are face up only at game over, while a peek/spy/look result
    /// is showing, or for a moment after a wrong stack.
    public func face(at ref: CardRef) -> SlotFace {
        let s = displayState
        guard let card = s.card(at: ref) else { return .empty }
        if s.phase == .finished || shownGuess == ref || revealed[ref] == card.id || lookedAt == ref { return .up(card) }
        return .down
    }

    public func highlight(at ref: CardRef) -> SlotHighlight {
        if isPicked(ref) { return .picked }
        if validTargets.contains(ref) { return .target }
        if lastMoveRefs.contains(ref) { return .lastMove }
        return .none
    }

    /// Cards that can't be tapped while the player is choosing one.
    public func isDimmed(_ ref: CardRef) -> Bool {
        isPicking && displayState.card(at: ref) != nil && !validTargets.contains(ref) && !isPicked(ref)
    }

    /// The opening peek: your bottom two cards (slots 1 and 3) face up, the top two face down.
    public func openingPeekFace(slot: Int) -> SlotFace {
        guard isOpeningPeek, let me = myIndex else { return .down }
        guard let card = state.card(at: CardRef(p: me, s: slot)) else { return .empty }
        return GameState.openingPeekSlots.contains(slot) ? .up(card) : .down
    }

    /// Cards involved in the last move. They stop glowing once the player starts their own turn.
    public var lastMoveRefs: Set<CardRef> {
        guard state.phase != .lobby, staleness == nil, let last = state.last, !(engine?.hasActed ?? false) else { return [] }
        return Set(last.refs)
    }

    public var lastMoveText: String? { state.last?.text }

    // MARK: Deck and discard taps

    private var canTakeDiscard: Bool {
        (engine?.canDraw ?? false) && !displayState.discard.isEmpty
    }

    public var canTapDeck: Bool {
        step == .beforeMain && (engine?.canDrawFromDeck ?? false)
    }

    public var canTapDiscard: Bool {
        switch step {
        case .beforeMain: return canTakeDiscard
        case .holding(.discard, _): return true
        default: return false
        }
    }

    // MARK: Action bar

    public var buttons: [TableButton] {
        if step == .openingPeek { return [TableButton(.gotIt, "Got it", primary: true)] }
        guard let e = engine else { return [] }
        let top = displayState.topDiscard.map { $0.description } ?? ""
        switch step {
        case .beforeMain:
            var list: [TableButton] = []
            if e.canDrawFromDeck { list.append(TableButton(.drawFromDeck, "Draw", primary: true)) }
            if canTakeDiscard { list.append(TableButton(.takeDiscard, "Take \(top)")) }
            if e.canCallCabo { list.append(TableButton(.callCabo, "Call Cambio")) }
            if e.canStack { list.append(TableButton(.startStacking, "Stack…")) }
            return list
        case .holding(let source, let power):
            if source == .discard { return [TableButton(.putBack, "Put back")] }
            var list = [TableButton(.discardHeld, "Discard")]
            if let power = power { list.append(TableButton(.usePower, "Use power: \(power.title)", primary: true)) }
            return list
        case .choosingTargets:
            return [TableButton(.back, "Back")]
        case .revealing:
            return [TableButton(.doneRevealing, "Done", primary: true)]
        case .trading:
            return [TableButton(.dontSwap, "Don't swap")]
        case .stacking:
            return [TableButton(.doneStacking, "Done stacking")]
        case .afterMain:
            var list: [TableButton] = []
            if e.canStack { list.append(TableButton(.startStacking, "Stack…")) }
            list.append(TableButton(.endTurn, "End turn", primary: true))
            return list
        case .stale, .openingPeek, .giving, .waiting, .notPlaying, .finished:
            return []
        }
    }

    /// The instruction line. It always says what to do next.
    public var instruction: String {
        let s = displayState
        let top = s.topDiscard.map { "the \($0)" } ?? "the discard pile"
        let canStack = engine?.canStack ?? false
        switch step {
        case .stale:
            return staleness == .rematch
                ? "There's a rematch. Open the latest Cambio bubble."
                : "There's a newer move. Open the latest Cambio bubble."
        case .notPlaying:
            return ""
        case .finished:
            return s.winnerLine
        case .waiting(let name):
            return myIndex == nil ? "\(name) is playing…" : "Waiting for \(name)…"
        case .openingPeek:
            return "Memorize your bottom two cards"
        case .beforeMain:
            if engine?.canDrawFromDeck ?? false {
                return canStack ? "Draw a card, or stack on \(top)" : "Draw a card"
            }
            return canStack ? "The deck is empty. Take \(top), or stack on it" : "The deck is empty. Take \(top)"
        case .holding:
            return "Tap one of your cards to swap"
        case .choosingTargets(let power, let picked):
            switch power {
            case .peek: return "Tap one of your cards to peek"
            case .spy: return "Tap another player's card to spy on"
            case .swap: return picked.isEmpty ? "Tap two cards to swap" : "Tap one more card to swap"
            case .lookAndSwap: return "Tap another player's card to look at"
            }
        case .revealing(let ref, let card):
            return ref.p == myIndex
                ? "Your card is the \(card). Remember it!"
                : "\(s.name(ref.p))'s card is the \(card). Remember it!"
        case .trading(let ref, let card):
            return "\(s.name(ref.p))'s card is the \(card). Tap one of yours to swap for it"
        case .stacking:
            return "Tap any card you think is \(Card.rankWithArticle(s.topDiscard?.rank ?? 1))"
        case .giving(let p):
            return "Pick one of your cards to give to \(s.name(p))"
        case .afterMain:
            return canStack ? "Stack on \(top), or end your turn" : "End your turn"
        }
    }

    /// Short status for the top of the screen and the compact view.
    public var statusLine: String {
        if staleness != nil { return "This bubble is out of date" }
        let s = displayState
        let count = "\(s.players.count)/\(GameState.maxPlayers)"
        switch s.phase {
        case .lobby:
            let hostName = s.name(s.hostIndex ?? 0)
            guard myIndex != nil else { return "\(hostName) wants to play Cambio · \(count)" }
            if isHost {
                return s.players.count >= GameState.minPlayers
                    ? "Ready to start · \(count)"
                    : "Waiting for players to join · \(count)"
            }
            return "Waiting for \(hostName) to start · \(count)"
        case .playing:
            var cabo = ""
            if let caller = s.cabo {
                cabo = caller == myIndex ? " · You called Cambio" : " · \(s.name(caller)) called Cambio!"
            }
            if isMyTurn { return "Your turn!" + cabo }
            return "Waiting for \(s.currentPlayer?.name ?? "?")" + cabo
        case .finished:
            return s.winnerLine
        }
    }

    // MARK: Steps

    public mutating func perform(_ action: TableAction) throws -> TableUpdate {
        guard buttons.contains(where: { $0.action == action }) else { throw CaboError.notAvailable }
        shownGuess = nil
        if action == .gotIt {
            hasPeeked = true
            return TableUpdate(markPeeked: true)
        }
        guard var e = engine else { throw CaboError.notYourTurn }
        switch action {
        case .gotIt:
            break
        case .drawFromDeck:
            try e.draw(from: .deck, by: playerID)
            clearFlash()
        case .takeDiscard:
            try e.draw(from: .discard, by: playerID)
            clearFlash()
        case .callCabo:
            try e.perform(.callCabo, by: playerID)
            setFlash("You called Cambio! Everyone else gets one more turn.", .info)
        case .startStacking:
            mode = .stacking
            clearFlash()
        case .doneStacking:
            mode = .normal
        case .discardHeld:
            try e.perform(.discard, by: playerID)
            clearFlash()
        case .usePower:
            mode = .choosingTargets([])
        case .putBack:
            try e.putBack(by: playerID)
        case .back:
            mode = .normal
        case .doneRevealing:
            if case .revealing(let ref) = mode { revealed[ref] = nil }
            mode = .normal
        case .endTurn:
            try e.endTurn(by: playerID)
        case .dontSwap:
            try e.finishLook(swapWith: nil, by: playerID)
            setFlash("You kept your cards.", .info)
        }
        return commit(e, feedback: .select)
    }

    public mutating func tap(_ ref: CardRef) throws -> TableUpdate {
        guard validTargets.contains(ref), var e = engine else { throw CaboError.notAvailable }
        let current = step
        shownGuess = nil

        switch current {
        case .holding(let source, _):
            try e.perform(.swap(source, slot: ref.s), by: playerID)
            clearFlash()
            return commit(e, feedback: .select)

        case .choosingTargets(let power, let picked):
            switch power {
            case .peek:
                if let card = try e.perform(.peekOwn(slot: ref.s), by: playerID) { reveal(ref, card) }
            case .spy:
                if let card = try e.perform(.spy(ref), by: playerID) { reveal(ref, card) }
            case .swap:
                guard let first = picked.first else {
                    mode = .choosingTargets([ref])
                    return TableUpdate(feedback: .select)
                }
                try e.perform(.blindSwap(first, ref), by: playerID)
                mode = .normal
                setFlash("Swapped. Nobody saw the cards.", .info)
            case .lookAndSwap:
                try e.perform(.look(ref), by: playerID)
                mode = .normal
                clearFlash()
            }
            return commit(e, feedback: .select)

        case .trading(let look, let card):
            try e.finishLook(swapWith: ref.s, by: playerID)
            setFlash("You took \(e.state.name(look.p))'s \(card).", .info)
            return commit(e, feedback: .select)

        case .stacking:
            switch try e.stack(StackAttempt(target: ref), by: playerID) {
            case .correct(let card, let needsGive):
                setFlash(needsGive ? "It was the \(card)!" : "Stacked the \(card)!", .success)
            case .wrong(let card, let penaltySlot):
                setFlash(
                    penaltySlot == nil
                        ? "Wrong — it was the \(card). No penalty card, the deck is empty."
                        : "Wrong — it was the \(card). Penalty card!",
                    .failure
                )
                mode = .normal
                shownGuess = ref
                return commit(e, feedback: .failure)
            case .gameOver(let card):
                setFlash("Stacked the \(card)!", .success)
            }
            return commit(e, feedback: .success)

        case .giving:
            try e.give(slot: ref.s, by: playerID)
            clearFlash()
            mode = .stacking
            return commit(e, feedback: .select)

        default:
            throw CaboError.notAvailable
        }
    }

    /// Tapping the deck draws from it.
    public mutating func tapDeck() throws -> TableUpdate {
        guard canTapDeck else { throw CaboError.notAvailable }
        return try perform(.drawFromDeck)
    }

    /// Tapping the discard pile takes its top card, or puts a taken card back.
    public mutating func tapDiscard() throws -> TableUpdate {
        guard canTapDiscard else { throw CaboError.notAvailable }
        if case .holding = step { return try perform(.putBack) }
        return try perform(.takeDiscard)
    }

    /// Turns a wrongly stacked card back face down.
    public mutating func hideGuess() {
        shownGuess = nil
    }

    // MARK: Helpers

    private mutating func apply(_ newState: GameState) {
        state = newState
        let myTurn = newState.phase == .playing && newState.currentPlayer?.id == playerID && staleness == nil
        engine = myTurn ? Engine(state: newState) : nil
        mode = .normal
        revealed = [:]
        shownGuess = nil
        clearFlash()
    }

    /// Stores the engine after a step. If the step ended the turn or the game, moves on to the new state and
    /// asks the app to send it.
    private mutating func commit(_ e: Engine, feedback: Feedback?) -> TableUpdate {
        engine = e
        guard e.state.seq != state.seq else { return TableUpdate(feedback: feedback) }
        let sent = e.state
        apply(sent)
        return TableUpdate(send: sent, feedback: feedback)
    }

    private mutating func reveal(_ ref: CardRef, _ card: Card) {
        revealed[ref] = card.id
        mode = .revealing(ref)
        clearFlash()
    }

    private mutating func setFlash(_ text: String, _ tone: Tone) {
        flash = text
        flashTone = tone
    }

    private mutating func clearFlash() {
        flash = nil
        flashTone = .info
    }
}

// MARK: - Display text

extension GameState {
    public func name(_ index: Int) -> String {
        players.indices.contains(index) ? players[index].name : "?"
    }

    /// A finished player's score, caller penalty included.
    public func finalTotal(_ index: Int) -> Int {
        scores().first { $0.player == index }?.total ?? 0
    }

    /// "Sam called Cambio but wasn't lowest", or "You called Cambio but weren't lowest" for Sam. Nil if there's
    /// no caller penalty.
    public func penaltyText(for viewer: String?) -> String? {
        guard let score = scores().first(where: { $0.penalty > 0 }) else { return nil }
        if let viewer = viewer, index(of: viewer) == score.player { return "You called Cambio but weren't lowest" }
        return "\(name(score.player)) called Cambio but wasn't lowest"
    }

    /// "Jo wins with 7", "Jo and Sam tie with 7"
    public var winnerLine: String {
        let winners = self.winners
        guard let first = winners.first else { return "Game over" }
        let total = Points.text(finalTotal(first))
        if winners.count == 1 { return "\(players[first].name) wins with \(total)" }
        let names = winners.map { players[$0].name }
        return "\(names.dropLast().joined(separator: ", ")) and \(names.last!) tie with \(total)"
    }

    public var endReasonText: String {
        switch end {
        case .cabo?:
            return "The Cambio round is over"
        case .emptyHand?:
            if let p = players.firstIndex(where: { $0.hasEmptyHand }) { return "\(players[p].name) ran out of cards" }
            return "A hand was emptied"
        case .deckEmpty?:
            return "The deck ran out"
        case nil:
            return ""
        }
    }

    /// The bubble's main line as `viewer` sees it: "Your turn!", "Waiting for Sam", "Tap to join · 2/4",
    /// "You win with 3!". With no viewer (or an outsider) it's neutral: "Sam's turn".
    public func bubbleHeadline(for viewer: String?) -> String {
        let count = "\(players.count)/\(GameState.maxPlayers)"
        let me = viewer.flatMap { index(of: $0) }
        switch phase {
        case .lobby:
            guard me != nil else { return "Tap to join · \(count)" }
            if viewer == host {
                return players.count >= GameState.minPlayers ? "Tap to start · \(count)" : "Waiting for players · \(count)"
            }
            return "Waiting for \(name(hostIndex ?? 0)) to start"
        case .playing:
            let current = currentPlayer?.name ?? "?"
            if let me = me { return me == turn ? "Your turn!" : "Waiting for \(current)" }
            return "\(current)'s turn"
        case .finished:
            let winners = self.winners
            if let me = me, winners.contains(me), let first = winners.first {
                return winners.count == 1 ? "You win with \(Points.text(finalTotal(first)))!" : "You tied for the win!"
            }
            return winnerLine
        }
    }

    /// The bubble's second line: the last move while playing, who's in while in the lobby, why it ended.
    public var bubbleDetail: String? {
        switch phase {
        case .lobby: return players.count == 1 ? "\(name(hostIndex ?? 0)) is looking for players" : players.map { $0.name }.joined(separator: " · ")
        case .playing: return cabo.map { "\(name($0)) called Cambio — last round" } ?? last?.text
        case .finished: return endReasonText
        }
    }

    /// Big line on the game-over screen.
    public func resultHeadline(for viewer: String?) -> String {
        let winners = self.winners
        let me = viewer.flatMap { index(of: $0) }
        if winners.count > 1 { return me.map { winners.contains($0) } == true ? "You tied for the win!" : "It's a tie!" }
        guard let winner = winners.first else { return "Game over" }
        return winner == me ? "You win!" : "\(name(winner)) wins!"
    }

    /// Bubble subcaption: "Tap to join · 2/4", "Sam's turn", "Sam's turn · Cambio called!", "Jo wins with 7".
    public var subcaption: String {
        switch phase {
        case .lobby:
            return "Tap to join · \(players.count)/\(GameState.maxPlayers)"
        case .playing:
            let turnText = "\(currentPlayer?.name ?? "?")'s turn"
            return cabo == nil ? turnText : turnText + " · Cambio called!"
        case .finished:
            return winnerLine
        }
    }
}
