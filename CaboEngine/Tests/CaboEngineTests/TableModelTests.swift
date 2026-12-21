import XCTest
@testable import CaboEngine

private let annHand: [String?] = ["AS", "2S", "3S", "4S"]
private let benHand: [String?] = ["AH", "2H", "3H", "4H"]

/// A table for player `me` ("A" = Ann, "B" = Ben, ...) on a game built like `makeEngine`.
private func makeTable(
    _ hands: [[String?]],
    deck: [String] = ["2C", "3C", "4C"],
    discard: [String] = ["5D"],
    turn: Int = 0,
    cabo: Int? = nil,
    last: LastAction? = nil,
    me: String = "A",
    hasPeeked: Bool = true
) -> TableModel {
    var state = makeEngine(hands, deck: deck, discard: discard, turn: turn, cabo: cabo).state
    state.last = last
    return TableModel(state: state, playerID: me, hasPeeked: hasPeeked)
}

private func actions(_ table: TableModel) -> [TableAction] { table.buttons.map { $0.action } }
private func titles(_ table: TableModel) -> [String] { table.buttons.map { $0.title } }

private func faceUpRefs(_ table: TableModel) -> [CardRef] {
    table.displayState.occupiedRefs.filter {
        if case .up = table.face(at: $0) { return true }
        return false
    }
}

final class TableModelTests: XCTestCase {
    func testWaitingPlayerHasNothingToDo() {
        let table = makeTable([annHand, benHand], me: "B")
        XCTAssertEqual(table.step, .waiting("Ann"))
        XCTAssertEqual(table.instruction, "Waiting for Ann…")
        XCTAssertEqual(table.statusLine, "Waiting for Ann")
        XCTAssertEqual(table.buttons, [])
        XCTAssertEqual(table.validTargets, [])
        XCTAssertEqual(faceUpRefs(table), [])
        XCTAssertNil(table.heldCard)
        XCTAssertNil(table.engine)
        XCTAssertEqual(table.opponentOrder, [0])
    }

    func testOpeningPeekShowsOnlyMyBottomTwoCardsOnce() throws {
        var table = makeTable([annHand, benHand], me: "B", hasPeeked: false)
        XCTAssertEqual(table.step, .openingPeek, "the peek comes first, even when it isn't your turn")
        XCTAssertEqual(table.instruction, "Memorize your bottom two cards")
        XCTAssertEqual(actions(table), [.gotIt])
        XCTAssertEqual((0..<4).map { table.openingPeekFace(slot: $0) },
                       [.down, .up(card("2H")), .down, .up(card("4H"))])
        XCTAssertEqual(faceUpRefs(table), [], "the table itself stays face down")

        let update = try table.perform(.gotIt)
        XCTAssertTrue(update.markPeeked)
        XCTAssertEqual(table.step, .waiting("Ann"))
        XCTAssertEqual((0..<4).map { table.openingPeekFace(slot: $0) }, [.down, .down, .down, .down])
    }

    func testOpeningPeekBlocksMyTurnUntilGotIt() throws {
        var table = makeTable([annHand, benHand], hasPeeked: false)
        XCTAssertEqual(table.step, .openingPeek)
        XCTAssertThrowsCabo(.notAvailable, try table.perform(.drawFromDeck))
        _ = try table.perform(.gotIt)
        XCTAssertEqual(table.step, .beforeMain)
    }

    func testBeforeTheMainAction() {
        let table = makeTable([annHand, benHand])
        XCTAssertEqual(table.step, .beforeMain)
        XCTAssertEqual(table.statusLine, "Your turn!")
        XCTAssertEqual(table.instruction, "Draw a card, or stack on the 5♦")
        XCTAssertEqual(titles(table), ["Draw", "Take 5♦", "Call Cambio", "Stack…"])
        XCTAssertEqual(table.buttons.filter { $0.isPrimary }.map { $0.action }, [.drawFromDeck])
        XCTAssertTrue(table.canTapDeck)
        XCTAssertTrue(table.canTapDiscard)
        XCTAssertEqual(table.validTargets, [])
    }

