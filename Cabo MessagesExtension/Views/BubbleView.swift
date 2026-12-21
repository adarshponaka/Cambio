import SwiftUI
import UIKit
import CaboEngine

/// The message bubble. Messages draws it live on each phone, so it can say "Your turn!" to the right person and
/// "Waiting for Sam" to everyone else. The same view, rendered neutrally, is the fallback image.
struct BubbleView: View {
    static let size = CGSize(width: 300, height: 150)

    @Environment(\.palette) private var palette
    let state: GameState?
    /// The player looking at the bubble, or nil for the neutral fallback image.
    let viewerID: String?

    var body: some View {
        let headline = state?.bubbleHeadline(for: viewerID) ?? "New game"
        let isYourTurn = state.map { $0.phase == .playing && $0.currentPlayer?.id == viewerID && viewerID != nil } ?? false
        ZStack {
            BubbleBackground()
            HStack(spacing: 18) {
                BubbleFan()
                VStack(alignment: .leading, spacing: 5) {
                    Text("Cambio")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(palette.secondaryText)
                    Text(headline)
                        .font(.system(size: 20, weight: .bold))
                        .tracking(-0.3)
                        .foregroundColor(isYourTurn ? palette.accent : palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let detail = state?.bubbleDetail {
                        Text(detail)
                            .font(.system(size: 12))
                            .foregroundColor(palette.secondaryText)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
        }
        .frame(width: BubbleView.size.width, height: BubbleView.size.height)
        .accessibilityElement(children: .combine)
    }

    /// The neutral bubble as an image, for places that can't draw it live.
    @MainActor
    static func image(for state: GameState) -> UIImage? {
        let renderer = ImageRenderer(content: BubbleView(state: state, viewerID: nil).environment(\.palette, .midnightTable))
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// Three fanned card backs.
private struct BubbleFan: View {
    var body: some View {
        ZStack {
            ForEach([-14.0, 0.0, 14.0], id: \.self) { angle in
                CardView(face: .down, width: 46)
                    .rotationEffect(.degrees(angle), anchor: .bottom)
            }
        }
        .frame(width: 84, height: 80)
    }
}
