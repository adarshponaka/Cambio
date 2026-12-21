import XCTest
@testable import CaboEngine

// Default two-player table used by many tests.
private let annHand: [String?] = ["AS", "2S", "3S", "4S"]
private let benHand: [String?] = ["AH", "2H", "3H", "4H"]

// MARK: - Cards

final class CardTests: XCTestCase {
    func testIdLayout() {
        XCTAssertEqual(Card(0).description, "A♠")
        XCTAssertEqual(Card(12).description, "K♠")
        XCTAssertEqual(Card(13).description, "A♥")
        XCTAssertEqual(Card(51).description, "K♣")
        for card in Card.all where !card.isJoker {
            XCTAssertEqual(card.rank, card.id % 13 + 1)
            XCTAssertEqual(card.suit?.rawValue, card.id / 13)
            XCTAssertEqual(Card(rank: card.rank, suit: card.suit!), card)
        }
        XCTAssertEqual(Card.all.count, 54)
        XCTAssertEqual(Card.all.filter { $0.isJoker }, [Card.blackJoker, Card.redJoker])
        XCTAssertEqual(Set(Card.all.map { $0.spokenName }).count, 54)
        XCTAssertEqual(Set(Card.all.map { $0.description }).count, 53, "both Jokers read \"Joker\"")
    }

    func testJokers() {
        for joker in [card("XB"), card("XR")] {
            XCTAssertTrue(joker.isJoker)
            XCTAssertNil(joker.suit)
            XCTAssertEqual(joker.rank, 0)
            XCTAssertEqual(joker.value, 0)
            XCTAssertNil(joker.power)
            XCTAssertEqual(joker.description, "Joker")
            XCTAssertEqual(joker.withArticle, "a Joker")
        }
        XCTAssertFalse(card("XB").isRed)
        XCTAssertTrue(card("XR").isRed)
        XCTAssertEqual(card("XB").spokenName, "black joker")
        XCTAssertEqual(card("XR").spokenName, "red joker")
        XCTAssertEqual(Card.rankWithArticle(0), "a Joker")
        XCTAssertFalse(card("KS").isJoker)
    }

    func testValues() {
        XCTAssertEqual(card("AS").value, 1)
        XCTAssertEqual(card("2H").value, 2)
        XCTAssertEqual(card("10C").value, 10)
        XCTAssertEqual(card("JS").value, 11)
        XCTAssertEqual(card("QH").value, 12)
        XCTAssertEqual(card("KD").value, -1)
        XCTAssertEqual(card("KH").value, -1)
        XCTAssertEqual(card("KS").value, 13)
        XCTAssertEqual(card("KC").value, 13)
        XCTAssertEqual(card("XB").value, 0)
        XCTAssertEqual(card("XR").value, 0)
        XCTAssertEqual(Points.text(-1), "\u{2212}1")
        XCTAssertEqual(Points.text(0), "0")
        XCTAssertEqual(Points.text(12), "12")
    }

    func testNamesAndColors() {
        XCTAssertEqual(card("10H").description, "10♥")
        XCTAssertEqual(card("QD").rankName, "Q")
        XCTAssertEqual(card("9H").withArticle, "a 9♥")
        XCTAssertEqual(card("8C").withArticle, "an 8♣")
        XCTAssertEqual(card("AS").withArticle, "an A♠")
        XCTAssertEqual(card("KD").spokenName, "king of diamonds")
        XCTAssertEqual(card("9H").spokenName, "9 of hearts")
        XCTAssertEqual(Card.rankWithArticle(7), "a 7")
        XCTAssertEqual(Card.rankWithArticle(8), "an 8")
        XCTAssertTrue(card("3H").isRed)
        XCTAssertTrue(card("3D").isRed)
        XCTAssertFalse(card("3S").isRed)
        XCTAssertFalse(card("3C").isRed)
    }

    func testPowers() {
        let expected: [Int: Power?] = [
            1: nil, 2: nil, 3: nil, 4: nil, 5: nil, 6: nil,
            7: .peek, 8: .peek, 9: .spy, 10: .spy, 11: .swap, 12: .swap,
        ]
        for suit in Suit.allCases {
            for (rank, power) in expected {
                XCTAssertEqual(Card(rank: rank, suit: suit).power, power, "\(rank) of \(suit)")
            }
            // Black Kings look and swap; red Kings are worth −1 and have no power.
            XCTAssertEqual(Card(rank: 13, suit: suit).power, suit.isRed ? nil : .lookAndSwap, "king of \(suit)")
        }
    }

    func testHandLayoutIsColumnMajor() {
        XCTAssertEqual(GameState.openingPeekSlots.map { HandLayout.row(of: $0) }, [1, 1])
        XCTAssertEqual((0..<6).map { HandLayout.column(of: $0) }, [0, 0, 1, 1, 2, 2])
        XCTAssertEqual((0..<6).map { HandLayout.row(of: $0) }, [0, 1, 0, 1, 0, 1])
        XCTAssertEqual(HandLayout.slot(column: 2, row: 1), 5)
        XCTAssertEqual(HandLayout.columnCount(slotCount: 4), 2)
        XCTAssertEqual(HandLayout.columnCount(slotCount: 5), 3)
    }
}

// MARK: - Lobby and dealing

final class LobbyTests: XCTestCase {
    func testNewLobby() throws {
        let state = try GameState.newLobby(hostID: "A", name: "  Ann  ")
        XCTAssertEqual(state.v, GameState.currentVersion)
        XCTAssertEqual(state.phase, .lobby)
        XCTAssertEqual(state.host, "A")
        XCTAssertEqual(state.players.map { $0.name }, ["Ann"])
        XCTAssertEqual(state.seq, 0)
        XCTAssertEqual(state.id.count, 10)
        XCTAssertEqual(state.last?.text, "Ann wants to play Cambio")
    }

    func testNicknamesAreCleaned() throws {
        XCTAssertThrowsCabo(.invalidName, try GameState.newLobby(hostID: "A", name: "   "))
        let long = try GameState.newLobby(hostID: "A", name: String(repeating: "x", count: 40))
        XCTAssertEqual(long.players[0].name.count, GameState.maxNameLength)
    }

    func testJoin() throws {
        var state = try GameState.newLobby(hostID: "A", name: "Ann")
        try state.join(id: "B", name: "Ben")
        XCTAssertEqual(state.players.map { $0.id }, ["A", "B"])
        XCTAssertEqual(state.seq, 1)
        XCTAssertEqual(state.last, LastAction(by: 1, text: "Ben joined"))

        XCTAssertThrowsCabo(.alreadyJoined, try state.join(id: "B", name: "Benny"))
        XCTAssertThrowsCabo(.nameTaken, try state.join(id: "C", name: "ben"))
        XCTAssertThrowsCabo(.invalidName, try state.join(id: "C", name: " "))
        XCTAssertThrowsCabo(.notAPlayer, try state.join(id: "", name: "Cat"))

        try state.join(id: "C", name: "Cat")
        try state.join(id: "D", name: "Dan")
        XCTAssertThrowsCabo(.gameFull, try state.join(id: "E", name: "Eve"))
        XCTAssertEqual(state.players.count, 4)
    }

    func testStartValidation() throws {
        var state = try GameState.newLobby(hostID: "A", name: "Ann")
        XCTAssertThrowsCabo(.notEnoughPlayers, try state.start(by: "A"))
        try state.join(id: "B", name: "Ben")
        XCTAssertThrowsCabo(.notHost, try state.start(by: "B"))
        try state.start(by: "A")
        XCTAssertThrowsCabo(.notInLobby, try state.start(by: "A"))
        XCTAssertThrowsCabo(.notInLobby, try state.join(id: "C", name: "Cat"))
    }