    func testCaboCalledAndEmptyDeckChangeTheChoices() {
        let called = makeTable([annHand, benHand], cabo: 1)
        XCTAssertEqual(actions(called), [.drawFromDeck, .takeDiscard, .startStacking])
        XCTAssertEqual(called.statusLine, "Your turn! · Ben called Cambio!")

        let empty = makeTable([annHand, benHand], deck: [])
        XCTAssertEqual(actions(empty), [.takeDiscard, .callCabo, .startStacking])
        XCTAssertEqual(empty.instruction, "The deck is empty. Take the 5♦, or stack on it")
        XCTAssertFalse(empty.canTapDeck)
    }

    func testDrawFromDeckThenSwap() throws {
        var table = makeTable([annHand, benHand])
        _ = try table.tapDeck()
        XCTAssertEqual(table.step, .holding(.deck, nil))
        XCTAssertEqual(table.heldCard, card("4C"))
        XCTAssertEqual(table.instruction, "Tap one of your cards to swap")
        XCTAssertEqual(titles(table), ["Discard"])
        XCTAssertEqual(table.validTargets, Set((0..<4).map { ref(0, $0) }))
        XCTAssertEqual(table.highlight(at: ref(0, 2)), .target)
        XCTAssertTrue(table.isDimmed(ref(1, 0)), "opponent cards can't be tapped now")
        XCTAssertEqual(faceUpRefs(table), [], "the drawn card isn't in a slot yet")

        let update = try table.tap(ref(0, 2))
        XCTAssertNil(update.send)
        XCTAssertNil(table.heldCard)
        XCTAssertEqual(table.step, .afterMain)
        XCTAssertEqual(table.instruction, "Stack on the 3♠, or end your turn")
        XCTAssertEqual(titles(table), ["Stack…", "End turn"])
        XCTAssertEqual(table.face(at: ref(0, 2)), .down, "the swapped-in card is face down")
    }

    func testPowerCardsOffersPowerAndBack() throws {
        var table = makeTable([annHand, benHand], deck: ["2C", "9C"])
        _ = try table.perform(.drawFromDeck)
        XCTAssertEqual(table.step, .holding(.deck, .spy))
        XCTAssertEqual(titles(table), ["Discard", "Use power: Spy"])

        _ = try table.perform(.usePower)
        XCTAssertEqual(table.step, .choosingTargets(.spy, []))
        XCTAssertEqual(table.instruction, "Tap another player's card to spy on")
        XCTAssertEqual(titles(table), ["Back"])
        XCTAssertEqual(table.validTargets, Set((0..<4).map { ref(1, $0) }))

        _ = try table.perform(.back)
        XCTAssertEqual(table.step, .holding(.deck, .spy), "nothing was used up")
        XCTAssertEqual(table.heldCard, card("9C"))

        _ = try table.perform(.usePower)
        _ = try table.tap(ref(1, 2))
        XCTAssertEqual(table.step, .revealing(ref(1, 2), card("3H")))
        XCTAssertEqual(table.instruction, "Ben's card is the 3♥. Remember it!")
        XCTAssertEqual(table.face(at: ref(1, 2)), .up(card("3H")))
        XCTAssertEqual(faceUpRefs(table), [ref(1, 2)])
        XCTAssertEqual(titles(table), ["Done"])

        _ = try table.perform(.doneRevealing)
        XCTAssertEqual(table.face(at: ref(1, 2)), .down)
        XCTAssertEqual(table.step, .afterMain)
    }

