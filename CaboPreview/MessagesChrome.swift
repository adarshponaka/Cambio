import SwiftUI
import Messages

/// The area Messages gives the extension, in points.
///
/// Measured on an iPhone 14 Pro from the extension's "Cambio: layout" debug log: expanded is 393x725 with a 34pt
/// home-indicator inset (the sheet starts 10pt below the status bar under a 58pt header); compact is 393x311
/// with a 78pt bottom inset, so 233pt of usable height. Other phones' compact heights are estimates.
struct ChromeMetrics {
    /// Expanded sheet top, below the safe-area top.
    var sheetGap: CGFloat = 10
    /// Grabber plus the app icon / close button row above the extension's view.
    var sheetHeader: CGFloat = 58
    /// Usable height in compact mode.
    var compactContent: CGFloat
    /// Compact mode's bottom inset beyond the home indicator.
    var compactExtraInset: CGFloat = 44

    static func forScreen(height: CGFloat) -> ChromeMetrics {
        switch height {
        case ..<700: return ChromeMetrics(compactContent: 216, compactExtraInset: 44) // iPhone SE / 8 (estimate)
        case ..<900: return ChromeMetrics(compactContent: 233)                         // iPhone 14 / 14 Pro (measured)
        default: return ChromeMetrics(compactContent: 243)                             // Plus / Pro Max (estimate)
        }
    }
}

/// A mock Messages screen with `content` placed exactly where Messages puts the extension.
struct MessagesChrome<Content: View>: View {
    let style: MSMessagesAppPresentationStyle
    var onMenu: (() -> Void)?
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { geo in
            let screenHeight = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let metrics = ChromeMetrics.forScreen(height: screenHeight)
            ZStack(alignment: .top) {
                MockTranscript(onBack: onMenu)
                if style == .compact {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        MockComposeBar()
                        MockAppStrip()
                        content()
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                Color.clear.frame(height: metrics.compactExtraInset)
                            }
                            .frame(height: metrics.compactContent + metrics.compactExtraInset)
                    }
                } else {
                    Color.black.opacity(0.3).ignoresSafeArea()
                    VStack(spacing: 0) {
                        MockSheetHeader(onMenu: onMenu)
                            .frame(height: metrics.sheetHeader)
                        content()
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white)
                            .ignoresSafeArea(edges: .bottom)
                    )
                    .padding(.top, metrics.sheetGap)
                }
            }
        }
    }
}

private let messagesGray = Color(red: 0.91, green: 0.91, blue: 0.93)

private struct MockTranscript: View {
    @EnvironmentObject var game: GameController
    var onBack: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: { onBack?() }) {
                    Image(systemName: "chevron.left").font(.title3.weight(.semibold))
                }
                Spacer()
                VStack(spacing: 2) {
                    Circle().fill(Color.gray).frame(width: 40, height: 40)
                        .overlay(Text("JA").font(.headline).foregroundColor(.white))
                    Text("James").font(.caption)
                }
                Spacer()
                Image(systemName: "video").font(.title3)
            }
            .foregroundColor(.blue)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .background(Color(white: 0.97))

            VStack(alignment: .trailing, spacing: 10) {
                HStack {
                    Text("you in for cabo?")
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 16).fill(messagesGray))
                    Spacer()
                }
                // The live bubble, as this player sees it, in their theme (like RootView draws it in Messages).
                BubbleView(state: game.state, viewerID: game.playerID)
                    .environment(\.palette, .midnightTable)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .foregroundColor(.black)
            .padding(16)
            Spacer()
        }
        .background(Color.white.ignoresSafeArea())
    }
}

private struct MockComposeBar: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "camera.fill").foregroundColor(.gray)
            Image(systemName: "app.badge").foregroundColor(.blue)
            Capsule().stroke(Color.gray.opacity(0.4))
                .frame(height: 34)
                .overlay(Text("iMessage").foregroundColor(.gray.opacity(0.7)).padding(.leading, 12), alignment: .leading)
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .background(Color.white)
    }
}

private struct MockAppStrip: View {
    var body: some View {
        HStack(spacing: 14) {
            ForEach(0..<7, id: \.self) { index in
                Circle()
                    .fill(index == 6 ? Color(red: 0.03, green: 0.3, blue: 0.16) : Color.gray.opacity(0.35))
                    .frame(width: 38, height: 38)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(Color(white: 0.84))
    }
}

private struct MockSheetHeader: View {
    var onMenu: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Color.gray.opacity(0.4)).frame(width: 36, height: 5).padding(.top, 6)
            HStack {
                Button(action: { onMenu?() }) {
                    Circle()
                        .fill(Color(red: 0.03, green: 0.3, blue: 0.16))
                        .frame(width: 30, height: 30)
                        .overlay(Text("C").font(.caption.weight(.heavy)).foregroundColor(.white))
                }
                Spacer()
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.gray)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.gray.opacity(0.15)))
            }
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity)
        }
    }
}
