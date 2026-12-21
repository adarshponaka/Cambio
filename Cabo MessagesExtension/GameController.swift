import Foundation
import UIKit
import SwiftUI
import Messages
import CaboEngine

/// Connects the game to iMessage. Loads and sends messages, keeps the local player's `TableModel` (which holds
/// all turn logic and decides what's visible), and plays haptics.
final class GameController: ObservableObject {
    // Hooks set by MessagesViewController. `onSend` gets the message and the state it carries.
    var onRequestStyle: (MSMessagesAppPresentationStyle) -> Void = { _ in }
    var onSend: (MSMessage, GameState) -> Void = { _, _ in }

    @Published var presentationStyle: MSMessagesAppPresentationStyle = .compact
    /// The local player's view of the current game. Nil until a game is loaded or created.
    @Published private(set) var table: TableModel?
    @Published var errorMessage: String?
    @Published var showsNewGameForm = false
    @Published var showsRules = false
    /// The game-over panel. "View table" hides it; "Results" brings it back.
    @Published var showsResults = true
    @Published var nickname = ""

    private(set) var localID = ""
    private var session: MSSession?
    private let defaults = UserDefaults.standard
    /// A message handed to Messages but maybe not sent yet (the insert fallback), and the table to go back to
    /// if the player deletes it instead of sending.
    private var pendingSend: (message: MSMessage, before: TableModel?)?

    var isCompact: Bool { presentationStyle == .compact }
    var isTranscript: Bool { presentationStyle == .transcript }
    var state: GameState? { table?.state }
    var isHost: Bool { table?.isHost ?? false }
    var isMyTurn: Bool { table?.isMyTurn ?? false }
    var statusLine: String { table?.statusLine ?? "Play Cambio with this conversation" }

    /// The player this device plays as (normally the Messages participant ID; see `claimSeat`).
    var playerID: String { table?.playerID ?? localID }

    // MARK: - Conversation events

    func activate(conversation: MSConversation, style: MSMessagesAppPresentationStyle) {
        presentationStyle = style
        setLocalID(conversation.localParticipantIdentifier.uuidString)
        if let message = conversation.selectedMessage {
            load(message)
        }
    }

    func select(_ message: MSMessage, conversation: MSConversation) {
        setLocalID(conversation.localParticipantIdentifier.uuidString)
        load(message)
    }

    /// A message from another participant arrived while the extension is open.
    func receive(_ message: MSMessage) {
        guard let url = message.url,
              let incoming = try? GameState.decode(url: url),
              let current = state,
              current.id == incoming.id,
              incoming.seq > current.seq
        else { return }
        let interrupted = table?.engine?.hasActed ?? false
        session = message.session ?? session
        if let table = table { clearTurn(table.state, table.playerID) }
        noteSeen(incoming)
        show(incoming)
        if interrupted {
            errorMessage = "Someone else moved first, so your turn was undone. Here's the latest move."
        }
    }

    /// The player deleted a message we put in the text field instead of sending it: go back to before.
    func sendCancelled(_ message: MSMessage) {
        guard let pending = pendingSend, pending.message === message else { return }
        pendingSend = nil
        guard let before = pending.before else { return }
        defaults.set(before.state.seq, forKey: seqKey(before.state.id))
        table = before
        saveTurn()
    }

    func sendStarted(_ message: MSMessage) {
        if pendingSend?.message === message { pendingSend = nil }
    }

    private func setLocalID(_ id: String) {
        guard id != localID else { return }
        localID = id
        nickname = ""
        // A different participant (e.g. switching sides in the simulator): rebuild what they may see.
        if let state = state { show(state) }
    }