    func testBlackKingLookThenSwap() throws {
        var table = makeTable([annHand, benHand], deck: ["2C", "KS"])
        _ = try table.perform(.drawFromDeck)
        XCTAssertEqual(table.step, .holding(.deck, .lookAndSwap))
        XCTAssertEqual(titles(table), ["Discard", "Use power: Look & swap"])

        _ = try table.perform(.usePower)
        XCTAssertEqual(table.instruction, "Tap another player's card to look at")
        XCTAssertEqual(table.validTargets, Set((0..<4).map { ref(1, $0) }))

        _ = try table.tap(ref(1, 2))
        XCTAssertEqual(table.step, .trading(ref(1, 2), card("3H")))
        XCTAssertEqual(table.instruction, "Ben's card is the 3♥. Tap one of yours to swap for it")
        XCTAssertEqual(faceUpRefs(table), [ref(1, 2)])
        XCTAssertEqual(table.highlight(at: ref(1, 2)), .picked)
        XCTAssertFalse(table.isDimmed(ref(1, 2)))
        XCTAssertTrue(table.isDimmed(ref(1, 0)))
        XCTAssertEqual(table.validTargets, Set((0..<4).map { ref(0, $0) }))
        XCTAssertEqual(titles(table), ["Don't swap"])
        XCTAssertTrue(table.isPicking)

        // A snapshot mid-look comes back in the same place.
        let restored = try JSONDecoder().decode(TableModel.self, from: JSONEncoder().encode(table))
        XCTAssertEqual(restored.step, .trading(ref(1, 2), card("3H")))

        _ = try table.tap(ref(0, 0))
        XCTAssertEqual(table.step, .afterMain)
        XCTAssertEqual(table.displayState.players[0].hand[0], c("3H"))
        XCTAssertEqual(table.displayState.players[1].hand[2], c("AS"))
        XCTAssertEqual(table.flash, "You took Ben's 3♥.")
        XCTAssertEqual(faceUpRefs(table), [])

        let update = try table.perform(.endTurn)
        XCTAssertEqual(update.send?.last?.text, "Ann used a K♠ to look at one of Ben's cards and swapped for it")
    }

    func testBlackKingLookWithoutSwapping() throws {
        var table = makeTable([annHand, benHand], deck: ["2C", "KC"])
        _ = try table.perform(.drawFromDeck)
        _ = try table.perform(.usePower)
        _ = try table.tap(ref(1, 0))
        _ = try table.perform(.dontSwap)
        XCTAssertEqual(table.step, .afterMain)
        XCTAssertEqual(table.flash, "You kept your cards.")
        XCTAssertEqual(faceUpRefs(table), [])
        XCTAssertEqual(table.displayState.players[0].hand, annHand.map { $0.map(c) })
    }

    func testRedKingIsJustACard() throws {
        var table = makeTable([annHand, benHand], deck: ["2C", "KD"])
        _ = try table.perform(.drawFromDeck)
        XCTAssertEqual(table.step, .holding(.deck, nil))
        XCTAssertEqual(titles(table), ["Discard"])
    }

    func testPeekShowsYourOwnCard() throws {
        var table = makeTable([annHand, benHand], deck: ["2C", "7C"])
        _ = try table.perform(.drawFromDeck)
        _ = try table.perform(.usePower)
        XCTAssertEqual(table.instruction, "Tap one of your cards to peek")
        XCTAssertEqual(table.validTargets, Set((0..<4).map { ref(0, $0) }))
        _ = try table.tap(ref(0, 1))
        XCTAssertEqual(table.instruction, "Your card is the 2♠. Remember it!")
        XCTAssertEqual(faceUpRefs(table), [ref(0, 1)])
    }

