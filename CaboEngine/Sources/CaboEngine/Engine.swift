import Foundation

// MARK: - Errors

public enum CaboError: Error, Equatable, LocalizedError {
    // Lobby
    case notInLobby
    case gameFull
    case alreadyJoined
    case invalidName
    case nameTaken
    case notHost
    case notEnoughPlayers
    case notAPlayer
    case gameNotFinished
    // Turn
    case gameNotPlaying
    case notYourTurn
    case mainActionAlreadyDone
    case mainActionRequired
    case stackingLocked
    case holdingCard
    case notHoldingCard
    case wrongSource
    case mustGiveCard
    case noPendingGive
    case mustFinishLook
    case noPendingLook
    case giveNotAllowed
    case deckEmpty
    case discardEmpty
    case invalidRef
    case emptySlot
    case mustTargetOpponent
    case sameCard
    case illegalPower
    case caboAlreadyCalled
    // Table
    case notAvailable
    // Encoding
    case badEncoding
    case unsupportedVersion(Int)

    public var errorDescription: String? {
        switch self {
        case .notInLobby: return "The game has already started."
        case .gameFull: return "This game is full."
        case .alreadyJoined: return "You're already in this game."
        case .invalidName: return "Enter a nickname."
        case .nameTaken: return "Someone already has that nickname."
        case .notHost: return "Only the host can do that."
        case .notEnoughPlayers: return "You need at least 2 players."
        case .notAPlayer: return "You're not in this game."
        case .gameNotFinished: return "The game isn't over yet."
        case .gameNotPlaying: return "The game isn't in progress."
        case .notYourTurn: return "It's not your turn."
        case .mainActionAlreadyDone: return "You've already drawn or called Cambio this turn."
        case .mainActionRequired: return "Draw a card or call Cambio before ending your turn."
        case .stackingLocked: return "You can't stack again this turn."
        case .holdingCard: return "Decide what to do with the card you drew first."
        case .notHoldingCard: return "You haven't drawn a card."
        case .wrongSource: return "You can't do that with this card."
        case .mustGiveCard: return "Pick one of your cards to give first."
        case .noPendingGive: return "You don't owe anyone a card."
        case .mustFinishLook: return "Swap the card or keep yours first."
        case .noPendingLook: return "You haven't looked at a card with a King."
        case .giveNotAllowed: return "You only give a card when stacking someone else's card."
        case .deckEmpty: return "The deck is empty."
        case .discardEmpty: return "The discard pile is empty."
        case .invalidRef: return "That card isn't on the table."
        case .emptySlot: return "That slot is empty."
        case .mustTargetOpponent: return "Pick another player's card."
        case .sameCard: return "Pick two different cards."
        case .illegalPower: return "This card doesn't have that power."
        case .caboAlreadyCalled: return "Cambio has already been called."
        case .notAvailable: return "You can't do that right now."
        case .badEncoding: return "This game message couldn't be read."
        case .unsupportedVersion: return "This game was made by a newer version of Cambio. Update the app."
        }
    }
}

// MARK: - Lobby, dealing, scoring, rematch

public struct PlayerScore: Equatable {
    public let player: Int
    /// What the cards add up to.
    public let cards: Int
    /// Points added for calling Cambio when someone else finished lower.
    public let penalty: Int
    /// 1 = winner. Ties share a place (1, 1, 3).
    public let place: Int

    public init(player: Int, cards: Int, penalty: Int = 0, place: Int) {
        self.player = player
        self.cards = cards
        self.penalty = penalty
        self.place = place
    }

    public var total: Int { cards + penalty }
    public var isWinner: Bool { place == 1 }
}

