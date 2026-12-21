import Foundation
import Messages
import CaboEngine

/// A fixed game situation, as one player sees it, plus the taps to get there.
struct Scenario: Identifiable {
    enum Step {
        case action(TableAction)
        case tap(Int, Int)
        case tapDeck
        case tapDiscard
        case hideResults
        case showRules
        /// Close and reopen the bubble, and check the turn in progress comes back exactly.
        case reopen
    }

    let id: String
    let title: String
    var style: MSMessagesAppPresentationStyle = .expanded
    /// Player index to view as. An index with no player (like 9) views as an outsider.
    var viewer = 0
    var peeked = true
    /// Screens that are meant to scroll (like the rules), so vertical scrolling isn't a warning.
    var scrolls = false
    /// What this "phone" has seen of the game before opening the bubble.
    var history: GameController.PreviewHistory = .fresh
    var make: () -> GameState?
    var steps: [Step] = []
}

extension Scenario {
    private static func hands(_ count: Int) -> [[String?]] { Array(Fixture.hands.prefix(count)) }

    static let all: [Scenario] = [
        // Compact and lobby
        Scenario(id: "compact-new", title: "Compact · no game yet", style: .compact, make: { nil }),
        Scenario(id: "new-game", title: "New game form", make: { nil }),
        Scenario(id: "lobby-host-alone", title: "Lobby · host, alone", make: { Fixture.lobby(players: 1) }),
        Scenario(id: "lobby-host-ready", title: "Lobby · host, ready to start", make: { Fixture.lobby(players: 2) }),
        Scenario(id: "lobby-invited", title: "Lobby · invited, not joined", viewer: 9, make: { Fixture.lobby(players: 2) }),
        Scenario(id: "lobby-full", title: "Lobby · full, waiting for host", viewer: 2, make: { Fixture.lobby(players: 4) }),
        Scenario(id: "compact-your-turn", title: "Compact · your turn", style: .compact,
                 make: { Fixture.table(hands(3)) }),
        Scenario(id: "compact-waiting", title: "Compact · waiting, Cambio called", style: .compact,
                 make: { Fixture.table(hands(3), turn: 1, cabo: 2) }),
        Scenario(id: "compact-invited", title: "Compact · invited to a lobby", style: .compact, viewer: 9,
                 make: { Fixture.lobby(players: 2) }),
        Scenario(id: "compact-finished", title: "Compact · game over, you won", style: .compact,
                 make: {
                     Fixture.table([["AS", "2S"], ["9S", "2H", "JD", "4C"]], cabo: 0, phase: .finished, end: .cabo,
                                   last: LastAction(by: 1, text: "James drew and discarded 6♣"))
                 }),

        // Table, start of turn
        Scenario(id: "peek", title: "Opening peek", peeked: false, make: { Fixture.table(hands(2)) }),
        Scenario(id: "before-main-2p", title: "Your turn · 2 players",
                 make: { Fixture.table(hands(2), last: LastAction(by: 1, text: "James drew and discarded 6♣")) }),
        Scenario(id: "before-main-4p", title: "Your turn · 4 players", make: { Fixture.table(hands(4)) }),

        // Drawn card
        Scenario(id: "holding-deck", title: "Drew a card (no power)",
                 make: { Fixture.table(hands(2), deckTop: ["4D"]) }, steps: [.action(.drawFromDeck)]),
        Scenario(id: "holding-power", title: "Drew a 9 (spy power)",
                 make: { Fixture.table(hands(3), deckTop: ["9C"]) }, steps: [.action(.drawFromDeck)]),
        Scenario(id: "holding-discard", title: "Took the discard",
                 make: { Fixture.table(hands(2)) }, steps: [.action(.takeDiscard)]),

        // Powers
        Scenario(id: "choose-spy", title: "Spy · choosing a card",
                 make: { Fixture.table(hands(3), deckTop: ["10H"]) },
                 steps: [.action(.drawFromDeck), .action(.usePower)]),
        Scenario(id: "choose-swap", title: "Blind swap · one card picked",
                 make: { Fixture.table(hands(4), deckTop: ["JH"]) },
                 steps: [.action(.drawFromDeck), .action(.usePower), .tap(1, 0)]),
        Scenario(id: "choose-look", title: "Black King · choosing a card",
                 make: { Fixture.table(hands(3), deckTop: ["KS"]) },
                 steps: [.action(.drawFromDeck), .action(.usePower)]),
        Scenario(id: "trading", title: "Black King · swap or keep",
                 make: { Fixture.table(hands(3), deckTop: ["KC"]) },
                 steps: [.action(.drawFromDeck), .action(.usePower), .tap(1, 2)]),
        Scenario(id: "trading-4p", title: "Black King · swap or keep, 4 players",
                 make: { Fixture.table(hands(4), deckTop: ["KS"]) },
                 steps: [.action(.drawFromDeck), .action(.usePower), .tap(2, 3)]),
        Scenario(id: "revealing-peek", title: "Peek · card revealed",
                 make: { Fixture.table(hands(2), deckTop: ["8C"]) },
                 steps: [.action(.drawFromDeck), .action(.usePower), .tap(0, 1)]),

        // Stacking
        Scenario(id: "stacking", title: "Stacking · choosing a card",
                 make: { Fixture.table(hands(3)) }, steps: [.action(.startStacking)]),
        Scenario(id: "wrong-stack", title: "Wrong stack · penalty card",
                 make: { Fixture.table(hands(2), discard: ["5D", "4D"]) },
                 steps: [.action(.startStacking), .tap(0, 0)]),
        Scenario(id: "giving", title: "Correct stack on James · give a card",
                 make: { Fixture.table(hands(3), discard: ["5D", "9H"]) },
                 steps: [.action(.startStacking), .tap(1, 0)]),

        // End of turn, waiting
        Scenario(id: "after-main", title: "After drawing · stack or end turn",
                 make: { Fixture.table(hands(2), deckTop: ["2D"]) },
                 steps: [.action(.drawFromDeck), .action(.discardHeld)]),
        Scenario(id: "waiting-4p", title: "Waiting · last move highlighted",
                 make: {
                     Fixture.table(hands(4), turn: 2, last: LastAction(
                         by: 1,
                         text: "James used a J♠ to swap one of their cards with one of Adarsh's cards",
                         refs: [CardRef(p: 1, s: 0), CardRef(p: 0, s: 2)]
                     ))
                 }),
        Scenario(id: "cabo-round", title: "Your turn · Cambio called",
                 make: { Fixture.table(hands(3), cabo: 1, last: LastAction(by: 1, text: "James called Cambio!")) }),

        // Layout stress
        Scenario(id: "penalties-4p", title: "4 players · many penalty cards",
                 make: {
                     Fixture.table([
                         ["7S", "KD", "3H", "QC", "2C", nil, "6H"],
                         ["9S", "2H", "JD", "4C", "8S", "AD"],
                         ["AS", "6D", "10C", "8H", "4S"],
                         ["5S", "KH", "3C", "9D", "10D", "QD", "7C", "2D"],
                     ])
                 }),
        Scenario(id: "long-names-4p", title: "4 players · long nicknames",
                 make: {
                     Fixture.table(hands(4), cabo: 3, names: ["Alexandria Q", "Bartholomew Longname", "Christopher", "Daniela Fernandez"])
                 }),

        // Game over
        Scenario(id: "finished-2p", title: "Game over · 2 players",
                 make: {
                     Fixture.table([["7S", nil, "3H", "QC"], ["9S", "2H", "JD", "4C"]], cabo: 0, phase: .finished, end: .cabo,
                                   last: LastAction(by: 1, text: "James drew and discarded 6♣"))
                 }),
        Scenario(id: "finished-4p-tie", title: "Game over · 4 players, tie",
                 make: {
                     Fixture.table([["AS", "2S", nil, nil], ["3D", "XB"], ["KD", "4C"], ["10S", "9C", "QH", "4H"]],
                                   cabo: 0, phase: .finished, end: .cabo)
                 }),
        Scenario(id: "finished-table", title: "Game over · results closed", viewer: 3,
                 make: {
                     Fixture.table([["AS", "2S", nil, nil], ["3D", "XB"], ["KD", "4C"], ["10S", "9C", "QH", "4H"]],
                                   cabo: 0, phase: .finished, end: .cabo)
                 },
                 steps: [.hideResults]),

        Scenario(id: "finished-penalty", title: "Game over · caller wasn't lowest",
                 make: {
                     Fixture.table([["4S", "3H", "2C", nil], ["AH", "KD", "2D", "XR"], ["6S", "KS", "8D"]],
                                   cabo: 0, phase: .finished, end: .cabo)
                 }),
        Scenario(id: "finished-penalty-table", title: "Game over · penalty, results closed",
                 make: {
                     Fixture.table([["4S", "3H", "2C", nil], ["AH", "KD", "2D", "XR"], ["6S", "KS", "8D"]],
                                   cabo: 0, phase: .finished, end: .cabo)
                 },
                 steps: [.hideResults]),
        Scenario(id: "jokers-peek", title: "Opening peek · a Joker and a red King", peeked: false,
                 make: { Fixture.table([["9S", "XR", "QC", "KH"], ["2H", "XB", "JD", "4C"]]) }),

        // Other screens
        Scenario(id: "rules", title: "Rules sheet", scrolls: true, make: { Fixture.table(hands(2)) }, steps: [.showRules]),
        Scenario(id: "seat-picker", title: "Simulator · pick your seat", viewer: 9, make: { Fixture.table(hands(3)) }),

        // Hardening
        Scenario(id: "stale-bubble", title: "Old bubble · newer move exists", history: .newerMoveSeen,
                 make: { Fixture.table(hands(3)) }),
        Scenario(id: "stale-rematch", title: "Old bubble · replaced by a rematch", history: .rematchSeen,
                 make: {
                     Fixture.table([["7S", nil, "3H", "QC"], ["9S", "2H", "JD", "4C"]], cabo: 0, phase: .finished, end: .cabo)
                 }),
        Scenario(id: "reopen-holding", title: "Reopen mid-turn · still holding the card",
                 make: { Fixture.table(hands(2), deckTop: ["9C"]) },
                 steps: [.action(.drawFromDeck), .reopen]),
        Scenario(id: "reopen-after-miss", title: "Reopen after a wrong stack · penalty stays",
                 make: { Fixture.table(hands(2), discard: ["5D", "4D"]) },
                 steps: [.action(.startStacking), .tap(0, 0), .reopen]),
        Scenario(id: "deck-empty", title: "Your turn · deck is empty",
                 make: {
                     var state = Fixture.table(hands(2), cabo: 1)
                     state.discard += state.deck
                     state.deck = []
                     return state
                 }),
        Scenario(id: "last-card", title: "Stack your last card · instant win",
                 make: { Fixture.table([[nil, "9H", nil, nil], ["9S", "2H", "JD", "4C"]], discard: ["5D", "9C"]) },
                 steps: [.action(.startStacking), .tap(0, 1)]),

        // Motion: the last step is the one a filmstrip records.
        Scenario(id: "film-swap", title: "Motion · swap a drawn card in",
                 make: { Fixture.table(hands(3), deckTop: ["4D"]) },
                 steps: [.action(.drawFromDeck), .tap(0, 2)]),
        Scenario(id: "film-stack-own", title: "Motion · correct stack on your card",
                 make: { Fixture.table(hands(3), discard: ["5D", "3S"]) },
                 steps: [.action(.startStacking), .tap(0, 2)]),
        Scenario(id: "film-give", title: "Motion · give a card after stacking James's",
                 make: { Fixture.table(hands(3), discard: ["5D", "9H"]) },
                 steps: [.action(.startStacking), .tap(1, 0), .tap(0, 3)]),
        Scenario(id: "film-blind-swap", title: "Motion · blind swap two cards",
                 make: { Fixture.table(hands(3), deckTop: ["JH"]) },
                 steps: [.action(.drawFromDeck), .action(.usePower), .tap(1, 0), .tap(0, 1)]),
    ]
}