    func testBlindSwapPicksTwoCards() throws {
        var table = makeTable([annHand, benHand], deck: ["2C", "JC"])
        _ = try table.perform(.drawFromDeck)
        _ = try table.perform(.usePower)
        XCTAssertEqual(table.instruction, "Tap two cards to swap")
        _ = try table.tap(ref(0, 0))
        XCTAssertEqual(table.step, .choosingTargets(.swap, [ref(0, 0)]))
        XCTAssertEqual(table.instruction, "Tap one more card to swap")
        XCTAssertEqual(table.highlight(at: ref(0, 0)), .picked)
        XCTAssertFalse(table.validTargets.contains(ref(0, 0)))

        _ = try table.tap(ref(1, 3))
        XCTAssertEqual(table.step, .afterMain)
        XCTAssertEqual(table.displayState.players[0].hand[0], c("4H"))
        XCTAssertEqual(table.flash, "Swapped. Nobody saw the cards.")
        XCTAssertEqual(faceUpRefs(table), [])
    }

    func testTakeDiscardAndPutBack() throws {
        var table = makeTable([annHand, benHand])
        _ = try table.tapDiscard()
        XCTAssertEqual(table.step, .holding(.discard, nil))
        XCTAssertEqual(table.heldCard, card("5D"))
        XCTAssertEqual(titles(table), ["Put back"])
        _ = try table.tapDiscard()
        XCTAssertEqual(table.step, .beforeMain)
        XCTAssertEqual(table.displayState.topDiscard, card("5D"))
    }

    func testStackingRightThenWrong() throws {
        var table = makeTable([["9H", "2S", "3S", "4S"], ["9S", "2H", "3H", "4H"]], discard: ["9C"])
        _ = try table.perform(.startStacking)
        XCTAssertEqual(table.step, .stacking)
        XCTAssertEqual(table.instruction, "Tap any card you think is a 9")
        XCTAssertEqual(titles(table), ["Done stacking"])
        XCTAssertEqual(table.validTargets.count, 8, "every face-down card on the table")

        let right = try table.tap(ref(0, 0))
        XCTAssertEqual(right.feedback, .success)
        XCTAssertEqual(table.flash, "Stacked the 9♥!")
        XCTAssertEqual(table.flashTone, .success)
        XCTAssertEqual(table.step, .stacking, "keep stacking until you miss")
        XCTAssertEqual(table.face(at: ref(0, 0)), .empty)

        let wrong = try table.tap(ref(1, 1))
        XCTAssertEqual(wrong.feedback, .failure)
        XCTAssertEqual(table.flash, "Wrong — it was the 2♥. Penalty card!")
        XCTAssertEqual(table.flashTone, .failure)
        XCTAssertEqual(table.face(at: ref(1, 1)), .up(card("2H")), "shown for a moment")
        XCTAssertEqual(table.face(at: ref(0, 4)), .down, "the penalty card arrives face down")
        XCTAssertEqual(table.step, .beforeMain)
        XCTAssertFalse(actions(table).contains(.startStacking), "stacking is locked")
        XCTAssertEqual(table.instruction, "Draw a card")

        table.hideGuess()
        XCTAssertEqual(table.face(at: ref(1, 1)), .down)
    }

    func testWrongGuessFlipsBackOnTheNextStep() throws {
        var table = makeTable([["9H", "2S"], benHand], discard: ["9C"])
        _ = try table.perform(.startStacking)
        _ = try table.tap(ref(0, 1))
        XCTAssertEqual(table.shownGuess, ref(0, 1))
        _ = try table.perform(.drawFromDeck)
        XCTAssertNil(table.shownGuess)
    }

    func testStackingAnOpponentsCardThenGiving() throws {
        var table = makeTable([["9H", "2S", "3S", "4S"], ["9S", "2H", "3H", "4H"]], discard: ["9C"])
        _ = try table.perform(.startStacking)
        _ = try table.tap(ref(1, 0))
        XCTAssertEqual(table.flash, "It was the 9♠!")
        XCTAssertEqual(table.step, .giving(to: 1))
        XCTAssertEqual(table.instruction, "Pick one of your cards to give to Ben")
        XCTAssertEqual(table.buttons, [])
        XCTAssertEqual(table.validTargets, Set((0..<4).map { ref(0, $0) }))

        _ = try table.tap(ref(0, 3))
        XCTAssertEqual(table.step, .stacking, "back to stacking after giving")
        XCTAssertEqual(table.displayState.players[1].hand[0], c("4S"))
        XCTAssertEqual(table.face(at: ref(1, 0)), .down, "the given card stays hidden")
    }

