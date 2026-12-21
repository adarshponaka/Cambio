import UIKit
import Messages
import SwiftUI
import CaboEngine

final class MessagesViewController: MSMessagesAppViewController {
    private let game = GameController()

    override func viewDidLoad() {
        super.viewDidLoad()

        game.onRequestStyle = { [weak self] style in
            guard let self = self, self.presentationStyle != style else { return }
            self.requestPresentationStyle(style)
        }
        game.onSend = { [weak self] message, state in
            self?.send(message, state: state)
        }

        let hosting = UIHostingController(rootView: RootView().environmentObject(game))
        hosting.view.backgroundColor = UIColor(red: 0.03, green: 0.22, blue: 0.12, alpha: 1) // felt, avoids white flashes
        addChild(hosting)
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        hosting.didMove(toParent: self)
    }

    #if DEBUG
    /// Logs the exact area Messages gives the extension, so the preview app's mock chrome can match it.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard presentationStyle != .transcript else { return }
        let style = presentationStyle == .compact ? "compact" : "expanded"
        NSLog(
            "Cambio: layout %@ size=%@ safe=%@ window=%@",
            style,
            NSCoder.string(for: view.bounds.size),
            NSCoder.string(for: view.safeAreaInsets),
            NSCoder.string(for: view.window?.bounds ?? .zero)
        )
    }
    #endif

    // MARK: - Conversation handling

    override func willBecomeActive(with conversation: MSConversation) {
        game.activate(conversation: conversation, style: presentationStyle)
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        game.select(message, conversation: conversation)
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        game.receive(message)
    }

    /// Only happens with the insert fallback: the player sent or deleted the message we put in the text field.
    override func didStartSending(_ message: MSMessage, conversation: MSConversation) {
        game.sendStarted(message)
    }

    override func didCancelSending(_ message: MSMessage, conversation: MSConversation) {
        game.sendCancelled(message)
    }

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        game.presentationStyle = presentationStyle
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        game.presentationStyle = presentationStyle
    }

    /// Size of the live bubble in the conversation.
    override func contentSizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: min(size.width, BubbleView.size.width), height: BubbleView.size.height)
    }

    // MARK: - Sending

    private func send(_ message: MSMessage, state: GameState) {
        guard let conversation = activeConversation else { return }

        // Live bubble, drawn per person ("Your turn!" / "Waiting for Sam"). The template is the fallback for
        // places that can't run the extension, like notifications.
        let fallback = MSMessageTemplateLayout()
        fallback.image = BubbleView.image(for: state)
        fallback.caption = "Cambio"
        fallback.subcaption = state.subcaption
        message.layout = MSMessageLiveLayout(alternateLayout: fallback)

        conversation.send(message) { error in
            guard let error = error else { return }
            NSLog("Cambio: send failed (%@), inserting into the input field instead", error.localizedDescription)
            DispatchQueue.main.async {
                conversation.insert(message, completionHandler: nil)
            }
        }
        requestPresentationStyle(.compact)
    }
}
