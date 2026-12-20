import Foundation

/// Card suits. Card ids 0...51 run A–K of spades, then hearts, diamonds, clubs.
public enum Suit: Int, CaseIterable, Codable {
    case spades, hearts, diamonds, clubs

    public var symbol: String {
        switch self {
        case .spades: return "♠"
        case .hearts: return "♥"
        case .diamonds: return "♦"
        case .clubs: return "♣"
        }
    }

    public var name: String {
        switch self {
        case .spades: return "spades"
        case .hearts: return "hearts"
        case .diamonds: return "diamonds"
        case .clubs: return "clubs"
        }
    }

    public var isRed: Bool { self == .hearts || self == .diamonds }
}

/// The power a card has when it is drawn from the deck.
public enum Power: String, Codable, CaseIterable {
    /// 7 / 8: look at one of your own cards.
    case peek
    /// 9 / 10: look at one card belonging to another player.
    case spy
    /// J / Q: blind-swap any two cards on the table.
    case swap

    public var title: String {
        switch self {
        case .peek: return "Peek"
        case .spy: return "Spy"
        case .swap: return "Swap"
        }
    }
}

/// A playing card. Game state stores cards as plain ints; this wraps one to compute its properties.
public struct Card: Hashable, Identifiable, CustomStringConvertible {
    public static let count = 52
    public static let all: [Card] = (0..<count).map { Card($0) }

    public let id: Int

    public init(_ id: Int) {
        precondition((0..<Card.count).contains(id), "Card id out of range: \(id)")
        self.id = id
    }

    public init(rank: Int, suit: Suit) {
        precondition((1...13).contains(rank), "Rank out of range: \(rank)")
        self.init(suit.rawValue * 13 + rank - 1)
    }

    /// 1 (ace) ... 13 (king).
    public var rank: Int { id % 13 + 1 }
    public var suit: Suit { Suit(rawValue: id / 13)! }
    public var isRed: Bool { suit.isRed }

    /// Points this card scores. A = 1, 2–10 face value, J = 11, Q = 12, K♦ = 0, other kings 13.
    public var value: Int { (rank == 13 && suit == .diamonds) ? 0 : rank }

    /// "A", "2" ... "10", "J", "Q", "K".
    public var rankName: String { Card.rankName(rank) }

    public var power: Power? {
        switch rank {
        case 7, 8: return .peek
        case 9, 10: return .spy
        case 11, 12: return .swap
        default: return nil
        }
    }

    /// "9♥"
    public var description: String { rankName + suit.symbol }

    /// "9 of hearts", "king of diamonds", for VoiceOver.
    public var spokenName: String {
        let rankWord: String
        switch rank {
        case 1: rankWord = "ace"
        case 11: rankWord = "jack"
        case 12: rankWord = "queen"
        case 13: rankWord = "king"
        default: rankWord = String(rank)
        }
        return "\(rankWord) of \(suit.name)"
    }

    /// "a 9♥", "an 8♣", "an A♠"
    public var withArticle: String { Card.article(forRank: rank) + " " + description }

    public static func rankName(_ rank: Int) -> String {
        switch rank {
        case 1: return "A"
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        default: return String(rank)
        }
    }

    /// "a 7", "an 8", "an A"
    public static func rankWithArticle(_ rank: Int) -> String {
        article(forRank: rank) + " " + rankName(rank)
    }

    static func article(forRank rank: Int) -> String {
        (rank == 1 || rank == 8) ? "an" : "a"
    }
}

extension Card: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let id = try container.decode(Int.self)
        guard (0..<Card.count).contains(id) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Card id out of range: \(id)")
        }
        self.id = id
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }
}