    func testEndTurnSendsAndHandsOver() throws {
        var table = makeTable([annHand, benHand])
        _ = try table.perform(.drawFromDeck)
        _ = try table.perform(.discardHeld)
        let update = try table.perform(.endTurn)
        let sent = try XCTUnwrap(update.send)
        XCTAssertEqual(sent.seq, 11)
        XCTAssertEqual(sent.turn, 1)
        XCTAssertEqual(table.state, sent)
        XCTAssertEqual(table.step, .waiting("Ben"))
        XCTAssertNil(table.engine)
    }

    func testGameOverMidTurnSendsAndRevealsEverything() throws {
        var table = makeTable([[nil, "9H", nil, nil], benHand], discard: ["9C"])
        _ = try table.perform(.startStacking)
        let update = try table.tap(ref(0, 1))
        XCTAssertEqual(update.send?.phase, .finished)
        XCTAssertEqual(table.step, .finished)
        XCTAssertEqual(table.instruction, "Ann wins with 0")
        XCTAssertEqual(table.buttons, [])
        XCTAssertEqual(faceUpRefs(table).count, 4, "every card face up at the end")
    }

    func testLastMoveGlowsUntilYouAct() throws {
        let last = LastAction(by: 1, text: "Ben used a 9♣ to look at one of Ann's cards", refs: [ref(1, 2)])
        var table = makeTable([annHand, benHand], last: last)
        XCTAssertEqual(table.highlight(at: ref(1, 2)), .lastMove)
        XCTAssertEqual(table.lastMoveText, last.text)
        _ = try table.perform(.drawFromDeck)
        XCTAssertEqual(table.highlight(at: ref(1, 2)), .none)
        XCTAssertTrue(table.isDimmed(ref(1, 2)))

        let watcher = makeTable([annHand, benHand], last: last, me: "B")
        XCTAssertEqual(watcher.highlight(at: ref(1, 2)), .lastMove)
    }

    func testUnavailableStepsAreRejectedWithoutChanges() {
        var table = makeTable([annHand, benHand])
        let before = table
        XCTAssertThrowsCabo(.notAvailable, try table.perform(.endTurn))
        XCTAssertThrowsCabo(.notAvailable, try table.perform(.usePower))
        XCTAssertThrowsCabo(.notAvailable, try table.tap(ref(1, 0)))
        XCTAssertEqual(table, before)

        var waiting = makeTable([annHand, benHand], me: "B")
        XCTAssertThrowsCabo(.notAvailable, try waiting.tapDeck())
        XCTAssertThrowsCabo(.notAvailable, try waiting.perform(.drawFromDeck))
    }

    func testSpectatorSeesTheGameButCantAct() {
        let table = makeTable([annHand, benHand], me: "Z", hasPeeked: false)
        XCTAssertFalse(table.isOpeningPeek)
        XCTAssertEqual(table.instruction, "Ann is playing…")
        XCTAssertEqual(table.opponentOrder, [0, 1])
        XCTAssertEqual(table.buttons, [])
    }

    func testOpponentOrderFollowsTheTurnOrder() {
        let hands = [annHand, benHand, ["AD", "2D"], ["AC", "2C"]]
        XCTAssertEqual(makeTable(hands, deck: ["5C"], me: "C").opponentOrder, [3, 0, 1])
    }