    func testDealing() throws {
        for count in 2...4 {
            let state = try startedGame(players: count, seed: UInt64(count))
            XCTAssertEqual(state.phase, .playing)
            XCTAssertEqual(state.players.count, count)
            for player in state.players {
                XCTAssertEqual(player.hand.count, 4)
                XCTAssertEqual(player.cardCount, 4)
            }
            XCTAssertEqual(state.discard.count, 1)
            XCTAssertEqual(state.deck.count, 54 - 4 * count - 1)
            XCTAssertFullDeck(Engine(state: state))
            XCTAssertTrue((0..<count).contains(state.turn))
            XCTAssertNil(state.cabo)
            XCTAssertNil(state.end)
            XCTAssertEqual(state.seq, count) // lobby 0, one per join, one for start
            XCTAssertTrue(state.last?.text.hasSuffix("\(state.players[state.turn].name) goes first") ?? false)
        }
    }

    func testDealIsSeededAndFirstPlayerIsRandom() throws {
        XCTAssertEqual(try startedGame(players: 3, seed: 42), try startedGame(players: 3, seed: 42))
        XCTAssertNotEqual(try startedGame(players: 3, seed: 1).deck, try startedGame(players: 3, seed: 2).deck)
        let firstPlayers = Set(try (0..<60).map { try startedGame(players: 3, seed: UInt64($0)).turn })
        XCTAssertEqual(firstPlayers, [0, 1, 2])
    }
}

// MARK: - Main actions