extension GameState {
    /// Trims and length-limits a nickname. Returns nil if it's blank.
    public static func cleanName(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxNameLength))
    }

    public static func newLobby(hostID: String, name: String) throws -> GameState {
        var rng = SystemRandomNumberGenerator()
        return try newLobby(hostID: hostID, name: name, using: &rng)
    }

    public static func newLobby<R: RandomNumberGenerator>(hostID: String, name: String, using rng: inout R) throws -> GameState {
        guard !hostID.isEmpty else { throw CaboError.notAPlayer }
        guard let name = cleanName(name) else { throw CaboError.invalidName }
        return GameState(
            id: makeGameID(using: &rng),
            seq: 0,
            phase: .lobby,
            host: hostID,
            players: [Player(id: hostID, name: name)],
            last: LastAction(by: 0, text: "\(name) wants to play Cambio")
        )
    }

    public mutating func join(id playerID: String, name: String) throws {
        guard phase == .lobby else { throw CaboError.notInLobby }
        guard !playerID.isEmpty else { throw CaboError.notAPlayer }
        guard index(of: playerID) == nil else { throw CaboError.alreadyJoined }
        guard players.count < GameState.maxPlayers else { throw CaboError.gameFull }
        guard let name = GameState.cleanName(name) else { throw CaboError.invalidName }
        guard !players.contains(where: { $0.name.lowercased() == name.lowercased() }) else {
            throw CaboError.nameTaken
        }
        players.append(Player(id: playerID, name: name))
        last = LastAction(by: players.count - 1, text: "\(name) joined")
        seq += 1
    }

    /// Shuffles, deals 4 cards to each player, flips one card onto the discard pile and picks a random first player.
    public mutating func start(by playerID: String) throws {
        var rng = SystemRandomNumberGenerator()
        try start(by: playerID, using: &rng)
    }

    public mutating func start<R: RandomNumberGenerator>(by playerID: String, using rng: inout R) throws {
        guard phase == .lobby else { throw CaboError.notInLobby }
        guard playerID == host else { throw CaboError.notHost }
        guard players.count >= GameState.minPlayers else { throw CaboError.notEnoughPlayers }

        var shuffled = Array(0..<Card.count)
        shuffled.shuffle(using: &rng)
        for p in players.indices { players[p].hand = [] }
        for _ in 0..<GameState.handSize {
            for p in players.indices {
                players[p].hand.append(shuffled.removeLast())
            }
        }
        discard = [shuffled.removeLast()]
        deck = shuffled
        turn = Int.random(in: 0..<players.count, using: &rng)
        cabo = nil
        end = nil
        phase = .playing
        let dealer = hostIndex ?? 0
        last = LastAction(by: dealer, text: "\(players[dealer].name) dealt the cards · \(players[turn].name) goes first")
        seq += 1
    }

    /// Players ranked by total, lowest first. Ties share a place. At game over, whoever called Cambio gets
    /// `callerPenalty` extra points if anyone's cards add up to less than theirs (a tie is fine).
    public func scores() -> [PlayerScore] {
        let cards = players.map { $0.total }
        var penalties = players.map { _ in 0 }
        if phase == .finished, let caller = cabo, cards.indices.contains(caller),
           cards.indices.contains(where: { $0 != caller && cards[$0] < cards[caller] }) {
            penalties[caller] = GameState.callerPenalty
        }
        let totals = cards.indices.map { cards[$0] + penalties[$0] }
        return players.indices
            .sorted { totals[$0] != totals[$1] ? totals[$0] < totals[$1] : $0 < $1 }
            .map { p in
                PlayerScore(player: p, cards: cards[p], penalty: penalties[p], place: 1 + totals.filter { $0 < totals[p] }.count)
            }
    }

    /// Indices of everyone tied for the lowest total.
    public var winners: [Int] {
        scores().filter { $0.isWinner }.map { $0.player }
    }

    /// A new, already-dealt game with the same players. The requester becomes the host.
    public func rematch(by playerID: String) throws -> GameState {
        var rng = SystemRandomNumberGenerator()
        return try rematch(by: playerID, using: &rng)
    }

    public func rematch<R: RandomNumberGenerator>(by playerID: String, using rng: inout R) throws -> GameState {
        guard phase == .finished else { throw CaboError.gameNotFinished }
        guard index(of: playerID) != nil else { throw CaboError.notAPlayer }
        var next = GameState(
            id: GameState.makeGameID(using: &rng),
            seq: seq,
            phase: .lobby,
            host: playerID,
            players: players.map { Player(id: $0.id, name: $0.name) },
            prev: id
        )
        try next.start(by: playerID, using: &rng)
        return next
    }

    static func makeGameID<R: RandomNumberGenerator>(using rng: inout R) -> String {
        let alphabet = Array("abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<10).map { _ in alphabet.randomElement(using: &rng)! })
    }
}