    func testStaleBubbleIsReadOnly() {
        let last = LastAction(by: 1, text: "Ben drew and discarded 6♣", refs: [ref(1, 2)])
        let state = makeEngine([annHand, benHand]).state
        var withLast = state
        withLast.last = last
        let stale = TableModel(state: withLast, playerID: "A", hasPeeked: false, staleness: .newerMove)
        XCTAssertEqual(stale.step, .stale)
        XCTAssertEqual(stale.instruction, "There's a newer move. Open the latest Cambio bubble.")
        XCTAssertEqual(stale.statusLine, "This bubble is out of date")
        XCTAssertFalse(stale.isOpeningPeek, "no opening peek from an old bubble")
        XCTAssertFalse(stale.isMyTurn, "it's Ann's turn in this state, but the bubble is old")
        XCTAssertNil(stale.engine)
        XCTAssertEqual(stale.buttons, [])
        XCTAssertEqual(stale.validTargets, [])
        XCTAssertEqual(stale.lastMoveRefs, [])
        XCTAssertFalse(stale.canTapDeck)
        XCTAssertEqual(faceUpRefs(stale), [])

        let replaced = TableModel(state: state, playerID: "A", hasPeeked: true, staleness: .rematch)
        XCTAssertEqual(replaced.instruction, "There's a rematch. Open the latest Cambio bubble.")
    }

    func testSnapshotRoundTrip() throws {
        var table = makeTable([annHand, benHand], deck: ["2C", "JC"])
        _ = try table.perform(.drawFromDeck)
        _ = try table.perform(.usePower)
        _ = try table.tap(ref(1, 1))
        let restored = try JSONDecoder().decode(TableModel.self, from: JSONEncoder().encode(table))
        XCTAssertEqual(restored, table)
        XCTAssertEqual(restored.step, .choosingTargets(.swap, [ref(1, 1)]))
    }
}

final class DisplayTextTests: XCTestCase {
    func testSubcaptions() throws {
        var lobby = try GameState.newLobby(hostID: "A", name: "Ann")
        try lobby.join(id: "B", name: "Ben")
        XCTAssertEqual(lobby.subcaption, "Tap to join · 2/4")

        XCTAssertEqual(makeEngine([annHand, benHand]).state.subcaption, "Ann's turn")
        XCTAssertEqual(makeEngine([annHand, benHand], cabo: 1).state.subcaption, "Ann's turn · Cambio called!")

        var finished = makeEngine([["AS", "2S"], ["3H"], ["KD", "4D"]]).state
        finished.phase = .finished
        finished.end = .cabo
        XCTAssertEqual(finished.subcaption, "Ann, Ben and Cat tie with 3")
        finished.players[2].hand = [c("KD")] as [Int?]
        XCTAssertEqual(finished.subcaption, "Cat wins with \u{2212}1")
        XCTAssertEqual(finished.endReasonText, "The Cambio round is over")
    }

    func testBubbleSaysWhoseTurnItIsForEachViewer() throws {
        var lobby = try GameState.newLobby(hostID: "A", name: "Ann")
        XCTAssertEqual(lobby.bubbleHeadline(for: "A"), "Waiting for players · 1/4")
        XCTAssertEqual(lobby.bubbleHeadline(for: "B"), "Tap to join · 1/4")
        XCTAssertEqual(lobby.bubbleDetail, "Ann is looking for players")
        try lobby.join(id: "B", name: "Ben")
        XCTAssertEqual(lobby.bubbleHeadline(for: "A"), "Tap to start · 2/4")
        XCTAssertEqual(lobby.bubbleHeadline(for: "B"), "Waiting for Ann to start")
        XCTAssertEqual(lobby.bubbleDetail, "Ann · Ben")

        let playing = makeEngine([annHand, benHand], turn: 1).state
        XCTAssertEqual(playing.bubbleHeadline(for: "B"), "Your turn!")
        XCTAssertEqual(playing.bubbleHeadline(for: "A"), "Waiting for Ben")
        XCTAssertEqual(playing.bubbleHeadline(for: "Z"), "Ben's turn")
        XCTAssertEqual(playing.bubbleHeadline(for: nil), "Ben's turn")
        XCTAssertEqual(makeEngine([annHand, benHand], cabo: 1).state.bubbleDetail, "Ben called Cambio — last round")

        var finished = makeEngine([["AS", "2S"], ["10H"]]).state
        finished.phase = .finished
        finished.end = .deckEmpty
        XCTAssertEqual(finished.bubbleHeadline(for: "A"), "You win with 3!")
        XCTAssertEqual(finished.bubbleHeadline(for: "B"), "Ann wins with 3")
        XCTAssertEqual(finished.resultHeadline(for: "A"), "You win!")
        XCTAssertEqual(finished.resultHeadline(for: "B"), "Ann wins!")
        XCTAssertEqual(finished.bubbleDetail, "The deck ran out")

        finished.players[1].hand = [c("3H")]
        XCTAssertEqual(finished.bubbleHeadline(for: "B"), "You tied for the win!")
        XCTAssertEqual(finished.resultHeadline(for: "Z"), "It's a tie!")

        // Ann called Cambio on 3 but Ben has 2: Ben wins and Ann's 3 becomes 13.
        finished.cabo = 0
        finished.players[1].hand = [c("2H")]
        XCTAssertEqual(finished.bubbleHeadline(for: "B"), "You win with 2!")
        XCTAssertEqual(finished.bubbleHeadline(for: "A"), "Ben wins with 2")
        XCTAssertEqual(finished.resultHeadline(for: "A"), "Ben wins!")
        XCTAssertEqual(finished.finalTotal(0), 13)
    }