final class MainActionTests: XCTestCase {
    func testCallCabo() throws {
        var e = makeEngine([annHand, benHand])
        XCTAssertTrue(e.canCallCabo)
        XCTAssertNil(try e.perform(.callCabo, by: "A"))
        XCTAssertEqual(e.state.cabo, 0)
        XCTAssertEqual(e.state.deck.count, 3, "calling Cambio doesn't draw")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last, LastAction(by: 0, text: "Ann called Cambio!"))
        XCTAssertEqual(e.state.turn, 1)
        XCTAssertFalse(e.canCallCabo)
    }

    func testSwapFromDeck() throws {
        var e = makeEngine([annHand, benHand])
        try e.perform(.swap(.deck, slot: 2), by: "A")
        XCTAssertEqual(e.state.players[0].hand, [c("AS"), c("2S"), c("4C"), c("4S")])
        XCTAssertEqual(e.state.discard, [c("5D"), c("3S")])
        XCTAssertEqual(e.state.deck, [c("2C"), c("3C")])
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last, LastAction(by: 0, text: "Ann drew from the deck and swapped out a 3♠", refs: [ref(0, 2)]))
    }

    func testSwapFromDiscard() throws {
        var e = makeEngine([annHand, benHand])
        try e.perform(.swap(.discard, slot: 0), by: "A")
        XCTAssertEqual(e.state.players[0].hand[0], c("5D"))
        XCTAssertEqual(e.state.discard, [c("AS")])
        XCTAssertEqual(e.state.deck.count, 3)
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last?.text, "Ann took the 5♦ and swapped out an A♠")
    }

    func testDiscardDrawnCard() throws {
        var e = makeEngine([annHand, benHand])
        try e.perform(.discard, by: "A")
        XCTAssertEqual(e.state.discard, [c("5D"), c("4C")])
        XCTAssertEqual(e.state.players[0].hand, annHand.map { $0.map(c) })
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last?.text, "Ann drew and discarded 4♣")
    }

    func testPeekOwnWith7And8() throws {
        for (top, phrase) in [("7C", "a 7♣"), ("8C", "an 8♣")] {
            var e = makeEngine([annHand, benHand], deck: ["2C", top])
            let seen = try e.perform(.peekOwn(slot: 1), by: "A")
            XCTAssertEqual(seen, card("2S"))
            XCTAssertEqual(e.state.discard.last, c(top), "power card is discarded")
            XCTAssertEqual(e.state.players[0].hand, annHand.map { $0.map(c) })
            try e.endTurn(by: "A")
            XCTAssertEqual(e.state.last, LastAction(by: 0, text: "Ann used \(phrase) to peek at one of their cards", refs: [ref(0, 1)]))
        }
    }

    func testSpyWith9And10() throws {
        for top in ["9C", "10C"] {
            var e = makeEngine([annHand, benHand], deck: ["2C", top])
            let seen = try e.perform(.spy(ref(1, 2)), by: "A")
            XCTAssertEqual(seen, card("3H"))
            XCTAssertEqual(e.state.discard.last, c(top))
            try e.endTurn(by: "A")
            XCTAssertEqual(e.state.last, LastAction(by: 0, text: "Ann used a \(card(top)) to look at one of Ben's cards", refs: [ref(1, 2)]))
        }
    }

    func testBlindSwapBetweenPlayers() throws {
        var e = makeEngine([annHand, benHand], deck: ["2C", "JC"])
        XCTAssertNil(try e.perform(.blindSwap(ref(0, 0), ref(1, 3)), by: "A"))
        XCTAssertEqual(e.state.players[0].hand[0], c("4H"))
        XCTAssertEqual(e.state.players[1].hand[3], c("AS"))
        XCTAssertEqual(e.state.discard.last, c("JC"))
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last, LastAction(
            by: 0,
            text: "Ann used a J♣ to swap one of their cards with one of Ben's cards",
            refs: [ref(0, 0), ref(1, 3)]
        ))
    }

    func testBlindSwapWithinOneHandAndBetweenOpponents() throws {
        var e = makeEngine([annHand, benHand, ["AD", "2D", "3D", "4D"]], deck: ["QC", "QS"])
        try e.perform(.blindSwap(ref(1, 0), ref(1, 1)), by: "A")
        XCTAssertEqual(e.state.players[1].hand, [c("2H"), c("AH"), c("3H"), c("4H")])
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last?.text, "Ann used a Q♠ to swap two of Ben's cards")

        try e.perform(.blindSwap(ref(0, 0), ref(2, 3)), by: "B")
        XCTAssertEqual(e.state.players[0].hand[0], c("4D"))
        XCTAssertEqual(e.state.players[2].hand[3], c("AS"))
        try e.endTurn(by: "B")
        XCTAssertEqual(e.state.last?.text, "Ben used a Q♣ to swap one of Ann's cards with one of Cat's cards")
    }

    func testBlindSwapOwnCards() throws {
        var e = makeEngine([annHand, benHand], deck: ["JD"])
        try e.perform(.blindSwap(ref(0, 0), ref(0, 3)), by: "A")
        XCTAssertEqual(e.state.players[0].hand, [c("4S"), c("2S"), c("3S"), c("AS")])
    }

    func testPowerMustMatchDrawnCard() {
        let cases: [(String, MainAction)] = [
            ("9C", .peekOwn(slot: 0)),
            ("JC", .peekOwn(slot: 0)),
            ("7C", .spy(ref(1, 0))),
            ("QC", .spy(ref(1, 0))),
            ("7C", .blindSwap(ref(0, 0), ref(1, 0))),
            ("10C", .blindSwap(ref(0, 0), ref(1, 0))),
            ("KC", .peekOwn(slot: 0)),
            ("KC", .spy(ref(1, 0))),
            ("KC", .blindSwap(ref(0, 0), ref(1, 0))),
            ("5C", .peekOwn(slot: 0)),
            ("KH", .look(ref(1, 0))),
            ("KD", .look(ref(1, 0))),
            ("9C", .look(ref(1, 0))),
            ("QC", .look(ref(1, 0))),
            ("XB", .look(ref(1, 0))),
            ("XR", .spy(ref(1, 0))),
        ]
        for (top, action) in cases {
            var e = makeEngine([annHand, benHand], deck: ["2C", top])
            XCTAssertRejected(.illegalPower, &e) { try $0.perform(action, by: "A") }
        }
    }

    func testBlackKingLooksThenSwaps() throws {
        for top in ["KS", "KC"] {
            var e = makeEngine([annHand, benHand], deck: ["2C", top])
            try e.draw(from: .deck, by: "A")
            XCTAssertEqual(e.heldPower, .lookAndSwap)
            let seen = try e.perform(.look(ref(1, 2)), by: "A")
            XCTAssertEqual(seen, card("3H"))
            XCTAssertEqual(e.state.discard.last, c(top))
            XCTAssertEqual(e.turnState.pendingLook, ref(1, 2))

            // Nothing else until the choice is made.
            XCTAssertFalse(e.canEndTurn)
            XCTAssertFalse(e.canStack)
            XCTAssertRejected(.mustFinishLook, &e) { try $0.endTurn(by: "A") }
            XCTAssertRejected(.mustFinishLook, &e) { try $0.stack(StackAttempt(target: ref(0, 0)), by: "A") }
            XCTAssertRejected(.invalidRef, &e) { try $0.finishLook(swapWith: 9, by: "A") }
            XCTAssertRejected(.notYourTurn, &e) { try $0.finishLook(swapWith: 0, by: "B") }

            try e.finishLook(swapWith: 0, by: "A")
            XCTAssertEqual(e.state.players[0].hand[0], c("3H"))
            XCTAssertEqual(e.state.players[1].hand[2], c("AS"))
            XCTAssertNil(e.turnState.pendingLook)
            XCTAssertTrue(e.canEndTurn)
            XCTAssertRejected(.noPendingLook, &e) { try $0.finishLook(swapWith: 1, by: "A") }
            try e.endTurn(by: "A")
            XCTAssertEqual(e.state.last, LastAction(
                by: 0,
                text: "Ann used a \(card(top)) to look at one of Ben's cards and swapped for it",
                refs: [ref(1, 2), ref(0, 0)]
            ))
        }
    }

    func testBlackKingLookWithoutSwapping() throws {
        var e = makeEngine([annHand, benHand], deck: ["2C", "KS"])
        try e.perform(.look(ref(1, 0)), by: "A")
        try e.finishLook(swapWith: nil, by: "A")
        XCTAssertEqual(e.state.players[0].hand, annHand.map { $0.map(c) })
        XCTAssertEqual(e.state.players[1].hand, benHand.map { $0.map(c) })
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last?.text, "Ann used a K♠ to look at one of Ben's cards but didn't swap")
        XCTAssertEqual(e.state.last?.refs, [ref(1, 0)])
    }

    func testBlackKingLookSurvivesASnapshot() throws {
        var e = makeEngine([annHand, benHand], deck: ["2C", "KC"])
        try e.perform(.look(ref(1, 1)), by: "A")
        var restored = try JSONDecoder().decode(Engine.self, from: JSONEncoder().encode(e))
        XCTAssertEqual(restored, e)
        try restored.finishLook(swapWith: 3, by: "A")
        XCTAssertEqual(restored.state.players[0].hand[3], c("2H"))
    }

    func testBlackKingTargetsAreValidated() {
        var e = makeEngine([["AS", nil, "3S", "4S"], ["AH", nil]], deck: ["KS"])
        XCTAssertRejected(.mustTargetOpponent, &e) { try $0.perform(.look(ref(0, 0)), by: "A") }
        XCTAssertRejected(.emptySlot, &e) { try $0.perform(.look(ref(1, 1)), by: "A") }
        XCTAssertRejected(.invalidRef, &e) { try $0.perform(.look(ref(2, 0)), by: "A") }
        XCTAssertRejected(.noPendingLook, &e) { try $0.finishLook(swapWith: nil, by: "A") }

        try? e.perform(.look(ref(1, 0)), by: "A")
        XCTAssertRejected(.emptySlot, &e) { try $0.finishLook(swapWith: 1, by: "A") }
        XCTAssertNoThrow(try e.finishLook(swapWith: 2, by: "A"))
    }

    func testRedKingHasNoPower() throws {
        var e = makeEngine([annHand, benHand], deck: ["2C", "KH"])
        try e.draw(from: .deck, by: "A")
        XCTAssertNil(e.heldPower)
    }

    func testPowerTargetsAreValidated() {
        var e = makeEngine([["AS", nil, "3S", "4S"], benHand], deck: ["9C"])
        XCTAssertRejected(.mustTargetOpponent, &e) { try $0.perform(.spy(ref(0, 0)), by: "A") }
        XCTAssertRejected(.invalidRef, &e) { try $0.perform(.spy(ref(5, 0)), by: "A") }
        XCTAssertRejected(.invalidRef, &e) { try $0.perform(.spy(ref(1, 4)), by: "A") }

        e = makeEngine([["AS", nil, "3S", "4S"], benHand], deck: ["7C"])
        XCTAssertRejected(.emptySlot, &e) { try $0.perform(.peekOwn(slot: 1), by: "A") }
        XCTAssertRejected(.invalidRef, &e) { try $0.perform(.peekOwn(slot: 7), by: "A") }
        XCTAssertRejected(.invalidRef, &e) { try $0.perform(.peekOwn(slot: -1), by: "A") }

        e = makeEngine([["AS", nil, "3S", "4S"], benHand], deck: ["JC"])
        XCTAssertRejected(.sameCard, &e) { try $0.perform(.blindSwap(ref(1, 0), ref(1, 0)), by: "A") }
        XCTAssertRejected(.emptySlot, &e) { try $0.perform(.blindSwap(ref(0, 1), ref(1, 0)), by: "A") }

        XCTAssertRejected(.emptySlot, &e) { try $0.perform(.swap(.deck, slot: 1), by: "A") }
        XCTAssertRejected(.emptySlot, &e) { try $0.perform(.swap(.discard, slot: 1), by: "A") }
    }

    func testPowersOnlyWorkOnDeckCards() throws {
        var e = makeEngine([annHand, benHand], discard: ["5D", "7D"])
        XCTAssertEqual(try e.draw(from: .discard, by: "A"), card("7D"))
        XCTAssertNil(e.heldPower)
        XCTAssertRejected(.wrongSource, &e) { try $0.perform(.peekOwn(slot: 0), by: "A") }
        XCTAssertRejected(.wrongSource, &e) { try $0.perform(.discard, by: "A") }
        XCTAssertRejected(.wrongSource, &e) { try $0.perform(.swap(.deck, slot: 0), by: "A") }
        try e.perform(.swap(.discard, slot: 0), by: "A")
        XCTAssertEqual(e.state.players[0].hand[0], c("7D"))
        XCTAssertEqual(e.state.discard, [c("5D"), c("AS")])
    }

    func testDrawIsFinalUntilResolved() throws {
        var e = makeEngine([annHand, benHand], deck: ["2C", "9C"])
        XCTAssertEqual(try e.draw(from: .deck, by: "A"), card("9C"))
        XCTAssertEqual(e.heldCard, card("9C"))
        XCTAssertEqual(e.heldPower, .spy)
        XCTAssertEqual(e.state.deck, [c("2C")])
        XCTAssertTrue(e.hasActed)

        XCTAssertRejected(.holdingCard, &e) { try $0.perform(.callCabo, by: "A") }
        XCTAssertRejected(.holdingCard, &e) { try $0.draw(from: .deck, by: "A") }
        XCTAssertRejected(.holdingCard, &e) { _ = try $0.stack(StackAttempt(target: ref(0, 0)), by: "A") }
        XCTAssertRejected(.holdingCard, &e) { try $0.endTurn(by: "A") }
        XCTAssertRejected(.wrongSource, &e) { try $0.perform(.swap(.discard, slot: 0), by: "A") }
        XCTAssertRejected(.wrongSource, &e) { try $0.putBack(by: "A") }
        XCTAssertFalse(e.canStack)
        XCTAssertFalse(e.canEndTurn)

        try e.perform(.swap(.deck, slot: 0), by: "A")
        XCTAssertEqual(e.state.players[0].hand[0], c("9C"))
        XCTAssertEqual(e.state.deck, [c("2C")], "the explicit draw isn't repeated")
        XCTAssertNil(e.heldCard)
        XCTAssertTrue(e.canEndTurn)
    }

    func testTakeFromDiscardAndPutBack() throws {
        var e = makeEngine([annHand, benHand])
        XCTAssertRejected(.notHoldingCard, &e) { try $0.putBack(by: "A") }
        XCTAssertFalse(e.hasActed)
        XCTAssertEqual(try e.draw(from: .discard, by: "A"), card("5D"))
        XCTAssertTrue(e.state.discard.isEmpty)
        try e.putBack(by: "A")
        XCTAssertEqual(e.state.discard, [c("5D")])
        XCTAssertNil(e.heldCard)
        XCTAssertFalse(e.turnState.mainDone)
        try e.perform(.discard, by: "A")
        XCTAssertEqual(e.state.discard, [c("5D"), c("4C")])
    }

    func testRejectedActionDoesNotConsumeTheDeckCard() {
        var e = makeEngine([annHand, benHand], deck: ["2C", "7C"])
        XCTAssertRejected(.invalidRef, &e) { try $0.perform(.peekOwn(slot: 9), by: "A") }
        XCTAssertEqual(e.state.deck, [c("2C"), c("7C")])
    }

    func testEmptyDeck() throws {
        var e = makeEngine([annHand, benHand], deck: [])
        XCTAssertFalse(e.canDrawFromDeck)
        XCTAssertRejected(.deckEmpty, &e) { try $0.draw(from: .deck, by: "A") }
        XCTAssertRejected(.deckEmpty, &e) { try $0.perform(.discard, by: "A") }
        XCTAssertRejected(.deckEmpty, &e) { try $0.perform(.swap(.deck, slot: 0), by: "A") }
        try e.perform(.swap(.discard, slot: 0), by: "A")
    }
}

