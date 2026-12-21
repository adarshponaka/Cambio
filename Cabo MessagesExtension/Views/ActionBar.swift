import SwiftUI
import CaboEngine

/// The instruction line and one row of action tiles for the current step.
struct ActionBar: View {
    @EnvironmentObject var game: GameController
    @Environment(\.palette) private var palette
    let table: TableModel

    var body: some View {
        VStack(spacing: 8) {
            // Crossfades when the instruction changes instead of snapping.
            Text(table.instruction)
                .font(Theme.font(.headline, .semibold))
                .foregroundColor(table.isMyTurn ? palette.text : palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .id(table.instruction)
                .transition(.opacity)
                .frame(maxWidth: .infinity)

            if let error = game.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundColor(palette.failure)
                    .multilineTextAlignment(.center)
            }

            let tiles = self.tiles
            if !tiles.isEmpty && table.step != .openingPeek {
                HStack(spacing: 8) {
                    ForEach(tiles) { tile in
                        Button(action: tile.perform) {
                            Label(tile.title, systemImage: tile.icon)
                        }
                        .buttonStyle(ActionTileStyle(primary: tile.isPrimary))
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private struct Tile: Identifiable {
        let id: String
        let title: String
        let icon: String
        let isPrimary: Bool
        let perform: () -> Void
    }

    private var tiles: [Tile] {
        var list = table.buttons.map { button in
            Tile(
                id: button.action.rawValue,
                title: button.title,
                icon: icon(for: button.action),
                isPrimary: button.isPrimary,
                perform: { game.perform(button.action) }
            )
        }
        if table.step == .finished {
            if !game.showsResults {
                list.append(Tile(id: "results", title: "Results", icon: "list.number", isPrimary: false) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { game.showsResults = true }
                })
            }
            if table.myIndex != nil {
                list.append(Tile(id: "rematch", title: "Rematch", icon: "arrow.clockwise", isPrimary: true) { game.rematch() })
            }
        }
        return list
    }

    private func icon(for action: TableAction) -> String {
        switch action {
        case .gotIt: return "checkmark"
        case .drawFromDeck: return "rectangle.stack.fill"
        case .takeDiscard: return "tray.and.arrow.down.fill"
        case .callCabo: return "bell.fill"
        case .startStacking: return "square.stack.3d.down.right.fill"
        case .doneStacking: return "checkmark"
        case .discardHeld: return "trash.fill"
        case .usePower: return table.heldPower == .swap ? "arrow.left.arrow.right" : "eye.fill"
        case .putBack: return "arrow.uturn.backward"
        case .back: return "chevron.backward"
        case .doneRevealing: return "eye.slash.fill"
        case .endTurn: return "checkmark.circle.fill"
        case .dontSwap: return "xmark"
        }
    }
}