// MARK: - Turn types

public enum Source: String, Codable {
    case deck, discard
}

/// The one required action of a turn. Every action except `callCabo` draws a card first
/// (implicitly, unless `Engine.draw(from:by:)` was already called).
public enum MainAction: Codable, Equatable {
    case callCabo
    /// Put the drawn card into one of your slots. The old card goes face up onto the discard pile.
    case swap(Source, slot: Int)
    /// Discard a card drawn from the deck.
    case discard
    /// 7/8 drawn from the deck: look at one of your own cards.
    case peekOwn(slot: Int)
    /// 9/10 drawn from the deck: look at one card belonging to another player.
    case spy(CardRef)
    /// J/Q drawn from the deck: swap any two cards on the table without looking.
    case blindSwap(CardRef, CardRef)
    /// Black K drawn from the deck: look at another player's card. Then `finishLook(swapWith:by:)` swaps it for
    /// one of yours, or keeps yours.
    case look(CardRef)
}

public struct StackAttempt: Codable, Equatable {
    /// The face-down card the player claims matches the top discard's rank.
    public var target: CardRef
    /// One of the stacker's own slots to hand over if `target` is another player's card and the stack is correct.
    /// If nil, the engine waits for `Engine.give(slot:by:)` instead.
    public var give: Int?

    public init(target: CardRef, give: Int? = nil) {
        self.target = target
        self.give = give
    }
}

public enum StackResult: Equatable {
    /// The card matched and went onto the discard pile. If `needsGive`, call `give(slot:by:)` next.
    case correct(card: Card, needsGive: Bool)
    /// The card didn't match. It stays face down where it was. A penalty card went into
    /// `penaltySlot` of the stacker's hand, unless the deck was empty. Stacking is locked for the turn.
    case wrong(revealed: Card, penaltySlot: Int?)
    /// The stack was correct and emptied a hand, so the game is over.
    case gameOver(card: Card)
}

/// Turn progress that is not part of the message. It's Codable so a half-finished turn can be saved and restored.
public struct TurnState: Codable, Equatable {
    public var player: Int
    public var mainDone = false
    public var stackingLocked = false
    /// A card taken from the deck or the discard pile that hasn't been resolved yet. Only the acting player sees it.
    public var held: Int?
    public var heldFrom: Source?
    /// Another player's slot emptied by a correct stack, waiting for one of the stacker's cards.
    public var pendingGive: CardRef?
    /// A card looked at with a black King, waiting for the choice to swap it for one of the player's own.
    public var pendingLook: CardRef?
    public var log: [String] = []
    public var refs: [CardRef] = []

    public init(player: Int) {
        self.player = player
    }
}

// MARK: - Engine

/// Works through one turn step by step on a working copy of the game.
///
/// Typical turn: optional `stack`s → `draw` (optional, makes the draw final before choosing) → `perform`
/// → optional `stack`s → `endTurn`. Every step validates everything before changing anything, so a step
/// that throws leaves the engine untouched.
public struct Engine: Codable, Equatable {
    public private(set) var state: GameState
    public private(set) var turnState: TurnState

    public init(state: GameState) {
        self.state = state
        self.turnState = TurnState(player: state.turn)
    }

    /// Restores a turn that was saved mid-way.
    public init(state: GameState, turnState: TurnState) {
        self.state = state
        self.turnState = turnState
    }

    // MARK: Queries

    public var isPlaying: Bool { state.phase == .playing }
    public var isFinished: Bool { state.phase == .finished }

    public func isTurn(of playerID: String) -> Bool {
        isPlaying && state.currentPlayer?.id == playerID
    }

    public var heldCard: Card? { turnState.held.map { Card($0) } }

    /// The power available for the held card, if it came from the deck.
    public var heldPower: Power? {
        turnState.heldFrom == .deck ? heldCard?.power : nil
    }

    private var isBusy: Bool { turnState.held != nil || turnState.pendingGive != nil || turnState.pendingLook != nil }

    public var canStack: Bool {
        isPlaying && !turnState.stackingLocked && !isBusy && !state.discard.isEmpty
    }

