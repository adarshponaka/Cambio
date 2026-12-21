import Foundation

/// Points at one slot on the table: player index `p`, slot index `s`.
public struct CardRef: Codable, Hashable, CustomStringConvertible {
    public var p: Int
    public var s: Int

    public init(p: Int, s: Int) {
        self.p = p
        self.s = s
    }

    public var description: String { "(\(p),\(s))" }
}

public struct Player: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    /// Card ids by slot. `nil` is an empty slot. Slots never move, so indices stay stable all game.
    public var hand: [Int?]

    public init(id: String, name: String, hand: [Int?] = []) {
        self.id = id
        self.name = name
        self.hand = hand
    }

    /// Number of cards actually held (empty slots don't count).
    public var cardCount: Int { hand.reduce(0) { $0 + ($1 == nil ? 0 : 1) } }
    public var hasEmptyHand: Bool { cardCount == 0 }

    /// Sum of card values. Empty slots count 0. (The caller penalty is added in `GameState.scores()`.)
    public var total: Int { hand.compactMap { $0 }.reduce(0) { $0 + Card($1).value } }
}

/// What happened on the most recent turn. `text` never reveals hidden cards.
public struct LastAction: Codable, Equatable {
    public var by: Int
    public var text: String
    /// Cards involved, so the UI can highlight them.
    public var refs: [CardRef]

    public init(by: Int, text: String, refs: [CardRef] = []) {
        self.by = by
        self.text = text
        self.refs = refs
    }
}

public enum Phase: String, Codable {
    case lobby, playing, finished
}

public enum EndReason: String, Codable {
    case cabo, emptyHand, deckEmpty
}

/// Everything that travels inside an iMessage bubble.
public struct GameState: Codable, Equatable {
    /// 2: Jokers, red Kings at −1, the black King's look and swap, and the caller penalty. Older apps can't
    /// play by these rules, so they're told to update instead.
    public static let currentVersion = 2
    public static let minPlayers = 2
    public static let maxPlayers = 4
    public static let handSize = 4
    public static let maxNameLength = 20
    /// The "bottom two" cards each player sees once at the start (see `HandLayout`).
    public static let openingPeekSlots = [1, 3]
    /// Added to the Cambio caller's total if anyone finishes lower.
    public static let callerPenalty = 10

    public var v: Int
    public var id: String
    /// Goes up on every sent message.
    public var seq: Int
    public var phase: Phase
    /// Player id of the host.
    public var host: String
    /// 2...4 players once started. Order is fixed once the game starts.
    public var players: [Player]
    /// Top card is `.last`.
    public var deck: [Int]
    /// Top card is `.last`.
    public var discard: [Int]
    /// Index of the player whose turn it is.
    public var turn: Int
    /// Index of whoever called Cambio.
    public var cabo: Int?
    public var last: LastAction?
    public var end: EndReason?
    /// For a rematch: the id of the game it replaces, so phones can tell that game is over and done with.
    public var prev: String?

    public init(
        v: Int = GameState.currentVersion,
        id: String,
        seq: Int = 0,
        phase: Phase,
        host: String,
        players: [Player],
        deck: [Int] = [],
        discard: [Int] = [],
        turn: Int = 0,
        cabo: Int? = nil,
        last: LastAction? = nil,
        end: EndReason? = nil,
        prev: String? = nil
    ) {
        self.v = v
        self.id = id
        self.seq = seq
        self.phase = phase
        self.host = host
        self.players = players
        self.deck = deck
        self.discard = discard
        self.turn = turn
        self.cabo = cabo
        self.last = last
        self.end = end
        self.prev = prev
    }

    public func index(of playerID: String) -> Int? {
        players.firstIndex { $0.id == playerID }
    }

    public var hostIndex: Int? { index(of: host) }

    public var currentPlayer: Player? {
        players.indices.contains(turn) ? players[turn] : nil
    }

    public var topDiscard: Card? { discard.last.map { Card($0) } }

    /// The card in a slot, or nil if the ref is out of range or the slot is empty.
    public func card(at ref: CardRef) -> Card? {
        guard players.indices.contains(ref.p), players[ref.p].hand.indices.contains(ref.s),
              let id = players[ref.p].hand[ref.s] else { return nil }
        return Card(id)
    }

    /// Every non-empty slot on the table.
    public var occupiedRefs: [CardRef] {
        players.indices.flatMap { p in
            players[p].hand.indices.compactMap { s in
                players[p].hand[s] == nil ? nil : CardRef(p: p, s: s)
            }
        }
    }
}

/// Hands are laid out column-major in a 2-row grid: column `c` holds slot `2c` on top and `2c+1`
/// on the bottom. So the opening "bottom two" are slots 1 and 3, and penalty cards add new columns.
public enum HandLayout {
    public static func column(of slot: Int) -> Int { slot / 2 }
    public static func row(of slot: Int) -> Int { slot % 2 }
    public static func slot(column: Int, row: Int) -> Int { column * 2 + row }
    public static func columnCount(slotCount: Int) -> Int { (slotCount + 1) / 2 }
}
