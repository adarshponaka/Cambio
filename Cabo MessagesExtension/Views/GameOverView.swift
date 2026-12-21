import SwiftUI
import CaboEngine

/// Shown over the table once every card is revealed: who won, the ranking (rows slide in, scores count up),
/// and Rematch.
struct GameOverView: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette
    let table: TableModel
    @State private var appeared = false

    var body: some View {
        let s = table.displayState
        let scores = s.scores()
        let iWon = table.myIndex.map { s.winners.contains($0) } ?? false
        VStack(spacing: 16) {
            Image(systemName: iWon ? "trophy.fill" : "flag.checkered")
                .font(.system(size: 30, weight: .semibold))
                .foregroundColor(iWon ? palette.accent : palette.secondaryText)
                .frame(width: 64, height: 64)
                .background(Circle().fill((iWon ? palette.accent : palette.secondaryText).opacity(0.14)))
                .scaleEffect(appeared ? 1 : 0.5)
            VStack(spacing: 4) {
                Text(s.resultHeadline(for: table.playerID))
                    .font(Theme.font(.title2, .bold))
                    .foregroundColor(palette.text)
                Text(s.endReasonText)
                    .font(Theme.font(.subheadline))
                    .foregroundColor(palette.secondaryText)
                if let penalty = s.penaltyText(for: table.playerID) {
                    Text(penalty)
                        .font(Theme.font(.subheadline, .semibold))
                        .foregroundColor(palette.failure)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(spacing: 6) {
                ForEach(Array(scores.enumerated()), id: \.offset) { index, score in
                    ScoreRow(
                        place: score.place,
                        name: s.name(score.player),
                        total: appeared ? score.total : 0,
                        cards: score.cards,
                        penalty: score.penalty,
                        isWinner: score.isWinner,
                        isMe: score.player == table.myIndex,
                        calledCabo: s.cabo == score.player
                    )
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 14)
                    .animation(.spring(response: 0.5, dampingFraction: 0.85).delay(0.15 + Double(index) * 0.08), value: appeared)
                }
            }

            HStack(spacing: 10) {
                Button("View table") {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { game.showsResults = false }
                }
                .buttonStyle(AppButtonStyle())
                if table.myIndex != nil {
                    Button("Rematch") { game.rematch() }
                        .buttonStyle(AppButtonStyle(primary: true))
                }
            }
        }
        .padding(22)
        .frame(maxWidth: 340)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(palette.overlaySurface)
                .shadow(color: .black.opacity(palette.isDark ? 0.5 : 0.15), radius: 30, y: 12)
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(palette.surfaceStroke, lineWidth: 1))
        .padding(20)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.75)) { appeared = true }
        }
    }
}

private struct ScoreRow: View {
    @Environment(\.palette) private var palette
    let place: Int
    let name: String
    let total: Int
    let cards: Int
    let penalty: Int
    let isWinner: Bool
    let isMe: Bool
    let calledCabo: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(ordinal(place))
                .font(Theme.font(.subheadline, .semibold))
                .monospacedDigit()
                .foregroundColor(isWinner ? palette.accent : palette.secondaryText)
                .frame(width: 34, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 10) {
                    Text(isMe ? "\(name) (you)" : name)
                        .font(Theme.font(.body, isMe ? .semibold : .regular))
                        .foregroundColor(palette.text)
                        .lineLimit(1)
                    if calledCabo && penalty == 0 { CaboBadge() }
                }
                if penalty > 0 {
                    // The caller wasn't lowest: show where the extra points came from. The badge moves down here
                    // so the name keeps the whole first line.
                    HStack(spacing: 6) {
                        if calledCabo { CaboBadge() }
                        Text("\(Points.text(cards)) + \(penalty) penalty")
                            .font(Theme.font(.caption, .semibold))
                            .foregroundColor(palette.failure)
                            .lineLimit(1)
                            .accessibilityLabel("\(Points.text(cards)) plus a \(penalty) point penalty")
                    }
                }
            }
            Spacer(minLength: 8)
            CountingNumber(value: Double(total))
                .font(Theme.font(.title3, .semibold))
                .foregroundColor(palette.text)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isWinner ? palette.accent.opacity(0.12) : palette.secondaryFill)
        )
        .accessibilityElement(children: .combine)
    }
}

/// A number that counts up to its value when it changes.
private struct CountingNumber: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Points.text(Int(value.rounded()))).monospacedDigit()
    }
}

/// "1st", "2nd", ...
func ordinal(_ place: Int) -> String {
    switch place {
    case 1: return "1st"
    case 2: return "2nd"
    case 3: return "3rd"
    default: return "\(place)th"
    }
}