    public var canDraw: Bool { isPlaying && !turnState.mainDone && !isBusy }
    public var canDrawFromDeck: Bool { canDraw && !state.deck.isEmpty }
    public var canCallCabo: Bool { canDraw && state.cabo == nil }
    public var canEndTurn: Bool { isPlaying && turnState.mainDone && !isBusy }

    /// True once anything irreversible has happened this turn.
    public var hasActed: Bool {
        turnState.mainDone || isBusy || !turnState.log.isEmpty
    }

    // MARK: Steps

    /// Takes the top card of the deck or discard pile into your hand. The draw is final; resolve it with `perform`
    /// (or `putBack` for a discard-pile card).
    @discardableResult
    public mutating func draw(from source: Source, by playerID: String) throws -> Card {
        _ = try actor(playerID)
        try requireMainAvailable()
        guard turnState.held == nil else { throw CaboError.holdingCard }
        let card: Int
        switch source {
        case .deck:
            guard let top = state.deck.popLast() else { throw CaboError.deckEmpty }
            card = top
        case .discard:
            guard let top = state.discard.popLast() else { throw CaboError.discardEmpty }
            card = top
        }
        turnState.held = card
        turnState.heldFrom = source
        return Card(card)
    }

    /// Returns a card taken from the discard pile. Taking it revealed nothing, so this is allowed.
    public mutating func putBack(by playerID: String) throws {
        _ = try actor(playerID)
        guard let card = turnState.held else { throw CaboError.notHoldingCard }
        guard turnState.heldFrom == .discard else { throw CaboError.wrongSource }
        state.discard.append(card)
        turnState.held = nil
        turnState.heldFrom = nil
    }

    /// Performs the turn's main action. Returns the card revealed to the acting player by a peek or spy.
    @discardableResult
    public mutating func perform(_ action: MainAction, by playerID: String) throws -> Card? {
        let me = try actor(playerID)
        try requireMainAvailable()

        if case .callCabo = action {
            guard turnState.held == nil else { throw CaboError.holdingCard }
            guard state.cabo == nil else { throw CaboError.caboAlreadyCalled }
            state.cabo = me
            turnState.mainDone = true
            log("called Cambio!")
            return nil
        }

        // Work out which card is in play without changing anything yet.
        var source = Source.deck
        if case .swap(let s, _) = action { source = s }
        let cardID: Int
        if let held = turnState.held {
            guard turnState.heldFrom == source else { throw CaboError.wrongSource }
            cardID = held
        } else {
            switch source {
            case .deck:
                guard let top = state.deck.last else { throw CaboError.deckEmpty }
                cardID = top
            case .discard:
                guard let top = state.discard.last else { throw CaboError.discardEmpty }
                cardID = top
            }
        }
        let drawn = Card(cardID)

        // Validate the action.
        switch action {
        case .callCabo:
            break
        case .swap(_, let slot):
            _ = try card(at: CardRef(p: me, s: slot))
        case .discard:
            break
        case .peekOwn(let slot):
            guard drawn.power == .peek else { throw CaboError.illegalPower }
            _ = try card(at: CardRef(p: me, s: slot))
        case .spy(let ref):
            guard drawn.power == .spy else { throw CaboError.illegalPower }
            guard ref.p != me else { throw CaboError.mustTargetOpponent }
            _ = try card(at: ref)
        case .blindSwap(let a, let b):
            guard drawn.power == .swap else { throw CaboError.illegalPower }
            guard a != b else { throw CaboError.sameCard }
            _ = try card(at: a)
            _ = try card(at: b)
        case .look(let ref):
            guard drawn.power == .lookAndSwap else { throw CaboError.illegalPower }
            guard ref.p != me else { throw CaboError.mustTargetOpponent }
            _ = try card(at: ref)
        }

        // Commit the draw.
        if turnState.held == nil {
            switch source {
            case .deck: _ = state.deck.popLast()
            case .discard: _ = state.discard.popLast()
            }
        }
        turnState.held = nil
        turnState.heldFrom = nil
        turnState.mainDone = true

        // Apply the action.
        var revealed: Card?
        switch action {
        case .callCabo:
            break
        case .swap(let source, let slot):
            let old = Card(state.players[me].hand[slot]!)
            state.players[me].hand[slot] = cardID
            state.discard.append(old.id)
            addRef(CardRef(p: me, s: slot))
            switch source {
            case .deck: log("drew from the deck and swapped out \(old.withArticle)")
            case .discard: log("took the \(drawn) and swapped out \(old.withArticle)")
            }
        case .discard:
            state.discard.append(cardID)
            log("drew and discarded \(drawn)")
        case .peekOwn(let slot):
            state.discard.append(cardID)
            let ref = CardRef(p: me, s: slot)
            revealed = state.card(at: ref)
            addRef(ref)
            log("used \(drawn.withArticle) to peek at one of their cards")
        case .spy(let ref):
            state.discard.append(cardID)
            revealed = state.card(at: ref)
            addRef(ref)
            log("used \(drawn.withArticle) to look at one of \(name(ref.p))'s cards")
        case .blindSwap(let a, let b):
            state.discard.append(cardID)
            let cardA = state.players[a.p].hand[a.s]
            state.players[a.p].hand[a.s] = state.players[b.p].hand[b.s]
            state.players[b.p].hand[b.s] = cardA
            addRef(a)
            addRef(b)
            log("used \(drawn.withArticle) to \(blindSwapPhrase(a, b, me: me))")
        case .look(let ref):
            state.discard.append(cardID)
            revealed = state.card(at: ref)
            addRef(ref)
            turnState.pendingLook = ref
            log("used \(drawn.withArticle) to look at one of \(name(ref.p))'s cards")
        }
        return revealed
    }