    func testLobbyStatusLines() throws {
        var lobby = try GameState.newLobby(hostID: "A", name: "Ann")
        XCTAssertEqual(TableModel(state: lobby, playerID: "A", hasPeeked: false).statusLine, "Waiting for players to join · 1/4")
        XCTAssertEqual(TableModel(state: lobby, playerID: "B", hasPeeked: false).statusLine, "Ann wants to play Cambio · 1/4")
        try lobby.join(id: "B", name: "Ben")
        XCTAssertEqual(TableModel(state: lobby, playerID: "A", hasPeeked: false).statusLine, "Ready to start · 2/4")
        XCTAssertEqual(TableModel(state: lobby, playerID: "B", hasPeeked: false).statusLine, "Waiting for Ann to start · 2/4")
        XCTAssertEqual(TableModel(state: lobby, playerID: "B", hasPeeked: false).step, .notPlaying)
    }
}

/// Plays whole games where every player only uses what their own screen offers (buttons and highlighted cards),
/// and checks every player's screen after every tap.
final class TableSimulationTests: XCTestCase {
    private enum Choice { case button(TableAction), tap(CardRef) }

    func testRandomGamesNeverLeakCardsOrDeadEnd() throws {
        for seed in 0..<150 {
            var rng = SeededRNG(seed: UInt64(seed) &+ 1_000)
            let count = 2 + seed % 3
            var state = try startedGame(players: count, seed: UInt64(seed) &+ 77)
            var tables = (0..<count).map { TableModel(state: state, playerID: testIDs[$0], hasPeeked: false) }
            var turns = 0

            while state.phase == .playing && turns < 400 {
                turns += 1
                let p = state.turn
                for other in tables.indices where other != p {
                    checkWaiting(tables[other], seed: seed)
                }

                var table = tables[p]
                var sent: GameState?
                var steps = 0
                while sent == nil {
                    steps += 1
                    guard steps < 300 else { return XCTFail("seed \(seed): turn never ended at \(table.step)") }
                    checkActing(table, seed: seed)
                    let choice = pick(table, steps: steps, turns: turns, rng: &rng)
                    let update: TableUpdate
                    switch choice {
                    case .button(let action): update = try table.perform(action)
                    case .tap(let ref): update = try table.tap(ref)
                    }
                    sent = update.send
                }

                let next = sent!
                XCTAssertEqual(next.seq, state.seq + 1, "one message per turn")
                state = try GameState.decode(url: next.url())
                tables = tables.map { TableModel(state: state, playerID: $0.playerID, hasPeeked: $0.hasPeeked) }
            }

            XCTAssertEqual(state.phase, .finished, "seed \(seed)")
            for table in tables {
                XCTAssertEqual(table.step, .finished)
                XCTAssertEqual(table.buttons, [])
                XCTAssertEqual(faceUpRefs(table).count, state.occupiedRefs.count, "everything revealed at the end")
            }
        }
    }

