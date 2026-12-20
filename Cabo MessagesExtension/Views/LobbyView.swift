import SwiftUI
import CaboEngine

/// New-game form and the pre-game lobby.
struct LobbyView: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Wordmark(size: 26)
                    .padding(.top, 12)

                if game.showsNewGameForm || game.state == nil {
                    newGameForm
                } else if let state = game.state {
                    lobby(state)
                }

                if let error = game.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundColor(palette.failure)
                }
            }
            .padding(20)
            .frame(maxWidth: 360)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .topTrailing) {
            RulesButton().padding(.trailing, 10).padding(.top, 4)
        }
    }

    private var nicknameField: some View {
        TextField("", text: $game.nickname, prompt: Text("Your nickname").foregroundColor(palette.secondaryText))
            .textInputAutocapitalization(.words)
            .disableAutocorrection(true)
            .submitLabel(.done)
            .font(Theme.font(.body))
            .foregroundColor(palette.text)
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .surface(cornerRadius: 14)
    }

    private var hasNickname: Bool {
        GameState.cleanName(game.nickname) != nil
    }

    private func heading(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(Theme.font(.title2, .bold))
                .foregroundColor(palette.text)
            Text(subtitle)
                .font(Theme.font(.subheadline))
                .foregroundColor(palette.secondaryText)
                .multilineTextAlignment(.center)
        }
    }

    private var newGameForm: some View {
        VStack(spacing: 14) {
            heading("New game", "Pick a nickname, then invite 1–3 friends from this chat.")
            nicknameField
            Button("Create game") { game.createGame() }
                .buttonStyle(AppButtonStyle(primary: true, fullWidth: true))
                .disabled(!hasNickname)
            if game.state != nil {
                Button("Back to current game") { game.closeNewGameForm() }
                    .font(Theme.font(.subheadline, .medium))
                    .foregroundColor(palette.accent)
            }
        }
    }

    private func lobby(_ state: GameState) -> some View {
        let isMember = state.index(of: game.playerID) != nil
        let isFull = state.players.count >= GameState.maxPlayers
        let canStart = state.players.count >= GameState.minPlayers
        return VStack(spacing: 14) {
            heading("Lobby", "\(state.players.count) of \(GameState.maxPlayers) players")

            VStack(spacing: 0) {
                ForEach(Array(state.players.enumerated()), id: \.offset) { index, player in
                    HStack(spacing: 12) {
                        Text(String(player.name.prefix(1)).uppercased())
                            .font(Theme.font(.subheadline, .semibold))
                            .foregroundColor(palette.accent)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(palette.accent.opacity(0.14)))
                        Text(player.name)
                            .font(Theme.font(.body, .medium))
                            .foregroundColor(palette.text)
                        Spacer()
                        if player.id == state.host { tag("Host") }
                        if player.id == game.playerID { tag("You") }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    if index < state.players.count - 1 {
                        Divider().padding(.leading, 58)
                    }
                }
            }
            .surface(cornerRadius: 16)

            if !isMember {
                if isFull {
                    Text("This game is full.")
                        .font(Theme.font(.subheadline))
                        .foregroundColor(palette.secondaryText)
                } else {
                    nicknameField
                    Button("Join game") { game.joinGame() }
                        .buttonStyle(AppButtonStyle(primary: true, fullWidth: true))
                        .disabled(!hasNickname)
                }
                if game.canClaimSeat {
                    SeatPicker(state: state)
                }
            } else if game.isHost {
                Button("Start game") { game.startGame() }
                    .buttonStyle(AppButtonStyle(primary: true, fullWidth: true))
                    .disabled(!canStart)
                if !canStart {
                    Text("Waiting for at least one more player…")
                        .font(Theme.font(.subheadline))
                        .foregroundColor(palette.secondaryText)
                }
            } else {
                Text("Waiting for the host to start…")
                    .font(Theme.font(.subheadline))
                    .foregroundColor(palette.secondaryText)
            }
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(.caption, .medium))
            .foregroundColor(palette.secondaryText)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.secondaryFill))
    }
}