    /// After a black King's look: swaps the card looked at for one of your own (`slot`), or keeps your cards (nil).
    public mutating func finishLook(swapWith slot: Int?, by playerID: String) throws {
        let me = try actor(playerID)
        guard let target = turnState.pendingLook else { throw CaboError.noPendingLook }
        if let slot = slot {
            let mine = CardRef(p: me, s: slot)
            _ = try card(at: mine)
            let myCard = state.players[me].hand[slot]
            state.players[me].hand[slot] = state.players[target.p].hand[target.s]
            state.players[target.p].hand[target.s] = myCard
            addRef(mine)
        }
        // Finish the "used a K♠ to look at..." line, which is always the last one.
        if let last = turnState.log.indices.last {
            turnState.log[last] += slot == nil ? " but didn't swap" : " and swapped for it"
        }
        turnState.pendingLook = nil
    }

    /// Claims a face-down card has the same rank as the top discard.
    public mutating func stack(_ attempt: StackAttempt, by playerID: String) throws -> StackResult {
        let me = try actor(playerID)
        guard turnState.pendingGive == nil else { throw CaboError.mustGiveCard }
        guard turnState.pendingLook == nil else { throw CaboError.mustFinishLook }
        guard turnState.held == nil else { throw CaboError.holdingCard }
        guard !turnState.stackingLocked else { throw CaboError.stackingLocked }
        guard let top = state.topDiscard else { throw CaboError.discardEmpty }
        let target = try card(at: attempt.target)
        let isOwn = attempt.target.p == me
        if let give = attempt.give {
            guard !isOwn else { throw CaboError.giveNotAllowed }
            _ = try card(at: CardRef(p: me, s: give))
        }

        addRef(attempt.target)

        guard target.rank == top.rank else {
            turnState.stackingLocked = true
            var penaltySlot: Int?
            if let penalty = state.deck.popLast() {
                state.players[me].hand.append(penalty)
                let slot = state.players[me].hand.count - 1
                penaltySlot = slot
                addRef(CardRef(p: me, s: slot))
            }
            let whose = isOwn ? "their own card" : "\(name(attempt.target.p))'s card"
            let outcome = penaltySlot == nil ? "No penalty card, the deck is empty." : "Penalty card!"
            log("tried to stack \(Card.rankWithArticle(top.rank)) on \(whose) — it was \(target.withArticle). \(outcome)")
            return .wrong(revealed: target, penaltySlot: penaltySlot)
        }

        state.players[attempt.target.p].hand[attempt.target.s] = nil
        state.discard.append(target.id)

        if isOwn {
            log("stacked \(target.withArticle) ✓")
            return finishIfHandEmpty() ? .gameOver(card: target) : .correct(card: target, needsGive: false)
        }

        log("stacked \(name(attempt.target.p))'s \(target) ✓")
        turnState.pendingGive = attempt.target
        guard let give = attempt.give else {
            return .correct(card: target, needsGive: true)
        }
        let over = try self.give(slot: give, by: playerID)
        return over ? .gameOver(card: target) : .correct(card: target, needsGive: false)
    }

