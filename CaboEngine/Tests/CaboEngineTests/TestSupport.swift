import XCTest
@testable import CaboEngine

/// Card id from shorthand like "9H", "10S", "KD", "AC", or "XB" / "XR" for the black / red Joker.
func c(_ text: String) -> Int {
    if text == "XB" { return Card.blackJoker.id }
    if text == "XR" { return Card.redJoker.id }
    let suits: [Character: Suit] = ["S": .spades, "H": .hearts, "D": .diamonds, "C": .clubs]
    let faces: [String: Int] = ["A": 1, "J": 11, "Q": 12, "K": 13]
    let suit = suits[text.last!]!
    let rankText = String(text.dropLast())
    let rank = faces[rankText] ?? Int(rankText)!
    return Card(rank: rank, suit: suit).id
}

func card(_ text: String) -> Card { Card(c(text)) }

func ref(_ p: Int, _ s: Int) -> CardRef { CardRef(p: p, s: s) }

let testIDs = ["A", "B", "C", "D"]
let testNames = ["Ann", "Ben", "Cat", "Dan"]

/// Builds a game in progress. Hands use card shorthand (nil = empty slot).
/// `deck` and `discard` are listed bottom to top: the LAST entry is the top card.
func makeEngine(
    _ hands: [[String?]],
    deck: [String] = ["2C", "3C", "4C"],
    discard: [String] = ["5D"],
    turn: Int = 0,
    cabo: Int? = nil
) -> Engine {
    let players = hands.enumerated().map { i, hand in
        Player(id: testIDs[i], name: testNames[i], hand: hand.map { $0.map(c) })
    }
    let state = GameState(
        id: "test-game",
        seq: 10,
        phase: .playing,
        host: "A",
        players: players,
        deck: deck.map(c),
        discard: discard.map(c),
        turn: turn,
        cabo: cabo
    )
    return Engine(state: state)
}

/// Deterministic RNG (SplitMix64) so shuffles are reproducible.
struct SeededRNG: RandomNumberGenerator {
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

/// A started game with `count` players, ids "A"..."D".
func startedGame(players count: Int, seed: UInt64 = 1) throws -> GameState {
    var rng = SeededRNG(seed: seed)
    var state = try GameState.newLobby(hostID: testIDs[0], name: testNames[0], using: &rng)
    for i in 1..<count {
        try state.join(id: testIDs[i], name: testNames[i])
    }
    try state.start(by: testIDs[0], using: &rng)
    return state
}

/// Every card id that exists in an engine, including a card held mid-turn.
func allCards(_ engine: Engine) -> [Int] {
    let s = engine.state
    return s.deck + s.discard + s.players.flatMap { $0.hand.compactMap { $0 } }
        + (engine.turnState.held.map { [$0] } ?? [])
}

func XCTAssertFullDeck(_ engine: Engine, file: StaticString = #filePath, line: UInt = #line) {
    let cards = allCards(engine)
    XCTAssertEqual(cards.count, 54, "card count", file: file, line: line)
    XCTAssertEqual(Set(cards), Set(0..<54), "every card exactly once", file: file, line: line)
}

func XCTAssertThrowsCabo<T>(
    _ expected: CaboError,
    _ expression: @autoclosure () throws -> T,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertThrowsError(try expression(), file: file, line: line) { error in
        XCTAssertEqual(error as? CaboError, expected, file: file, line: line)
    }
}

/// Asserts the step throws `expected` and leaves the engine exactly as it was.
func XCTAssertRejected(
    _ expected: CaboError,
    _ engine: inout Engine,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ step: (inout Engine) throws -> Void
) {
    let before = engine
    XCTAssertThrowsError(try step(&engine), file: file, line: line) { error in
        XCTAssertEqual(error as? CaboError, expected, file: file, line: line)
    }
    XCTAssertEqual(engine, before, "a rejected step must not change anything", file: file, line: line)
}