// MARK: - Stacking

final class StackingTests: XCTestCase {
    // Top discard is the 9♣.
    private func nines() -> Engine {
        makeEngine([["9H", "2S", "3S", "4S"], ["9S", "2H", "3H", "4H"]], discard: ["5D", "9C"])
    }

    func testCorrectStackOnOwnCard() throws {
        var e = nines()
        let result = try e.stack(StackAttempt(target: ref(0, 0)), by: "A")
        XCTAssertEqual(result, .correct(card: card("9H"), needsGive: false))
        XCTAssertEqual(e.state.players[0].hand, [nil, c("2S"), c("3S"), c("4S")], "slot empties, others stay put")
        XCTAssertEqual(e.state.discard.last, c("9H"))
        XCTAssertTrue(e.canStack)
        XCTAssertFalse(e.turnState.mainDone)
        XCTAssertTrue(e.hasActed)

        try e.perform(.discard, by: "A")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last, LastAction(by: 0, text: "Ann stacked a 9♥ ✓ · drew and discarded 4♣", refs: [ref(0, 0)]))
    }

    func testCorrectStackOnOpponentsCardWithGiveUpFront() throws {
        var e = nines()
        let result = try e.stack(StackAttempt(target: ref(1, 0), give: 3), by: "A")
        XCTAssertEqual(result, .correct(card: card("9S"), needsGive: false))
        XCTAssertEqual(e.state.players[0].hand, [c("9H"), c("2S"), c("3S"), nil])
        XCTAssertEqual(e.state.players[1].hand, [c("4S"), c("2H"), c("3H"), c("4H")], "their hand stays the same size")
        XCTAssertEqual(e.state.discard.last, c("9S"))
        XCTAssertNil(e.turnState.pendingGive)

        try e.perform(.discard, by: "A")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last, LastAction(
            by: 0,
            text: "Ann stacked Ben's 9♠ ✓ · gave Ben a card · drew and discarded 4♣",
            refs: [ref(1, 0), ref(0, 3)]
        ))
    }

    func testCorrectStackOnOpponentsCardThenGive() throws {
        var e = nines()
        let result = try e.stack(StackAttempt(target: ref(1, 0)), by: "A")
        XCTAssertEqual(result, .correct(card: card("9S"), needsGive: true))
        XCTAssertEqual(e.turnState.pendingGive, ref(1, 0))
        XCTAssertNil(e.state.players[1].hand[0])
        XCTAssertFalse(e.canStack)
        XCTAssertFalse(e.canDraw)
        XCTAssertFalse(e.canEndTurn)

        XCTAssertRejected(.mustGiveCard, &e) { try $0.perform(.discard, by: "A") }
        XCTAssertRejected(.mustGiveCard, &e) { try $0.perform(.callCabo, by: "A") }
        XCTAssertRejected(.mustGiveCard, &e) { try $0.draw(from: .deck, by: "A") }
        XCTAssertRejected(.mustGiveCard, &e) { _ = try $0.stack(StackAttempt(target: ref(0, 0)), by: "A") }
        XCTAssertRejected(.mustGiveCard, &e) { try $0.endTurn(by: "A") }
        XCTAssertRejected(.invalidRef, &e) { try $0.give(slot: 9, by: "A") }
        XCTAssertRejected(.notYourTurn, &e) { try $0.give(slot: 1, by: "B") }

        XCTAssertFalse(try e.give(slot: 1, by: "A"))
        XCTAssertEqual(e.state.players[0].hand, [c("9H"), nil, c("3S"), c("4S")])
        XCTAssertEqual(e.state.players[1].hand, [c("2S"), c("2H"), c("3H"), c("4H")])
        XCTAssertNil(e.turnState.pendingGive)
        XCTAssertTrue(e.canStack)
        XCTAssertRejected(.noPendingGive, &e) { try $0.give(slot: 0, by: "A") }
    }

    func testGiveIsValidated() {
        var e = makeEngine([["9H", nil, "3S", "4S"], ["9S", "2H", "3H", "4H"]], discard: ["9C"])
        XCTAssertRejected(.giveNotAllowed, &e) { _ = try $0.stack(StackAttempt(target: ref(0, 0), give: 2), by: "A") }
        XCTAssertRejected(.emptySlot, &e) { _ = try $0.stack(StackAttempt(target: ref(1, 0), give: 1), by: "A") }
        XCTAssertRejected(.invalidRef, &e) { _ = try $0.stack(StackAttempt(target: ref(1, 0), give: 8), by: "A") }
    }

    func testWrongStackOnOwnCard() throws {
        var e = nines()
        let result = try e.stack(StackAttempt(target: ref(0, 1)), by: "A")
        XCTAssertEqual(result, .wrong(revealed: card("2S"), penaltySlot: 4))
        XCTAssertEqual(e.state.players[0].hand, [c("9H"), c("2S"), c("3S"), c("4S"), c("4C")], "guess stays put, penalty appended")
        XCTAssertEqual(e.state.deck, [c("2C"), c("3C")])
        XCTAssertEqual(e.state.discard, [c("5D"), c("9C")])
        XCTAssertTrue(e.turnState.stackingLocked)
        XCTAssertFalse(e.canStack)

        try e.perform(.callCabo, by: "A")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last, LastAction(
            by: 0,
            text: "Ann tried to stack a 9 on their own card — it was a 2♠. Penalty card! · called Cambio!",
            refs: [ref(0, 1), ref(0, 4)]
        ))
    }

    func testWrongStackOnOpponentsCard() throws {
        var e = nines()
        let result = try e.stack(StackAttempt(target: ref(1, 1), give: 0), by: "A")
        XCTAssertEqual(result, .wrong(revealed: card("2H"), penaltySlot: 4))
        XCTAssertEqual(e.state.players[1].hand, [c("9S"), c("2H"), c("3H"), c("4H")], "their card stays face down in place")
        XCTAssertEqual(e.state.players[0].hand, [c("9H"), c("2S"), c("3S"), c("4S"), c("4C")], "give is ignored on a miss")
        XCTAssertEqual(e.turnState.log, ["tried to stack a 9 on Ben's card — it was a 2♥. Penalty card!"])
    }

    func testPenaltyGoesInANewSlotEvenIfOneIsEmpty() throws {
        var e = makeEngine([[nil, "2S", "3S", "4S"], ["AH", "2H"]], discard: ["9C"])
        let result = try e.stack(StackAttempt(target: ref(0, 1)), by: "A")
        XCTAssertEqual(result, .wrong(revealed: card("2S"), penaltySlot: 4))
        XCTAssertEqual(e.state.players[0].hand, [nil, c("2S"), c("3S"), c("4S"), c("4C")])
        XCTAssertEqual(HandLayout.column(of: 4), 2, "the penalty card starts a new column")
    }

    func testPenaltySkippedWhenDeckIsEmpty() throws {
        var e = makeEngine([["9H", "2S", "3S", "4S"], benHand], deck: [], discard: ["9C"])
        let result = try e.stack(StackAttempt(target: ref(0, 1)), by: "A")
        XCTAssertEqual(result, .wrong(revealed: card("2S"), penaltySlot: nil))
        XCTAssertEqual(e.state.players[0].hand.count, 4)
        XCTAssertTrue(e.turnState.stackingLocked)
        XCTAssertEqual(e.turnState.log, ["tried to stack a 9 on their own card — it was a 2♠. No penalty card, the deck is empty."])
        XCTAssertEqual(e.turnState.refs, [ref(0, 1)])
    }

    func testPenaltyCardIsANormalCard() throws {
        // Ann misses and gets the 7♣ as a penalty; a later turn stacks it on a 7.
        var e = makeEngine([["9H", "2S", "3S", "4S"], benHand], deck: ["3C", "7H", "2C", "7C"], discard: ["9C"])
        _ = try e.stack(StackAttempt(target: ref(0, 1)), by: "A")
        XCTAssertEqual(e.state.players[0].hand[4], c("7C"))
        try e.perform(.discard, by: "A") // discards the 2♣
        try e.endTurn(by: "A")
        try e.perform(.discard, by: "B") // discards the 7♥
        try e.endTurn(by: "B")
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(0, 4)), by: "A"), .correct(card: card("7C"), needsGive: false))
        XCTAssertEqual(e.state.players[0].hand, [c("9H"), c("2S"), c("3S"), c("4S"), nil])
    }

    func testJokersStackOnJokers() throws {
        var e = makeEngine([["XR", "2S", "3S", "4S"], benHand], discard: ["XB"])
        XCTAssertTrue(e.canStack)
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(0, 0)), by: "A"), .correct(card: card("XR"), needsGive: false))
        XCTAssertEqual(e.state.discard.last, c("XR"))

        var miss = makeEngine([["KS", "2S", "3S", "4S"], benHand], discard: ["XB"])
        if case .wrong(let shown, _) = try miss.stack(StackAttempt(target: ref(0, 0)), by: "A") {
            XCTAssertEqual(shown, card("KS"))
        } else {
            XCTFail("a King isn't a Joker")
        }
        XCTAssertEqual(miss.state.last == nil, true)
        try miss.draw(from: .deck, by: "A")
        try miss.perform(.discard, by: "A")
        try miss.endTurn(by: "A")
        XCTAssertTrue(miss.state.last!.text.contains("tried to stack a Joker on"), miss.state.last!.text)
    }

    func testSeveralCorrectStacksInARow() throws {
        var e = makeEngine([["9H", "9D", "3S", "4S"], ["9S", "2H", "3H", "4H"]], discard: ["9C"])
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(0, 0)), by: "A"), .correct(card: card("9H"), needsGive: false))
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(1, 0), give: 2), by: "A"), .correct(card: card("9S"), needsGive: false))
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(0, 1)), by: "A"), .correct(card: card("9D"), needsGive: false))
        XCTAssertEqual(e.state.discard, [c("9C"), c("9H"), c("9S"), c("9D")])
        XCTAssertEqual(e.state.players[0].hand, [nil, nil, nil, c("4S")])
        XCTAssertEqual(e.state.players[1].hand, [c("3S"), c("2H"), c("3H"), c("4H")])
        XCTAssertTrue(e.isPlaying)
        XCTAssertTrue(e.canStack)
    }

    func testStackingLockedAfterMissForTheWholeTurn() throws {
        var e = nines()
        _ = try e.stack(StackAttempt(target: ref(0, 2)), by: "A")
        XCTAssertRejected(.stackingLocked, &e) { _ = try $0.stack(StackAttempt(target: ref(0, 0)), by: "A") }
        try e.perform(.discard, by: "A")
        XCTAssertFalse(e.canStack)
        XCTAssertRejected(.stackingLocked, &e) { _ = try $0.stack(StackAttempt(target: ref(0, 0)), by: "A") }
        try e.endTurn(by: "A")
        XCTAssertFalse(e.turnState.stackingLocked, "the lock only lasts one turn")
    }

    func testStackingBeforeAndAfterTheMainAction() throws {
        var e = makeEngine([["5S", "9H", "3S", "4S"], benHand], deck: ["2C", "3C", "9C"], discard: ["5D"])
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(0, 0)), by: "A"), .correct(card: card("5S"), needsGive: false))
        try e.perform(.discard, by: "A")
        XCTAssertEqual(e.state.topDiscard, card("9C"))
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(0, 1)), by: "A"), .correct(card: card("9H"), needsGive: false))
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last, LastAction(
            by: 0,
            text: "Ann stacked a 5♠ ✓ · drew and discarded 9♣ · stacked a 9♥ ✓",
            refs: [ref(0, 0), ref(0, 1)]
        ))
        XCTAssertEqual(e.state.players[0].hand, [nil, nil, c("3S"), c("4S")])
    }

    func testStackingMatchesRankNotValue() throws {
        var e = makeEngine([["KD", "2S"], benHand], discard: ["KS"])
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(0, 0)), by: "A"), .correct(card: card("KD"), needsGive: false))
    }

    func testStackingLastOwnCardEndsTheGameImmediately() throws {
        var e = makeEngine([[nil, "9H", nil, nil], benHand], discard: ["9C"])
        let result = try e.stack(StackAttempt(target: ref(0, 1)), by: "A")
        XCTAssertEqual(result, .gameOver(card: card("9H")))
        XCTAssertEqual(e.state.phase, .finished)
        XCTAssertEqual(e.state.end, .emptyHand)
        XCTAssertEqual(e.state.seq, 11)
        XCTAssertEqual(e.state.last, LastAction(by: 0, text: "Ann stacked a 9♥ ✓", refs: [ref(0, 1)]))
        XCTAssertEqual(e.state.winners, [0])
        XCTAssertRejected(.gameNotPlaying, &e) { try $0.perform(.discard, by: "A") }
        XCTAssertRejected(.gameNotPlaying, &e) { try $0.endTurn(by: "A") }
    }

    func testGivingAwayYourLastCardEndsTheGame() throws {
        var e = makeEngine([[nil, "4S", nil, nil], ["9S", "2H", "3H", "4H"]], discard: ["9C"])
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(1, 0)), by: "A"), .correct(card: card("9S"), needsGive: true))
        XCTAssertTrue(e.isPlaying, "Ben's slot is only empty until Ann gives a card")
        XCTAssertTrue(try e.give(slot: 1, by: "A"))
        XCTAssertEqual(e.state.end, .emptyHand)
        XCTAssertEqual(e.state.players[1].hand, [c("4S"), c("2H"), c("3H"), c("4H")])

        var upFront = makeEngine([[nil, "4S", nil, nil], ["9S", "2H", "3H", "4H"]], discard: ["9C"])
        XCTAssertEqual(try upFront.stack(StackAttempt(target: ref(1, 0), give: 1), by: "A"), .gameOver(card: card("9S")))
        XCTAssertEqual(upFront.state.last?.text, "Ann stacked Ben's 9♠ ✓ · gave Ben a card")
    }

    func testStackingAnOpponentsLastCardKeepsTheGameGoing() throws {
        var e = makeEngine([["2S", "3S"], [nil, nil, "9S", nil]], discard: ["9C"])
        XCTAssertEqual(try e.stack(StackAttempt(target: ref(1, 2)), by: "A"), .correct(card: card("9S"), needsGive: true))
        XCTAssertFalse(try e.give(slot: 0, by: "A"))
        XCTAssertTrue(e.isPlaying)
        XCTAssertEqual(e.state.players[1].hand, [nil, nil, c("2S"), nil])
    }

    func testStackTargetsAreValidated() {
        var e = makeEngine([[nil, "2S", "3S", "4S"], benHand], discard: ["9C"])
        XCTAssertRejected(.emptySlot, &e) { _ = try $0.stack(StackAttempt(target: ref(0, 0)), by: "A") }
        XCTAssertRejected(.invalidRef, &e) { _ = try $0.stack(StackAttempt(target: ref(0, 4)), by: "A") }
        XCTAssertRejected(.invalidRef, &e) { _ = try $0.stack(StackAttempt(target: ref(2, 0)), by: "A") }
        XCTAssertRejected(.notYourTurn, &e) { _ = try $0.stack(StackAttempt(target: ref(1, 0)), by: "B") }
    }
}

