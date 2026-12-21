import Foundation

/// Message encoding: JSON → base64url → a single URL query item `s`.
extension GameState {
    public static let queryItemName = "s"

    /// base64url-encoded JSON.
    /// A game from an older version goes out at the current version: it's being played by the current rules now.
    public func encoded() throws -> String {
        var current = self
        current.v = max(v, GameState.currentVersion)
        let data = try JSONEncoder().encode(current)
        return Base64URL.encode(data)
    }

    /// A URL for `MSMessage.url`, e.g. `?s=eyJ2Ijox...`
    public func url() throws -> URL {
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: GameState.queryItemName, value: try encoded())]
        guard let url = components.url else { throw CaboError.badEncoding }
        return url
    }

    public static func decode(_ string: String) throws -> GameState {
        guard let data = Base64URL.decode(string) else { throw CaboError.badEncoding }

        struct Header: Decodable { var v: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else {
            throw CaboError.badEncoding
        }
        guard header.v <= currentVersion else { throw CaboError.unsupportedVersion(header.v) }

        let state: GameState
        do {
            state = try JSONDecoder().decode(GameState.self, from: data)
        } catch {
            throw CaboError.badEncoding
        }
        try state.validate()
        return state
    }

    public static func decode(url: URL) throws -> GameState {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let value = components.queryItems?.first(where: { $0.name == queryItemName })?.value
        else { throw CaboError.badEncoding }
        return try decode(value)
    }

    /// Rejects malformed state from a message so the app never indexes out of range or builds an invalid card.
    public func validate() throws {
        guard (1...GameState.maxPlayers).contains(players.count) else { throw CaboError.badEncoding }
        let ids = players.map { $0.id }
        guard Set(ids).count == ids.count, !ids.contains(""), ids.contains(host) else {
            throw CaboError.badEncoding
        }
        guard players.indices.contains(turn) else { throw CaboError.badEncoding }
        if let cabo = cabo, !players.indices.contains(cabo) { throw CaboError.badEncoding }

        let cards = deck + discard + players.flatMap { $0.hand.compactMap { $0 } }
        guard cards.allSatisfy({ (0..<Card.count).contains($0) }), Set(cards).count == cards.count else {
            throw CaboError.badEncoding
        }

        if let last = last {
            guard players.indices.contains(last.by) else { throw CaboError.badEncoding }
            for ref in last.refs where !(players.indices.contains(ref.p) && players[ref.p].hand.indices.contains(ref.s)) {
                throw CaboError.badEncoding
            }
        }
        if phase == .finished && end == nil { throw CaboError.badEncoding }
    }
}

enum Base64URL {
    static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func decode(_ string: String) -> Data? {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }
}