    /// After a correct stack on another player's card: moves one of your cards, unseen, into their empty slot.
    /// Returns true if that emptied your hand and ended the game.
    @discardableResult
    public mutating func give(slot: Int, by playerID: String) throws -> Bool {
        let me = try actor(playerID)
        guard let target = turnState.pendingGive else { throw CaboError.noPendingGive }
        let mine = CardRef(p: me, s: slot)
        let given = try card(at: mine)
        state.players[me].hand[slot] = nil
        state.players[target.p].hand[target.s] = given.id
        turnState.pendingGive = nil
        addRef(mine)
        addRef(target)
        log("gave \(name(target.p)) a card")
        return finishIfHandEmpty()
    }

    /// Ends the turn: checks end conditions (empty hand, empty deck, Cambio round over), else passes the turn on.
    public mutating func endTurn(by playerID: String) throws {
        _ = try actor(playerID)
        guard turnState.pendingGive == nil else { throw CaboError.mustGiveCard }
        guard turnState.pendingLook == nil else { throw CaboError.mustFinishLook }
        guard turnState.held == nil else { throw CaboError.holdingCard }
        guard turnState.mainDone else { throw CaboError.mainActionRequired }

        if finishIfHandEmpty() { return }
        if state.deck.isEmpty {
            finish(.deckEmpty)
            return
        }
        let next = (state.turn + 1) % state.players.count
        if state.cabo == next {
            finish(.cabo)
            return
        }
        commitLastAction()
        state.turn = next
        state.seq += 1
        turnState = TurnState(player: next)
    }

    // MARK: Helpers

    private func actor(_ playerID: String) throws -> Int {
        guard state.phase == .playing else { throw CaboError.gameNotPlaying }
        guard let current = state.currentPlayer, current.id == playerID, turnState.player == state.turn else {
            throw CaboError.notYourTurn
        }
        return state.turn
    }

    private func requireMainAvailable() throws {
        guard turnState.pendingGive == nil else { throw CaboError.mustGiveCard }
        guard !turnState.mainDone else { throw CaboError.mainActionAlreadyDone }
    }

    private func card(at ref: CardRef) throws -> Card {
        guard state.players.indices.contains(ref.p), state.players[ref.p].hand.indices.contains(ref.s) else {
            throw CaboError.invalidRef
        }
        guard let id = state.players[ref.p].hand[ref.s] else { throw CaboError.emptySlot }
        return Card(id)
    }

    private func name(_ p: Int) -> String { state.players[p].name }

    private func blindSwapPhrase(_ a: CardRef, _ b: CardRef, me: Int) -> String {
        if a.p == b.p {
            return a.p == me ? "swap two of their own cards" : "swap two of \(name(a.p))'s cards"
        }
        func owner(_ ref: CardRef) -> String {
            ref.p == me ? "one of their cards" : "one of \(name(ref.p))'s cards"
        }
        return "swap \(owner(a)) with \(owner(b))"
    }

    private mutating func log(_ line: String) {
        turnState.log.append(line)
    }

    private mutating func addRef(_ ref: CardRef) {
        if !turnState.refs.contains(ref) { turnState.refs.append(ref) }
    }

    private mutating func commitLastAction() {
        let me = turnState.player
        let text = turnState.log.isEmpty
            ? "\(name(me)) ended their turn"
            : "\(name(me)) " + turnState.log.joined(separator: " · ")
        state.last = LastAction(by: me, text: text, refs: turnState.refs)
    }

    /// Ends the game right away if any hand is empty (rule 1 of the end checks).
    private mutating func finishIfHandEmpty() -> Bool {
        guard state.players.contains(where: { $0.hasEmptyHand }) else { return false }
        finish(.emptyHand)
        return true
    }

    private mutating func finish(_ reason: EndReason) {
        commitLastAction()
        state.phase = .finished
        state.end = reason
        state.seq += 1
    }
}