// MARK: - Turn flow and game end

final class TurnFlowTests: XCTestCase {
    func testEndTurnNeedsAMainAction() throws {
        var e = makeEngine([["5S", "2S", "3S", "4S"], benHand])
        XCTAssertRejected(.mainActionRequired, &e) { try $0.endTurn(by: "A") }
        _ = try e.stack(StackAttempt(target: ref(0, 0)), by: "A")
        XCTAssertRejected(.mainActionRequired, &e) { try $0.endTurn(by: "A") }
    }

    func testOnlyOneMainActionPerTurn() throws {
        var e = makeEngine([annHand, benHand])
        try e.perform(.discard, by: "A")
        XCTAssertRejected(.mainActionAlreadyDone, &e) { try $0.perform(.discard, by: "A") }
        XCTAssertRejected(.mainActionAlreadyDone, &e) { try $0.perform(.callCabo, by: "A") }
        XCTAssertRejected(.mainActionAlreadyDone, &e) { try $0.perform(.swap(.discard, slot: 0), by: "A") }
        XCTAssertRejected(.mainActionAlreadyDone, &e) { try $0.draw(from: .deck, by: "A") }

        var cabo = makeEngine([annHand, benHand])
        try cabo.perform(.callCabo, by: "A")
        XCTAssertRejected(.mainActionAlreadyDone, &cabo) { try $0.perform(.swap(.deck, slot: 0), by: "A") }
        XCTAssertRejected(.mainActionAlreadyDone, &cabo) { try $0.draw(from: .discard, by: "A") }
    }

