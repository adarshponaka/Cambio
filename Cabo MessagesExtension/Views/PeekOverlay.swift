import SwiftUI
import CaboEngine

/// "Memorize your bottom two cards": your first four slots, with only the bottom row face up, then Got it.
struct PeekOverlay: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette
    let table: TableModel
    @State private var revealed = false

    var body: some View {
        ZStack {
            Color.black.opacity(palette.isDark ? 0.55 : 0.25).ignoresSafeArea()
            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    Text("Memorize your bottom two cards")
                        .font(Theme.font(.title3, .bold))
                        .foregroundColor(palette.text)
                        .multilineTextAlignment(.center)
                    Text("You won't see them again.")
                        .font(Theme.font(.subheadline))
                        .foregroundColor(palette.secondaryText)
                }

                HStack(spacing: 14) {
                    ForEach(0..<2, id: \.self) { column in
                        VStack(spacing: 14) {
                            ForEach(0..<2, id: \.self) { row in
                                let slot = HandLayout.slot(column: column, row: row)
                                // Start face down, then flip the bottom row up so the reveal feels deliberate.
                                CardView(face: revealed ? table.openingPeekFace(slot: slot) : .down, width: 84, flipDelay: Double(column) * 0.12)
                            }
                        }
                    }
                }

                Button("Got it") { game.perform(.gotIt) }
                    .buttonStyle(AppButtonStyle(primary: true))
                    .frame(maxWidth: 220)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(palette.overlaySurface)
                    .shadow(color: .black.opacity(palette.isDark ? 0.5 : 0.15), radius: 30, y: 12)
            )
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(palette.surfaceStroke, lineWidth: 1))
            .padding(24)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { revealed = true }
        }
    }
}