    private func load(_ message: MSMessage) {
        guard let url = message.url else { return }
        let incoming: GameState
        do {
            incoming = try GameState.decode(url: url)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        if let current = state, current.id == incoming.id, incoming.seq <= current.seq, table?.staleness == nil {
            // Same or older than what we already have open: keep ours, including any turn in progress.
            if let bubbleSession = message.session { session = bubbleSession }
            return
        }
        session = message.session
        showsNewGameForm = false
        show(incoming) // read-only if we've seen a newer move or a rematch
        noteSeen(incoming)
    }

    /// Builds the table for `newState`: read-only for an old bubble, and with this player's turn in progress
    /// restored if they closed Cambio mid-turn.
    private func show(_ newState: GameState) {
        if newState.id != state?.id || newState.phase != .finished { showsResults = true }
        let player = seat(in: newState)
        let staleness: TableModel.Staleness?
        if defaults.string(forKey: rematchKey(newState.id)) != nil {
            staleness = .rematch
        } else if newState.seq < defaults.integer(forKey: seqKey(newState.id)) {
            staleness = .newerMove
        } else {
            staleness = nil
        }
        if staleness == nil, let saved = savedTurn(for: newState, player: player) {
            table = saved
        } else {
            table = TableModel(
                state: newState,
                playerID: player,
                hasPeeked: defaults.bool(forKey: peekKey(newState.id, player)),
                staleness: staleness
            )
        }
        errorMessage = nil
    }

    private func peekKey(_ gameID: String, _ player: String) -> String { "peeked.\(gameID).\(player)" }

    // MARK: - Remembering what this phone has seen

    private func seqKey(_ gameID: String) -> String { "seq.\(gameID)" }
    private func rematchKey(_ gameID: String) -> String { "rematch.\(gameID)" }

    /// Records the highest move seen for a game (so older bubbles open read-only) and which games a rematch replaced.
    private func noteSeen(_ state: GameState) {
        if state.seq > defaults.integer(forKey: seqKey(state.id)) {
            defaults.set(state.seq, forKey: seqKey(state.id))
        }
        if let previous = state.prev {
            defaults.set(state.id, forKey: rematchKey(previous))
        }
    }

    // MARK: - Turn in progress

    /// Every step of a turn is final, so the turn in progress is saved after each one. Closing Cambio can't undo a
    /// draw or a wrong stack: reopening the same bubble restores it.
    private func turnKey(_ state: GameState, _ player: String) -> String { "turn.\(state.id).\(state.seq).\(player)" }

    private func saveTurn() {
        guard let table = table, table.isMyTurn, let data = try? JSONEncoder().encode(table) else { return }
        defaults.set(data, forKey: turnKey(table.state, table.playerID))
    }

    private func savedTurn(for state: GameState, player: String) -> TableModel? {
        guard state.phase == .playing, state.currentPlayer?.id == player,
              let data = defaults.data(forKey: turnKey(state, player)),
              var saved = try? JSONDecoder().decode(TableModel.self, from: data),
              saved.state == state, saved.playerID == player
        else { return nil }
        saved.hideGuess()
        return saved
    }

    private func clearTurn(_ state: GameState, _ player: String) {
        defaults.removeObject(forKey: turnKey(state, player))
    }

    // MARK: - Identity

    /// Which player this device is in `state`. Normally that's the Messages participant ID. The simulator hands
    /// out new participant IDs every so often, so there a player can claim their seat again (see `claimSeat`).
    private func seat(in state: GameState) -> String {
        if state.index(of: localID) != nil { return localID }
        if let claimed = defaults.string(forKey: seatKey(state.id)), state.index(of: claimed) != nil { return claimed }
        return localID
    }

    private func seatKey(_ gameID: String) -> String { "seat.\(gameID).\(localID)" }

    /// Only offered in the simulator, where participant IDs change; on a real phone this would let anyone in the
    /// chat take over someone else's hand.
    var canClaimSeat: Bool {
        #if targetEnvironment(simulator)
        return table.map { $0.myIndex == nil } ?? false
        #else
        return false
        #endif
    }

    func claimSeat(_ player: String) {
        guard canClaimSeat, let state = state, state.index(of: player) != nil else { return }
        defaults.set(player, forKey: seatKey(state.id))
        show(state)
    }

    // MARK: - Lobby

    func expand() {
        errorMessage = nil
        onRequestStyle(.expanded)
    }

    func openNewGameForm() {
        nickname = ""
        showsNewGameForm = true
        expand()
    }

    func closeNewGameForm() {
        showsNewGameForm = false
        errorMessage = nil
    }

    func createGame() {
        run {
            let lobby = try GameState.newLobby(hostID: localID, name: try validNickname())
            session = nil // a new game gets its own bubble
            showsNewGameForm = false
            send(lobby)
        }
    }

    func joinGame() {
        run {
            guard var s = state else { return }
            try s.join(id: localID, name: try validNickname())
            send(s)
        }
    }

    func startGame() {
        run {
            guard var s = state else { return }
            try s.start(by: playerID)
            send(s)
        }
    }

    /// Same players, new deal, sent in the same bubble.
    func rematch() {
        run {
            guard let s = state else { return }
            send(try s.rematch(by: playerID))
        }
    }

    private func validNickname() throws -> String {
        guard let name = GameState.cleanName(nickname) else { throw CaboError.invalidName }
        return name
    }

    // MARK: - Table

    func perform(_ action: TableAction) {
        update { try $0.perform(action) }
    }

    func tap(_ ref: CardRef) {
        guard table?.validTargets.contains(ref) == true else { return }
        update { try $0.tap(ref) }
    }

    func tapDeck() {
        guard table?.canTapDeck == true else { return }
        update { try $0.tapDeck() }
    }

    func tapDiscard() {
        guard table?.canTapDiscard == true else { return }
        update { try $0.tapDiscard() }
    }

    private func update(_ step: (inout TableModel) throws -> TableUpdate) {
        guard var current = table else { return }
        let before = current
        errorMessage = nil
        do {
            let result = try step(&current)
            withAnimation(GameController.motion) {
                table = current
            }
            play(result.feedback)
            if result.markPeeked {
                defaults.set(true, forKey: peekKey(current.state.id, current.playerID))
            }
            if let newState = result.send {
                clearTurn(before.state, before.playerID)
                send(newState, undo: before)
            } else {
                saveTurn()
            }
            if current.shownGuess != nil {
                scheduleHideGuess()
            }
        } catch {
            errorMessage = error.localizedDescription
            play(.failure)
        }
    }

    /// A wrongly stacked card is shown face up for a moment, then flips back down.
    private func scheduleHideGuess() {
        let guess = table?.shownGuess
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self = self, var current = self.table, current.shownGuess == guess else { return }
            current.hideGuess()
            withAnimation(.easeInOut(duration: 0.35)) {
                self.table = current
            }
        }
    }