    func testOutOfTurnActionsAreRejected() {
        var e = makeEngine([annHand, benHand])
        for id in ["B", "Z", ""] {
            XCTAssertRejected(.notYourTurn, &e) { try $0.draw(from: .deck, by: id) }
            XCTAssertRejected(.notYourTurn, &e) { try $0.perform(.discard, by: id) }
            XCTAssertRejected(.notYourTurn, &e) { try $0.perform(.callCabo, by: id) }
            XCTAssertRejected(.notYourTurn, &e) { _ = try $0.stack(StackAttempt(target: ref(1, 0)), by: id) }
            XCTAssertRejected(.notYourTurn, &e) { try $0.endTurn(by: id) }
        }
        XCTAssertTrue(e.isTurn(of: "A"))
        XCTAssertFalse(e.isTurn(of: "B"))
    }

    func testEndTurnPassesTheTurnOn() throws {
        var e = makeEngine([annHand, benHand, ["AD", "2D", "3D", "4D"]], turn: 2)
        try e.perform(.discard, by: "C")
        try e.endTurn(by: "C")
        XCTAssertEqual(e.state.turn, 0, "wraps around")
        XCTAssertEqual(e.state.seq, 11)
        XCTAssertEqual(e.state.last?.by, 2)
        XCTAssertEqual(e.turnState, TurnState(player: 0))
        XCTAssertRejected(.notYourTurn, &e) { try $0.perform(.discard, by: "C") }
        try e.perform(.discard, by: "A")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.turn, 1)
        XCTAssertEqual(e.state.seq, 12)
    }

    func testEmptyDeckEndsTheGameAtTheEndOfTheTurn() throws {
        var e = makeEngine([annHand, benHand], deck: ["4C"])
        try e.perform(.discard, by: "A")
        XCTAssertTrue(e.state.deck.isEmpty)
        XCTAssertTrue(e.isPlaying, "not until the turn ends")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.phase, .finished)
        XCTAssertEqual(e.state.end, .deckEmpty)
        XCTAssertEqual(e.state.seq, 11)
        XCTAssertEqual(e.state.last?.text, "Ann drew and discarded 4♣")
    }

    func testPenaltyThatEmptiesTheDeckEndsTheGameAtTheEndOfTheTurn() throws {
        var e = makeEngine([annHand, benHand], deck: ["4C"], discard: ["9C"])
        _ = try e.stack(StackAttempt(target: ref(0, 0)), by: "A")
        XCTAssertTrue(e.state.deck.isEmpty)
        XCTAssertFalse(e.canDrawFromDeck)
        XCTAssertRejected(.deckEmpty, &e) { try $0.perform(.discard, by: "A") }
        try e.perform(.swap(.discard, slot: 1), by: "A")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.end, .deckEmpty)
    }

    /// Calls Cambio for `caller`, then has everyone discard until the game ends. Returns who played after the call.
    private func playCaboRound(players count: Int, caller: Int) throws -> [Int] {
        let suits = ["S", "H", "D", "C"]
        let hands: [[String?]] = (0..<count).map { p in (2...5).map { "\($0)\(suits[p])" } }
        let deck = ["6S", "6H", "6D", "6C", "8S", "8H", "8D", "8C"]
        var e = makeEngine(hands, deck: deck, discard: ["AS"], turn: caller)
        try e.perform(.callCabo, by: testIDs[caller])
        try e.endTurn(by: testIDs[caller])
        XCTAssertEqual(e.state.cabo, caller)

        var played: [Int] = []
        while e.isPlaying {
            let p = e.state.turn
            let id = testIDs[p]
            played.append(p)
            XCTAssertFalse(e.canCallCabo)
            XCTAssertRejected(.caboAlreadyCalled, &e) { try $0.perform(.callCabo, by: id) }
            try e.perform(.discard, by: id)
            try e.endTurn(by: id)
            XCTAssertLessThan(played.count, count, "the round must end")
            if played.count >= count { break }
        }
        XCTAssertEqual(e.state.phase, .finished)
        XCTAssertEqual(e.state.end, .cabo)
        XCTAssertEqual(e.state.turn, played.last, "the last player's turn ended the game")
        return played
    }

    func testCaboFinalRoundTwoPlayers() throws {
        XCTAssertEqual(try playCaboRound(players: 2, caller: 0), [1])
        XCTAssertEqual(try playCaboRound(players: 2, caller: 1), [0])
    }

    func testCaboFinalRoundThreePlayers() throws {
        XCTAssertEqual(try playCaboRound(players: 3, caller: 0), [1, 2])
        XCTAssertEqual(try playCaboRound(players: 3, caller: 1), [2, 0])
        XCTAssertEqual(try playCaboRound(players: 3, caller: 2), [0, 1])
    }

    func testCaboFinalRoundFourPlayers() throws {
        XCTAssertEqual(try playCaboRound(players: 4, caller: 0), [1, 2, 3])
        XCTAssertEqual(try playCaboRound(players: 4, caller: 3), [0, 1, 2])
    }

    func testCallerCanStackOnTheirCaboTurn() throws {
        var e = makeEngine([["5S", "2S", "3S", "4S"], benHand])
        _ = try e.stack(StackAttempt(target: ref(0, 0)), by: "A")
        try e.perform(.callCabo, by: "A")
        XCTAssertTrue(e.canStack)
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.last?.text, "Ann stacked a 5♠ ✓ · called Cambio!")
    }

    func testEmptyDeckIsCheckedBeforeCabo() throws {
        // Ben called Cambio; Ann's final turn also empties the deck.
        var e = makeEngine([annHand, benHand], deck: ["4C"], turn: 0, cabo: 1)
        try e.perform(.discard, by: "A")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.end, .deckEmpty)
    }

    func testEmptyHandIsCheckedFirst() throws {
        // A state where Ben's hand is already empty (shouldn't arise in play, but the order of checks matters).
        var e = makeEngine([annHand, [nil, nil]], deck: [], turn: 0, cabo: 1)
        try e.perform(.swap(.discard, slot: 0), by: "A")
        try e.endTurn(by: "A")
        XCTAssertEqual(e.state.end, .emptyHand)
    }

    func testNoTurnActionsOutsidePlay() throws {
        var lobby = Engine(state: try GameState.newLobby(hostID: "A", name: "Ann"))
        XCTAssertRejected(.gameNotPlaying, &lobby) { try $0.perform(.callCabo, by: "A") }
        XCTAssertFalse(lobby.canDraw)

        var finished = makeEngine([annHand, benHand], deck: ["4C"])
        try finished.perform(.discard, by: "A")
        try finished.endTurn(by: "A")
        for id in ["A", "B"] {
            XCTAssertRejected(.gameNotPlaying, &finished) { try $0.draw(from: .discard, by: id) }
            XCTAssertRejected(.gameNotPlaying, &finished) { try $0.perform(.callCabo, by: id) }
            XCTAssertRejected(.gameNotPlaying, &finished) { _ = try $0.stack(StackAttempt(target: ref(0, 0)), by: id) }
            XCTAssertRejected(.gameNotPlaying, &finished) { try $0.endTurn(by: id) }
        }
    }
}

