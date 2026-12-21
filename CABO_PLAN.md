> Players now see this game as **Cambio** (on the App Store, "Cambio Cards"). This plan predates the rename; the code keeps the Cabo name internally. See README.md.
>
> **Rules changed since this plan (game format v2):** the deck has 54 cards (two Jokers, worth 0); red Kings are worth −1; black Kings have a look-and-swap power (look at another player's card, then swap it for one of yours or don't); and whoever calls Cambio gets +10 if anyone finishes strictly lower. Builds that only know v1 are told to update when they open a v2 game. The card values and powers below are the original rules.

# Cabo for iMessage — Build Plan

A GamePigeon-style iMessage game of Cabo for 2–4 players in a group chat. Turns are taken asynchronously: each turn is one message bubble that updates in place.

This file has two parts:
- **Part A** is for the human: setting up the Xcode project.
- **Part B** is for the coding agent: the spec, architecture and milestones.

---

## Part A — Xcode setup (human, about 10 minutes)

1. **Create the project.** In Xcode, go to File → New → Project → iOS → **iMessage App** → Next.
   - Product Name: `Cabo`
   - Team: your Apple ID. A free personal team is enough for the simulator and your own phone.
   - Language: Swift
   - Leave tests unchecked. The engine gets its own tests (see below).
2. **Check the targets.** You should see a container app target `Cabo` and an extension target `Cabo MessagesExtension`. The extension holds `MessagesViewController.swift`, `MainInterface.storyboard` and `Assets.xcassets`.
3. **Set the deployment target.** Select the project → target `Cabo MessagesExtension` → General → Minimum Deployments → **iOS 17.0**. Do the same for the `Cabo` target.
4. **Check that folders sync.** Xcode 16 and later create *synchronized folders*: new files added to the `Cabo MessagesExtension` folder on disk join the target automatically. The folder icon in the navigator should be blue, not yellow. If it's yellow (an older Xcode), files the agent adds have to be dragged into the target by hand.
5. **Run it once.** Choose the scheme `Cabo MessagesExtension` and an iPhone simulator, then press Run. Xcode asks which app to launch, so pick **Messages**. The simulator's Messages app has a test conversation where you can switch between two participants. Use it to test both sides of a game.
6. **Hand off to the agent.** Put this file in the project root as `CABO_PLAN.md`. Open Claude Code in that folder and say: *"Read CABO_PLAN.md and do Milestone 1."* Go one milestone at a time, and test in the simulator between milestones.
7. **One manual step, in Milestone 1.** After the agent creates the local Swift package `CaboEngine`, go to File → Add Package Dependencies → **Add Local…** → choose the `CaboEngine` folder → add the `CaboEngine` library to the **Cabo MessagesExtension** target.

Publishing to the App Store later needs the paid Apple Developer Program. Testing on the simulator or your own phone doesn't.

---

## Part B — Spec for the coding agent

### B1. Ground rules for the agent
- Don't edit `project.pbxproj` by hand unless the human asks you to. Rely on synchronized folders. If a file isn't being compiled, tell the human.
- Put all game rules in the `CaboEngine` Swift package: pure Swift with Foundation only, no UIKit or Messages. Test it with `swift test` (run from the `CaboEngine` folder).
- Check the app builds with:
  `xcodebuild -scheme "Cabo MessagesExtension" -destination 'platform=iOS Simulator,name=iPhone 16' build`
  If that simulator isn't installed, pick one from `xcrun simctl list devices available`.
- Use SwiftUI for all UI, hosted in `MessagesViewController` through `UIHostingController`. Use `@Observable` (iOS 17).
- Stop after each milestone and summarize what to test in the simulator.

