import Foundation

/// Scores as players read them: "7", "0", "−1" (a real minus sign).
public enum Points {
    public static func text(_ points: Int) -> String {
        points < 0 ? "\u{2212}\(-points)" : "\(points)"
    }
}

/// Card suits. Card ids 0...51 run A–K of spades, then hearts, diamonds, clubs; 52 and 53 are the black and
/// red Jokers, which have no suit.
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
    /// Black K: look at another player's card, then swap it for one of yours or keep yours.
    case lookAndSwap

    public var title: String {
        switch self {
        case .peek: return "Peek"
        case .spy: return "Spy"
        case .swap: return "Swap"
        case .lookAndSwap: return "Look & swap"
        }
    }
}

/// A playing card. Game state stores cards as plain ints; this wraps one to compute its properties.
public struct Card: Hashable, Identifiable, CustomStringConvertible {
    /// 52 suited cards and 2 Jokers.
    public static let count = 54
    public static let all: [Card] = (0..<count).map { Card($0) }
    public static let blackJoker = Card(52)
    public static let redJoker = Card(53)

    public let id: Int

    public init(_ id: Int) {
        precondition((0..<Card.count).contains(id), "Card id out of range: \(id)")
        self.id = id
    }

    public init(rank: Int, suit: Suit) {
        precondition((1...13).contains(rank), "Rank out of range: \(rank)")
        self.init(suit.rawValue * 13 + rank - 1)
    }

    public var isJoker: Bool { id >= 52 }
    /// 1 (ace) ... 13 (king), and 0 for a Joker. Stacking matches on rank, so a Joker stacks on a Joker.
    public var rank: Int { isJoker ? 0 : id % 13 + 1 }
    /// Nil for a Joker.
    public var suit: Suit? { isJoker ? nil : Suit(rawValue: id / 13) }
    public var isRed: Bool { isJoker ? id == 53 : suit!.isRed }

    /// Points this card scores. A = 1, 2–10 face value, J = 11, Q = 12, black K = 13, red K = −1, Joker = 0.
    public var value: Int {
        if isJoker { return 0 }
        if rank == 13 && isRed { return -1 }
        return rank
    }

    /// "A", "2" ... "10", "J", "Q", "K", "Joker".
    public var rankName: String { Card.rankName(rank) }

    /// The suit symbol, or a star for a Joker.
    public var symbol: String { suit?.symbol ?? "★" }

    public var power: Power? {
        switch rank {
        case 7, 8: return .peek
        case 9, 10: return .spy
        case 11, 12: return .swap
        case 13: return isRed ? nil : .lookAndSwap
        default: return nil
        }
    }

    /// "9♥", "Joker"
    public var description: String { isJoker ? "Joker" : rankName + symbol }

    /// "9 of hearts", "king of diamonds", "red joker", for VoiceOver.
    public var spokenName: String {
        guard let suit = suit else { return isRed ? "red joker" : "black joker" }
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

    /// "a 9♥", "an 8♣", "an A♠", "a Joker"
    public var withArticle: String { Card.article(forRank: rank) + " " + description }

    public static func rankName(_ rank: Int) -> String {
        switch rank {
        case 0: return "Joker"
        case 1: return "A"
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        default: return String(rank)
        }
    }

    /// "a 7", "an 8", "an A", "a Joker"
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