    /// The acting player: never stuck, never sees more than the one card they're entitled to.
    private func checkActing(_ table: TableModel, seed: Int) {
        let label = "seed \(seed), step \(table.step)"
        XCTAssertFalse(table.instruction.isEmpty, label)
        XCTAssertFalse(table.buttons.isEmpty && table.validTargets.isEmpty, "dead end: \(label)")
        XCTAssertTrue(table.validTargets.isSubset(of: Set(table.displayState.occupiedRefs)), label)

        let up = faceUpRefs(table)
        XCTAssertLessThanOrEqual(up.count, 1, label)
        if let ref = up.first {
            if case .revealing(let shown, let card) = table.step {
                XCTAssertEqual(shown, ref, label)
                XCTAssertEqual(table.displayState.card(at: ref), card, label)
            } else if case .trading(let shown, let card) = table.step {
                XCTAssertEqual(shown, ref, label)
                XCTAssertNotEqual(shown.p, table.myIndex, "a King looks at someone else's card: \(label)")
                XCTAssertEqual(table.displayState.card(at: ref), card, label)
            } else {
                XCTAssertEqual(table.shownGuess, ref, "only a wrong guess may be face up: \(label)")
            }
        }
        checkOpeningPeek(table, label: label)
    }

    /// Everyone else: nothing to do, nothing face up, no drawn card.
    private func checkWaiting(_ table: TableModel, seed: Int) {
        let label = "seed \(seed), waiting \(table.playerID)"
        XCTAssertEqual(faceUpRefs(table), [], label)
        XCTAssertNil(table.heldCard, label)
        XCTAssertEqual(table.validTargets, [], label)
        XCTAssertEqual(table.buttons.map { $0.action }, table.isOpeningPeek ? [.gotIt] : [], label)
        checkOpeningPeek(table, label: label)
    }

    private func checkOpeningPeek(_ table: TableModel, label: String) {
        for slot in 0..<4 {
            if case .up = table.openingPeekFace(slot: slot) {
                XCTAssertTrue(table.isOpeningPeek && GameState.openingPeekSlots.contains(slot), label)
            }
        }
    }

    private func pick(_ table: TableModel, steps: Int, turns: Int, rng: inout SeededRNG) -> Choice {
        let buttons = table.buttons.map { $0.action }
        let targets = table.validTargets.sorted { ($0.p, $0.s) < ($1.p, $1.s) }

        if buttons.contains(.gotIt) { return .button(.gotIt) }
        if buttons.contains(.callCabo) && (turns > 50 || Int.random(in: 0..<30, using: &rng) == 0) {
            return .button(.callCabo)
        }

        // After a while, make progress so the turn ends.
        if steps > 25 {
            for action in [TableAction.doneRevealing, .dontSwap, .doneStacking, .endTurn, .discardHeld, .drawFromDeck, .takeDiscard]
            where buttons.contains(action) {
                return .button(action)
            }
            if let first = targets.first { return .tap(first) }
        }

        // While stacking, "remember" a matching card half the time.
        if case .stacking = table.step, let top = table.displayState.topDiscard, Bool.random(using: &rng) {
            let matching = targets.filter { table.displayState.card(at: $0)?.rank == top.rank }
            if let hit = matching.randomElement(using: &rng) { return .tap(hit) }
        }

        let options = buttons.filter { $0 != .callCabo }.map { Choice.button($0) } + targets.map { Choice.tap($0) }
        return options.randomElement(using: &rng) ?? .button(buttons.first ?? .endTurn)
    }
}