### B2. Game rules (based on treyhunner.com/2015/06/cabo-card-game, plus our house stacking rule, adapted for turn-by-turn play)
- **Deck:** standard 52 cards. Each player is dealt 4 face-down cards in a 2×2 grid. Then one card is flipped face up to start the discard pile.
- **Card values:** A = 1, 2–10 = face value, J = 11, Q = 12, **K♦ = 0**, other kings = 13. Empty slots count 0. **Lowest total wins.**
- **Opening peek:** each player sees their **bottom two** cards once, when they first open the started game. Then those cards go face down for good. The app never shows them again. Memory is the game.
- **A turn has three parts, in this order.** The whole turn is sent as one message when the player taps **End turn**, or automatically when the game ends.
  1. **Stack (optional):** match cards against the top of the discard pile (see Stacking below).
  2. **Main action (required, exactly one):**
     - **Call Cabo.** Only allowed if nobody has called it yet, and it's *instead of* drawing. Every other player gets one more turn, then the game ends.
     - **Draw from the deck**, then choose one of:
       - **Swap** it with one of your slots. The old card goes face up onto the discard pile.
       - **Discard** it.
       - **Use its power** (only for cards drawn from the deck). The card is discarded afterward.
         - 7/8 **Peek**: look at one of your own cards.
         - 9/10 **Spy**: look at one card belonging to another player.
         - J/Q **Swap**: blind-swap any two cards on the table (any players, including you). Nobody sees them.
         - Kings have no power.
     - **Take the top discard** and **swap** it into one of your slots. The old card goes onto the discard pile. You can't simply discard it again. The UI can offer "Put back" before you commit, because taking from the discard pile reveals nothing new.
  3. **Stack again (optional):** match against the new top of the discard pile. For example, you discard a 9, then stack the other 9s you know about.
- **Stacking (house rule):** only the player whose turn it is can stack, but they can stack **any** card on the table, theirs or anyone else's. They tap a face-down card they claim has the same **rank** as the top discard. They can stack as many cards as they like, one at a time, until they miss.
  - **Correct, and it's your own card:** it goes face up onto the discard pile and that slot becomes empty. Your hand shrinks.
  - **Correct, and it's someone else's card:** it goes onto the discard pile. Then you pick one of *your* cards, unseen, and it moves into their empty slot. Your slot becomes empty, so your hand shrinks and theirs stays the same size.
  - **Wrong:** the card stays where it is, face down. You get a face-down **penalty card** from the deck in a new slot, and **you can't stack any more this turn**. The log reveals the card you guessed wrong on to everyone, because in person it gets flipped over.
- **Penalty cards** are normal cards once dealt. Nobody sees them when they land, but they can be swapped out, peeked at, spied on, blind-swapped or stacked like any other card, and they count toward the final score. If the deck is empty, no penalty card is dealt.
- **Game end (check in this order):**
  1. A player's hand is completely empty → the game ends right away, even mid-turn.
  2. The deck is empty at the end of a turn → the game ends.
  3. Cabo was called and the turn would pass back to the caller → the game ends.
- **At the end:** all cards are revealed, totals are shown and ranked, ties share the win. The Cabo caller gets no bonus or penalty. Leave that as a possible future house-rule toggle.

### B3. Data model (`CaboEngine`)
```swift
struct Card { let id: Int }        // 0...51. rank = id % 13 + 1, suit = id / 13
                                   // computed: value, rankName ("A","2".."10","J","Q","K"),
                                   // suit symbol, isRed, power: Power?  (.peek / .spy / .swap)
struct CardRef: Codable, Hashable { var p: Int; var s: Int }   // player index, slot index
struct Player: Codable { var id: String; var name: String; var hand: [Int?] }  // nil = empty slot
struct LastAction: Codable { var by: Int; var text: String; var refs: [CardRef] }
enum Phase: String, Codable { case lobby, playing, finished }
enum EndReason: String, Codable { case cabo, emptyHand, deckEmpty }

struct GameState: Codable {
  var v = 1; var id: String; var seq: Int      // seq goes up on every sent message
  var phase: Phase; var host: String
  var players: [Player]                         // 2...4, order is fixed once the game starts
  var deck: [Int]; var discard: [Int]           // the top card is .last
  var turn: Int; var cabo: Int?                 // index of whoever called Cabo
  var last: LastAction?; var end: EndReason?
}

enum Source: String, Codable { case deck, discard }
enum MainAction: Codable {
  case callCabo
  case swap(Source, slot: Int)
  case discard
  case peekOwn(slot: Int)
  case spy(CardRef)
  case blindSwap(CardRef, CardRef)
}
struct StackAttempt: Codable { var target: CardRef; var give: Int? }  // give = my slot, required for a correct stack on another player's card

// Engine works step by step on a working copy during a turn:
//   stack(_:by:) -> StackResult (.correct / .wrong(revealed: Int) / .gameOver)
//   perform(_ main:, by:)            // exactly once per turn
//   endTurn(by:)                     // checks end conditions, advances turn, seq += 1
// TurnState (not encoded in the message) tracks: mainDone, stackingLocked (after a miss), log lines.
```
- Engine API: `newLobby(hostID:name:)`, `join(id:name:) throws`, `start()` (shuffle, deal, random first player), the three turn steps above (each one validates everything: right turn, main action used exactly once, stacking not locked, legal power for the drawn card, valid refs, non-empty slots), `scores()`, `rematch(by:)` (same players, new id, dealt right away).
- The turn's log lines are joined into `LastAction.text`, e.g. "Sam stacked a 9 on Jo's card ✓ · drew and discarded 4♣".
- **Slots never move.** Memory depends on positions staying put. Empty slots stay `nil` and penalty cards are appended at the end.
- **Grid layout is column-major.** Column `c` holds slot `2c` on top and `2c+1` on the bottom, so the opening "bottom two" are slots **1 and 3**. Penalty cards add new columns.
- `LastAction.text` is a short, human-readable log line that never leaks hidden cards. Examples: "Sam drew and discarded 5♣", "Jo used a 9 to look at one of Alex's cards", "Alex tried to stack a 7 on Sam's card — it was a 9♥. Penalty card!"
- **Encoding:** JSON → base64url → a single URL query item `s`. Keep it under about 2 KB. Cards are plain ints.
- **Tests must cover:** dealing; every main action; stacking right and wrong on your own and another player's card (including giving a card back); several correct stacks in a row; stacking locked after a miss; stacking before and after the main action; a penalty with an empty deck (skipped); emptying your hand mid-turn; the Cabo final round in 2-, 3- and 4-player games; all three end conditions; rejecting out-of-turn or illegal actions (two main actions, ending a turn without one); and an encode/decode round-trip.