/// Builds consistent game states for previews.
enum Fixture {
    static let names = ["Adarsh", "James", "Priya", "Sam"]
    static let hands: [[String?]] = [
        ["7S", "KD", "3H", "QC"],
        ["9S", "2H", "JD", "4C"],
        ["AS", "6D", "10C", "8H"],
        ["5S", "KH", "3C", "9D"],
    ]

    static func id(_ player: Int) -> String { "P\(player)" }

    /// Card id from shorthand like "9H", "10S", "KD", or "XB" / "XR" for the black / red Joker.
    static func card(_ text: String) -> Int {
        if text == "XB" { return Card.blackJoker.id }
        if text == "XR" { return Card.redJoker.id }
        let suits: [Character: Suit] = ["S": .spades, "H": .hearts, "D": .diamonds, "C": .clubs]
        let faces: [String: Int] = ["A": 1, "J": 11, "Q": 12, "K": 13]
        let rankText = String(text.dropLast())
        return Card(rank: faces[rankText] ?? Int(rankText)!, suit: suits[text.last!]!).id
    }

    /// A game in progress with these hands and discard pile. Every other card goes in the deck;
    /// `deckTop` are the next cards to be drawn, the very next one last.
    static func table(
        _ hands: [[String?]],
        discard: [String] = ["5D"],
        deckTop: [String] = [],
        turn: Int = 0,
        cabo: Int? = nil,
        phase: Phase = .playing,
        end: EndReason? = nil,
        last: LastAction? = nil,
        names: [String] = names
    ) -> GameState {
        let handIDs = hands.map { $0.map { $0.map(card) } }
        let discardIDs = discard.map(card)
        let topIDs = deckTop.map(card)
        let used = handIDs.flatMap { $0.compactMap { $0 } } + discardIDs + topIDs
        precondition(Set(used).count == used.count, "a card is used twice in a fixture")
        var rest = (0..<Card.count).filter { !used.contains($0) }
        var rng = FixtureRNG(seed: 7)
        rest.shuffle(using: &rng)
        let players = hands.indices.map { Player(id: id($0), name: names[$0], hand: handIDs[$0]) }
        return GameState(
            id: "preview", seq: 12, phase: phase, host: id(0), players: players,
            deck: rest + topIDs, discard: discardIDs, turn: turn, cabo: cabo, last: last, end: end
        )
    }

    static func lobby(players count: Int) -> GameState {
        var state = try! GameState.newLobby(hostID: id(0), name: names[0])
        for p in 1..<max(count, 1) {
            try! state.join(id: id(p), name: names[p])
        }
        return state
    }

    /// A freshly dealt game with a random first player, for pass-and-play.
    static func dealt(players count: Int) -> GameState {
        var state = lobby(players: count)
        try! state.start(by: id(0))
        return state
    }
}

/// SplitMix64, so fixtures are the same every run.
struct FixtureRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
