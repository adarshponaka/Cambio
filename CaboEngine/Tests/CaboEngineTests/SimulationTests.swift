import XCTest
@testable import CaboEngine

/// Plays many complete random games through the public engine API and checks invariants after every step.
/// The bot only makes legal moves, so any thrown error is an engine bug.
final class SimulationTests: XCTestCase {
    func testRandomGamesKeepInvariantsAndAlwaysFinish() throws {
        var endings: [EndReason: Int] = [:]

        for seed in 0..<300 {
            var rng = SeededRNG(seed: UInt64(seed) &* 7919 &+ 13)
            let start = try startedGame(players: 2 + seed % 3, seed: UInt64(seed))
            var engine = Engine(state: start)
            var slotCounts = start.players.map { $0.hand.count }
            var seq = start.seq
            var turns = 0

            while engine.isPlaying && turns < 300 {
                turns += 1
                let me = engine.state.turn
                let id = engine.state.players[me].id

                try randomStacks(&engine, me: me, id: id, rng: &rng)
                if engine.isPlaying {
                    try randomMainAction(&engine, me: me, id: id, turns: turns, rng: &rng)
                    XCTAssertFullDeck(engine)
                }
                if engine.isPlaying {
                    try randomStacks(&engine, me: me, id: id, rng: &rng)
                }
                if engine.isPlaying {
                    if rng.next() % 4 == 0 {
                        // Save and restore mid-turn, as the app does.
                        engine = try JSONDecoder().decode(Engine.self, from: JSONEncoder().encode(engine))
                    }
                    try engine.endTurn(by: id)
                }

                XCTAssertFullDeck(engine)
                for (p, player) in engine.state.players.enumerated() {
                    XCTAssertGreaterThanOrEqual(player.hand.count, slotCounts[p], "slots never disappear")
                    slotCounts[p] = player.hand.count
                }
                XCTAssertEqual(engine.state.seq, seq + 1, "exactly one message per turn")
                seq = engine.state.seq
                XCTAssertEqual(try GameState.decode(url: engine.state.url()), engine.state)
            }

            XCTAssertTrue(engine.isFinished, "seed \(seed) didn't finish")
            if let end = engine.state.end { endings[end, default: 0] += 1 }
            if engine.state.end == .emptyHand {
                XCTAssertTrue(engine.state.players.contains { $0.hasEmptyHand })
            }
        }

        XCTAssertGreaterThan(endings[.cabo] ?? 0, 0, "\(endings)")
        XCTAssertGreaterThan(endings[.deckEmpty] ?? 0, 0, "\(endings)")
        XCTAssertGreaterThan(endings[.emptyHand] ?? 0, 0, "\(endings)")
    }

    private func ownSlots(_ e: Engine, _ me: Int) -> [Int] {
        e.state.players[me].hand.indices.filter { e.state.players[me].hand[$0] != nil }
    }

    private func randomStacks(_ e: inout Engine, me: Int, id: String, rng: inout SeededRNG) throws {
        while e.canStack && Int.random(in: 0..<3, using: &rng) == 0 {
            let targets = e.state.occupiedRefs
            let top = e.state.topDiscard!.rank
            let matching = targets.filter { e.state.card(at: $0)!.rank == top }
            // Half the time "remember" a matching card, so correct stacks happen often.
            let target = (!matching.isEmpty && Bool.random(using: &rng))
                ? matching.randomElement(using: &rng)!
                : targets.randomElement(using: &rng)!
            var give: Int?
            if target.p != me && Bool.random(using: &rng) {
                give = ownSlots(e, me).randomElement(using: &rng)
            }

            switch try e.stack(StackAttempt(target: target, give: give), by: id) {
            case .correct(_, let needsGive):
                if needsGive {
                    try e.give(slot: ownSlots(e, me).randomElement(using: &rng)!, by: id)
                }
            case .wrong:
                XCTAssertFalse(e.canStack)
                return
            case .gameOver:
                XCTAssertTrue(e.isFinished)
                return
            }
        }
    }

    private func randomMainAction(_ e: inout Engine, me: Int, id: String, turns: Int, rng: inout SeededRNG) throws {
        if e.canCallCabo && (turns > 40 || Int.random(in: 0..<25, using: &rng) == 0) {
            try e.perform(.callCabo, by: id)
            return
        }

        if e.canDrawFromDeck && Int.random(in: 0..<5, using: &rng) != 0 {
            try e.draw(from: .deck, by: id)
            if let power = e.heldPower, Bool.random(using: &rng) {
                switch power {
                case .peek:
                    let slot = ownSlots(e, me).randomElement(using: &rng)!
                    let seen = try e.perform(.peekOwn(slot: slot), by: id)
                    XCTAssertEqual(seen, e.state.card(at: CardRef(p: me, s: slot)))
                case .spy:
                    let target = e.state.occupiedRefs.filter { $0.p != me }.randomElement(using: &rng)!
                    let seen = try e.perform(.spy(target), by: id)
                    XCTAssertEqual(seen, e.state.card(at: target))
                case .swap:
                    let pair = e.state.occupiedRefs.shuffled(using: &rng)
                    try e.perform(.blindSwap(pair[0], pair[1]), by: id)
                case .lookAndSwap:
                    let target = e.state.occupiedRefs.filter { $0.p != me }.randomElement(using: &rng)!
                    let seen = try e.perform(.look(target), by: id)
                    XCTAssertEqual(seen, e.state.card(at: target))
                    let slot = Bool.random(using: &rng) ? ownSlots(e, me).randomElement(using: &rng) : nil
                    try e.finishLook(swapWith: slot, by: id)
                    if let slot = slot { XCTAssertEqual(e.state.players[me].hand[slot], seen?.id) }
                }
            } else if Bool.random(using: &rng) {
                try e.perform(.discard, by: id)
            } else {
                try e.perform(.swap(.deck, slot: ownSlots(e, me).randomElement(using: &rng)!), by: id)
            }
            return
        }

        try e.draw(from: .discard, by: id)
        if !e.state.deck.isEmpty && Bool.random(using: &rng) {
            try e.putBack(by: id)
            try e.perform(.discard, by: id)
        } else {
            try e.perform(.swap(.discard, slot: ownSlots(e, me).randomElement(using: &rng)!), by: id)
        }
    }
}