### B4. iMessage plumbing (`MessagesViewController`)
- **Player identity:** `conversation.localParticipantIdentifier.uuidString`. Names come from a nickname the player types when joining. Store the default in `UserDefaults`.
- **Loading:** in `willBecomeActive(with:)` and `didSelect(_:conversation:)`, decode `conversation.selectedMessage?.url`. If there's no game, show "New game". In `didReceive(_:conversation:)`, update the view if it's the same game id with a higher `seq`.
- **Sending:** build `MSMessage(session: selectedMessage?.session ?? MSSession())`, so the bubble updates in place. Set `url` and `summaryText` (the log line), plus an `MSMessageTemplateLayout`:
  - `image`: render a SwiftUI `BubbleView` (felt background, fanned card backs, "CABO") with `ImageRenderer`, scale 3.
  - `caption`: "Cabo".
  - `subcaption`: "Tap to join · 2/4", "Sam's turn", "Sam's turn · Cabo called!" or "Jo wins with 7".

  Send with `conversation.send(message)`. If it returns an error, fall back to `conversation.insert(message)`. After sending, `requestPresentationStyle(.compact)`.
- **Stale bubbles:** store the highest `seq` seen per game id in `UserDefaults`. If the opened bubble is older, show "There's a newer move — open the latest Cabo bubble" and turn off all actions. This stops the game from forking.
- **No do-overs mid-turn:** every step (deck draw, stack attempt, power use) is final the moment it happens. Save the in-progress working state and `TurnState` to `UserDefaults` under `turn.<gameId>.<seq>` after each step, and restore it on reopen. That way a player can't close the app to undo a wrong stack or switch away from a deck card they didn't like.
- **Opening-peek flag:** `peeked.<gameId>` in `UserDefaults`.
- **Known limitations** (note them in the README, don't fix): game state travels inside the message, so a determined user could decode hidden cards (GamePigeon has the same issue). Two people joining a lobby at the same moment can overwrite each other, and the host can re-invite.

### B5. UI and UX (aim for GamePigeon-level polish)
- **Compact mode** (keyboard height): a status line ("Your turn!" / "Waiting for Sam") with one big **Play** button that calls `requestPresentationStyle(.expanded)`. With no game yet, show **New Cabo game**.
- **New game / lobby:** a nickname field and a Create button. The lobby lists the players. Non-members see **Join**. The host sees **Start** once there are at least 2 players. Everyone else sees "Waiting for host…".
- **Table (expanded):**
  - **Top:** opponents in a row. Each shows a name, a mini 2-row card grid, a glowing ring on whoever's turn it is, and a "CABO" badge on the caller. Scroll sideways if it overflows.
  - **Middle:** the deck (back, with a count), the discard pile (top card face up), the drawn card (face up, only visible to you), and the last-move log line. Cards involved in the last move glow yellow.
  - **Bottom:** your hand with large cards, an **instruction line** that always says what to do next, and context buttons.
- **Instruction line and buttons by state:**
  - Your turn, before the main action: "Draw a card, or stack on the 7♥" → [Draw from deck] [Take 7♥] [Call Cabo] [Stack…]
  - Drawn from the deck: "Tap one of your cards to swap" → [Discard] [Use power: Peek/Spy/Swap] (power cards only)
  - Drawn from the discard pile: "Tap one of your cards to swap" → [Put back]
  - Stacking: "Tap any card you think is a 7" → [Done stacking]. Highlight all face-down cards on the table as valid targets.
  - Correct stack: flip the card face up, slide it onto the discard pile, play a success haptic. If it was an opponent's card, show "Pick one of your cards to give to Sam".
  - Wrong stack: flip the card face up for a moment, show "Wrong — it was a 9♥. Penalty card!", deal the penalty card face down into a new slot with an animation, then flip the guessed card back down. Stacking is locked for the rest of the turn.
  - Picking a power target: say exactly what to tap ("Tap one of your cards to peek", "Tap two cards to swap"). Offer [Back] until it's committed. Highlight valid targets and dim invalid ones.
  - Peek/Spy reveal: flip the card face up for you only, then [Done].
  - After the main action: "Stack on the 4♣, or end your turn" → [Stack…] (hidden if locked) [End turn]. **End turn** sends the message.
  - Not your turn: "Waiting for Sam…". All controls are off.
  - Game over: reveal every card with a flip animation, show a ranked score list and the winner, and offer [Rematch].
- **Opening-peek overlay:** "Memorize your bottom two cards" shows the 2 cards face up, then [Got it].
- **Feel:** a 3D flip (`rotation3DEffect`) when cards reveal, spring animations when cards move, light haptics on taps and a success haptic on a correct stack. The ♦K card face shows a small "0" hint.
- **Style:** a green felt gradient background. White cards with red/black suits. Card backs in deep navy with a geometric pattern (no letters, because the flip mirrors them). Large hit targets. Supports Dynamic Type for text and VoiceOver labels on cards ("Your card, slot 2, face down").
- **"?" button:** opens a short rules sheet.

### B6. Suggested files (inside `Cabo MessagesExtension/`, plus the package)
```
CaboEngine/Package.swift
CaboEngine/Sources/CaboEngine/{Card.swift, GameState.swift, Engine.swift, Encoding.swift}
CaboEngine/Tests/CaboEngineTests/EngineTests.swift
Cabo MessagesExtension/MessagesViewController.swift   (replace the template version)
Cabo MessagesExtension/GameController.swift           (@Observable UI state machine, local reveals, sending)
Cabo MessagesExtension/Views/{RootView, CompactView, LobbyView, TableView, HandView,
                              CardView, ActionBar, PeekOverlay, GameOverView, RulesView, BubbleView}.swift
```
Keep `MainInterface.storyboard`. It points at `MessagesViewController`.

### B7. Milestones
1. **Engine:** create the `CaboEngine` package, implement B2–B3, and get all tests green with `swift test`. Then ask the human to add the local package (Part A, step 7).
2. **Plumbing:** `MessagesViewController` plus the encode/send/receive flow, with a bare-bones UI (lobby, plain buttons, a text list of cards). Confirm in the simulator that both participants can create, join, start and pass turns.
3. **Table UI:** card views, layout, instruction line, the action-bar state machine, the opening-peek overlay, last-move highlights.
4. **Polish:** flip and move animations, haptics, bubble image rendering, game-over screen, rematch, rules sheet, accessibility.
5. **Hardening:** stale-bubble guard, mid-turn persistence, 4-player playtest in the simulator, edge cases (penalty with an empty deck, stacking your last card, Cabo with 2 players).
6. **Later — Live mode (don't build yet):** everyone plays at the same time and anyone can stack the moment a card hits the discard pile, first tap wins. iMessage bubbles can't sync in real time, so this needs a real-time backend, such as Game Center real-time matches or Firebase/Supabase, with the iMessage bubble only used to invite people and show the result. Keep the engine's stacking code separate from the turn order so this mode can reuse it.

### B8. Done when
- A 3-player game in the simulator can be played start to finish with no confusion about what to tap next.
- Every rule in B2 is enforced by the engine and covered by a test.
- No screen ever shows a card the player shouldn't see.
