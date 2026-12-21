import SwiftUI
import CaboEngine

/// Keyboard-height view: the game's status from your seat, and one clear button, over a glow of felt.
struct CompactView: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette

    var body: some View {
        let status = game.state?.bubbleHeadline(for: game.playerID) ?? "Play Cambio with this chat"
        let detail = game.state?.bubbleDetail
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                Wordmark(size: 22)
                VStack(spacing: 3) {
                    Text(status)
                        .font(Theme.font(.title3, .semibold))
                        .foregroundColor(game.isMyTurn ? palette.accent : palette.text)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    if let detail = detail, game.state?.phase != .lobby {
                        Text(detail)
                            .font(Theme.font(.footnote))
                            .foregroundColor(palette.secondaryText)
                            .multilineTextAlignment(.center)
                            .lineLimit(1)
                    }
                }
            }

            if game.state == nil {
                Button("New game") { game.openNewGameForm() }
                    .buttonStyle(AppButtonStyle(primary: true))
                    .frame(maxWidth: 240)
            } else {
                HStack(spacing: 10) {
                    Button("New game") { game.openNewGameForm() }
                        .buttonStyle(AppButtonStyle())
                    Button(game.isMyTurn ? "Play" : "Open") { game.expand() }
                        .buttonStyle(AppButtonStyle(primary: true))
                }
                .frame(maxWidth: 300)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            // A pool of felt light under the wordmark that fades out fully, so there's no visible edge.
            RadialGradient(colors: [palette.feltLight.opacity(0.5), palette.feltMid.opacity(0.2), .clear], center: .center, startRadius: 0, endRadius: 130)
                .frame(width: 260, height: 260)
                .scaleEffect(x: 1.6, y: 1)
                .allowsHitTesting(false)
        )
    }
}
