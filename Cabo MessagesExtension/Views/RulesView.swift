import SwiftUI

/// The "?" sheet: the rules in a minute.
struct RulesView: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("How to play")
                            .font(Theme.font(.title2, .bold))
                            .foregroundColor(palette.text)
                        Spacer()
                        Button("Done") { game.showsRules = false }
                            .font(Theme.font(.body, .semibold))
                            .foregroundColor(palette.accent)
                    }
                    .padding(.bottom, 4)

                    section("target", "Goal", "Have the lowest total when the game ends. A = 1, 2–10 are face value, J = 11, Q = 12 and black Kings 13. Red Kings are worth −1, and the two Jokers 0.")
                    section("eye", "Your cards", "You get 4 cards face down. At the start you see your bottom two once, so memorize them. After that you only learn cards through powers.")
                    section("arrow.triangle.2.circlepath", "Your turn", "Draw from the deck, then swap it with one of your cards, discard it, or use its power. Or take the top discard and swap it in. Or call Cambio instead of drawing.")
                    section("sparkles", "Powers (deck cards only)", "7 or 8: peek at one of your cards.\n9 or 10: spy on someone else's card.\nJ or Q: swap any two cards without looking.\nBlack K: look at someone else's card, then swap it for one of yours if you want it.")
                    section("square.stack.3d.down.right", "Stacking", "Before or after your draw, tap any face-down card you think matches the top discard's rank. Your own card: it's gone. Someone else's: it's gone and you give them one of yours. Wrong: you get a penalty card and can't stack again this turn.")
                    section("bell", "Cambio", "Think you're lowest? Call Cambio instead of drawing. Everyone else gets one more turn. If anyone ends up lower than you, you get 10 extra points. A tie is fine.")
                    section("flag.checkered", "Game over", "When someone runs out of cards, the deck runs out, or the Cambio round ends. All cards flip up and the lowest total wins. Ties share the win.")
                }
                .padding(20)
            }
        }
    }

    private func section(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(palette.accent)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.accent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Theme.font(.headline, .semibold))
                    .foregroundColor(palette.text)
                Text(text)
                    .font(Theme.font(.subheadline))
                    .foregroundColor(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(cornerRadius: 16)
    }
}

/// The small round "?" button that opens the rules.
struct RulesButton: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette

    var body: some View {
        Button { game.showsRules = true } label: {
            Image(systemName: "questionmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(palette.secondaryText)
                .frame(width: 30, height: 30)
                .background(Circle().fill(palette.secondaryFill))
        }
        .accessibilityLabel("Rules")
    }
}