    private func play(_ feedback: Feedback?) {
        switch feedback {
        case .select?:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .success?:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .failure?:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case nil:
            break
        }
    }

    // MARK: - Plumbing

    private func run(_ body: () throws -> Void) {
        errorMessage = nil
        do {
            try body()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Springy motion for table changes, or a quick fade when Reduce Motion is on.
    static var motion: Animation {
        UIAccessibility.isReduceMotionEnabled
            ? .easeInOut(duration: 0.2)
            : .spring(response: 0.42, dampingFraction: 0.84)
    }

    private func send(_ newState: GameState, undo: TableModel? = nil) {
        let url: URL
        do {
            url = try newState.url()
        } catch {
            errorMessage = "Couldn't save the game."
            return
        }
        let message = MSMessage(session: session ?? MSSession())
        session = message.session
        message.url = url
        message.summaryText = newState.last?.text ?? "Cambio"

        pendingSend = (message, undo ?? table)
        noteSeen(newState)
        withAnimation(GameController.motion) {
            show(newState)
        }
        onSend(message, newState)
    }
}

#if PREVIEW
// Only compiled into the Cambio Preview app.
extension GameController {
    enum PreviewHistory { case keep, fresh, newerMoveSeen, rematchSeen }

    /// Shows a game as `playerID` sees it, without a conversation. `peeked` overrides the opening-peek flag;
    /// `history` controls what this "phone" remembers about the game (fresh, or as if it saw a newer move or a rematch).
    func previewShow(_ newState: GameState?, as playerID: String, peeked: Bool? = nil, history: PreviewHistory = .keep) {
        localID = playerID
        session = nil
        showsNewGameForm = false
        showsRules = false
        nickname = ""
        if let newState = newState {
            if let peeked = peeked { defaults.set(peeked, forKey: peekKey(newState.id, playerID)) }
            if history != .keep {
                defaults.removeObject(forKey: seqKey(newState.id))
                defaults.removeObject(forKey: rematchKey(newState.id))
                defaults.removeObject(forKey: turnKey(newState, playerID))
            }
            if history == .newerMoveSeen { defaults.set(newState.seq + 1, forKey: seqKey(newState.id)) }
            if history == .rematchSeen { defaults.set("next", forKey: rematchKey(newState.id)) }
            show(newState)
        } else {
            table = nil
            errorMessage = nil
        }
    }
}
#endif