// MARK: - Scoring and rematch

final class ScoringTests: XCTestCase {
    func testTotals() {
        let e = makeEngine([["AS", "KD", nil, "10H"], ["KS", "2H"], ["QC", "JC", "KH", "7D"], ["XB", "XR", "KH"]])
        XCTAssertEqual(e.state.players.map { $0.total }, [10, 15, 29, -1])
    }

    func testRankingAndTies() {
        let e = makeEngine([["5S", "2S"], ["10H"], ["4D", "3D"], ["KD", "AC"]])
        // Totals: Ann 7, Ben 10, Cat 7, Dan 0
        XCTAssertEqual(e.state.scores(), [
            PlayerScore(player: 3, cards: 0, place: 1),
            PlayerScore(player: 0, cards: 7, place: 2),
            PlayerScore(player: 2, cards: 7, place: 2),
            PlayerScore(player: 1, cards: 10, place: 4),
        ])
        XCTAssertEqual(e.state.winners, [3])

        let tie = makeEngine([["5S", "2S"], ["4D", "3D"], ["10H"]])
        XCTAssertEqual(tie.state.winners, [0, 1], "ties share the win")
        XCTAssertEqual(tie.state.scores().map { $0.place }, [1, 1, 3])
    }

    private func finished(_ hands: [[String?]], cabo: Int?) -> GameState {
        var state = makeEngine(hands, cabo: cabo).state
        state.phase = .finished
        state.end = .cabo
        return state
    }

    func testCallerPenaltyWhenSomeoneIsLower() {
        // Ann called with 5; Ben has 3.
        let state = finished([["2S", "3S"], ["AH", "2H"], ["9C"]], cabo: 0)
        XCTAssertEqual(state.scores(), [
            PlayerScore(player: 1, cards: 3, place: 1),
            PlayerScore(player: 2, cards: 9, place: 2),
            PlayerScore(player: 0, cards: 5, penalty: 10, place: 3),
        ])
        XCTAssertEqual(state.scores().last?.total, 15)
        XCTAssertEqual(state.winners, [1])
        XCTAssertEqual(state.finalTotal(0), 15)
        XCTAssertEqual(state.penaltyText(for: "B"), "Ann called Cambio but wasn't lowest")
        XCTAssertEqual(state.penaltyText(for: nil), "Ann called Cambio but wasn't lowest")
        XCTAssertEqual(state.penaltyText(for: "A"), "You called Cambio but weren't lowest")
        XCTAssertEqual(state.winnerLine, "Ben wins with 3")
    }

    func testNoCallerPenaltyWhenLowestOrTied() {
        let lowest = finished([["AS", "2S"], ["5H"]], cabo: 0)
        XCTAssertEqual(lowest.scores().map { $0.penalty }, [0, 0])
        XCTAssertEqual(lowest.winners, [0])
        XCTAssertNil(lowest.penaltyText(for: "A"))

        let tied = finished([["2S", "3S"], ["5H"], ["KS"]], cabo: 0)
        XCTAssertEqual(tied.scores().map { $0.penalty }, [0, 0, 0], "a tie isn't lower")
        XCTAssertEqual(tied.winners, [0, 1])

        let noCall = finished([["9S"], ["AH"]], cabo: nil)
        XCTAssertEqual(noCall.scores().map { $0.penalty }, [0, 0])

        var stillPlaying = finished([["9S"], ["AH"]], cabo: 0)
        stillPlaying.phase = .playing
        stillPlaying.end = nil
        XCTAssertEqual(stillPlaying.scores().map { $0.penalty }, [0, 0], "only counted at the end")
    }

    func testCallerPenaltyCanCostTheWin() {
        // Ann called with 2 and Ben has 1: Ann ends on 12, behind Cat's 8.
        let state = finished([["2S"], ["AH"], ["8C"]], cabo: 0)
        XCTAssertEqual(state.scores().map { $0.player }, [1, 2, 0])
        XCTAssertEqual(state.scores().map { $0.place }, [1, 2, 3])
    }

    func testRematch() throws {
        var e = Engine(state: try startedGame(players: 3, seed: 7))
        let first = e.state.turn
        try e.perform(.callCabo, by: testIDs[first])
        try e.endTurn(by: testIDs[first])
        while e.isPlaying {
            let id = testIDs[e.state.turn]
            try e.perform(.discard, by: id)
            try e.endTurn(by: id)
        }
        let old = e.state
        var rng = SeededRNG(seed: 99)
        let next = try old.rematch(by: "B", using: &rng)
        XCTAssertNotEqual(next.id, old.id)
        XCTAssertEqual(next.prev, old.id, "a rematch points back at the game it replaces")
        XCTAssertGreaterThan(next.seq, old.seq)
        XCTAssertEqual(next.host, "B")
        XCTAssertEqual(next.phase, .playing)
        XCTAssertEqual(next.players.map { $0.id }, old.players.map { $0.id })
        XCTAssertEqual(next.players.map { $0.name }, old.players.map { $0.name })
        XCTAssertEqual(next.players.map { $0.hand.count }, [4, 4, 4])
        XCTAssertNil(next.cabo)
        XCTAssertNil(next.end)
        XCTAssertFullDeck(Engine(state: next))
    }

