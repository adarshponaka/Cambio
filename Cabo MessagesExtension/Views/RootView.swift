import SwiftUI
import CaboEngine

/// Picks the screen for the current presentation style and game phase, in the Midnight Table look.
struct RootView: View {
    @EnvironmentObject var game: GameController

    var body: some View {
        ZStack {
            AppBackground()
            content
        }
        .environment(\.palette, .midnightTable)
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $game.showsRules) {
            RulesView()
                .environmentObject(game)
                .environment(\.palette, .midnightTable)
                .environment(\.colorScheme, .dark)
        }
    }

    @ViewBuilder private var content: some View {
        if game.isTranscript {
            // The live bubble in the conversation, drawn for whoever is looking at it. A live bubble gets the
            // touches itself, so tapping it has to ask Messages to open the game.
            BubbleView(state: game.state, viewerID: game.playerID)
                .contentShape(Rectangle())
                .onTapGesture { game.expand() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens the game")
        } else if game.isCompact {
            CompactView()
        } else if game.showsNewGameForm || game.state == nil || game.state?.phase == .lobby {
            LobbyView()
        } else {
            TableView()
        }
    }
}