    func testRematchNeedsAFinishedGameAndAPlayer() throws {
        let playing = try startedGame(players: 2)
        XCTAssertThrowsCabo(.gameNotFinished, try playing.rematch(by: "A"))
        var finished = playing
        finished.phase = .finished
        finished.end = .cabo
        XCTAssertThrowsCabo(.notAPlayer, try finished.rematch(by: "Z"))
    }
}

// MARK: - Encoding

final class EncodingTests: XCTestCase {
    func testRoundTripDealtGames() throws {
        for count in 2...4 {
            let state = try startedGame(players: count, seed: UInt64(count))
            XCTAssertEqual(try GameState.decode(state.encoded()), state)
            XCTAssertEqual(try GameState.decode(url: state.url()), state)
        }
    }

    func testRoundTripWithEmptySlotsCaboAndLastAction() throws {
        var e = makeEngine([["9H", "2S", "3S", "4S"], ["9S", "2H", "3H", "4H"]], discard: ["9C"])
        _ = try e.stack(StackAttempt(target: ref(0, 0)), by: "A")
        _ = try e.stack(StackAttempt(target: ref(1, 1)), by: "A") // miss: penalty card
        try e.perform(.callCabo, by: "A")
        try e.endTurn(by: "A")
        let state = e.state
        XCTAssertEqual(state.players[0].hand.first, .some(nil))
        XCTAssertEqual(state.cabo, 0)

        let decoded = try GameState.decode(url: state.url())
        XCTAssertEqual(decoded, state)
        XCTAssertEqual(decoded.last?.text, "Ann stacked a 9♥ ✓ · tried to stack a 9 on Ben's card — it was a 2♥. Penalty card! · called Cambio!")
    }

    func testURLShape() throws {
        let state = try startedGame(players: 2)
        let encoded = try state.encoded()
        XCTAssertFalse(encoded.contains("+"))
        XCTAssertFalse(encoded.contains("/"))
        XCTAssertFalse(encoded.contains("="))
        XCTAssertEqual(try state.url().absoluteString, "?s=" + encoded)
    }

    func testFourPlayerMessageStaysUnderAbout2KB() throws {
        var rng = SeededRNG(seed: 5)
        let ids = (0..<4).map { _ in UUID().uuidString }
        let names = ["Alexandria Q", "Bartholomew Longname", "Cat", "Dan"]
        var state = try GameState.newLobby(hostID: ids[0], name: names[0], using: &rng)
        for i in 1..<4 { try state.join(id: ids[i], name: names[i]) }
        try state.start(by: ids[0], using: &rng)

        // Give everyone penalty columns and a long last-move line.
        var e = Engine(state: state)
        for _ in 0..<8 {
            let me = e.state.turn
            let id = ids[me]
            let top = e.state.topDiscard!.rank
            if let miss = e.state.occupiedRefs.first(where: { e.state.card(at: $0)!.rank != top && $0.p != me }) {
                _ = try e.stack(StackAttempt(target: miss), by: id)
            }
            try e.perform(.swap(.deck, slot: 0), by: id)
            try e.endTurn(by: id)
        }
        let url = try e.state.url().absoluteString
        XCTAssertLessThan(url.utf8.count, 2048, "message is \(url.utf8.count) bytes")
    }

    func testRejectsGarbage() {
        XCTAssertThrowsCabo(.badEncoding, try GameState.decode("not base64!!"))
        XCTAssertThrowsCabo(.badEncoding, try GameState.decode(Base64URL.encode(Data("{}".utf8))))
        XCTAssertThrowsCabo(.badEncoding, try GameState.decode(Base64URL.encode(Data(#"{"v":1}"#.utf8))))
        XCTAssertThrowsCabo(.badEncoding, try GameState.decode(url: URL(string: "?x=1")!))
        XCTAssertThrowsCabo(.badEncoding, try GameState.decode(url: URL(string: "https://example.com")!))
    }

    func testRejectsNewerVersions() throws {
        var state = try startedGame(players: 2)
        state.v = GameState.currentVersion + 1
        XCTAssertThrowsCabo(.unsupportedVersion(3), try GameState.decode(state.encoded()))
    }

    func testOlderGamesKeepPlayingAtTheCurrentVersion() throws {
        var state = try startedGame(players: 2)
        XCTAssertEqual(state.v, 2)
        state.v = 1
        let decoded = try GameState.decode(state.encoded())
        XCTAssertEqual(decoded.v, 2, "anything this build sends needs this build's rules")
        XCTAssertEqual(state.v, 1, "encoding doesn't change the original")
    }

    func testRejectsInvalidState() throws {
        let good = try startedGame(players: 3)
        let breakages: [(String, (inout GameState) -> Void)] = [
            ("card out of range", { $0.deck.append(54) }),
            ("negative card", { $0.players[0].hand[0] = -1 }),
            ("duplicate card", { $0.deck.append($0.discard[0]) }),
            ("turn out of range", { $0.turn = 3 }),
            ("cabo out of range", { $0.cabo = 7 }),
            ("host not a player", { $0.host = "Z" }),
            ("duplicate player id", { $0.players[1].id = "A" }),
            ("too many players", { $0.players += [Player(id: "E", name: "E"), Player(id: "F", name: "F")] }),
            ("last.by out of range", { $0.last = LastAction(by: 5, text: "x") }),
            ("ref out of range", { $0.last = LastAction(by: 0, text: "x", refs: [CardRef(p: 0, s: 9)]) }),
            ("finished without a reason", { $0.phase = .finished }),
        ]
        for (label, breakIt) in breakages {
            var bad = good
            breakIt(&bad)
            XCTAssertThrowsError(try GameState.decode(bad.encoded()), label) { error in
                XCTAssertEqual(error as? CaboError, .badEncoding, label)
            }
        }
    }

    func testMidTurnSnapshotRoundTrip() throws {
        var e = makeEngine([["9H", "2S", "3S", "4S"], ["9S", "2H", "3H", "4H"]], deck: ["2C", "JC"], discard: ["9C"])
        _ = try e.stack(StackAttempt(target: ref(1, 0)), by: "A") // waiting for a give
        let data = try JSONEncoder().encode(e)
        var restored = try JSONDecoder().decode(Engine.self, from: data)
        XCTAssertEqual(restored, e)
        XCTAssertEqual(restored.turnState.pendingGive, ref(1, 0))

        try restored.give(slot: 2, by: "A")
        try restored.draw(from: .deck, by: "A")
        restored = try JSONDecoder().decode(Engine.self, from: try JSONEncoder().encode(restored))
        XCTAssertEqual(restored.heldCard, card("JC"))
        XCTAssertRejected(.holdingCard, &restored) { try $0.draw(from: .deck, by: "A") }
        try restored.perform(.blindSwap(ref(0, 0), ref(1, 1)), by: "A")
        try restored.endTurn(by: "A")
        XCTAssertEqual(restored.state.turn, 1)
    }

    func testMainActionCodable() throws {
        let actions: [MainAction] = [
            .callCabo, .swap(.deck, slot: 2), .swap(.discard, slot: 0), .discard,
            .peekOwn(slot: 3), .spy(ref(2, 1)), .blindSwap(ref(0, 1), ref(3, 4)), .look(ref(1, 2)),
        ]
        let decoded = try JSONDecoder().decode([MainAction].self, from: JSONEncoder().encode(actions))
        XCTAssertEqual(decoded, actions)
    }
}
