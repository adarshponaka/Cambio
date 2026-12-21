# Cambio for iMessage

Cambio, a turn-based card game for 2–4 players in an iMessage conversation, iPhone only. On the App Store it's "Cambio Cards".

The game was first called Cabo, and the code still is: folders, targets, schemes, types and the bundle ID (`com.adarshponaka.Cabo`) keep that name. Only what players see says Cambio. Renaming the internals would change nothing anyone sees and would break games already in progress. See `CABO_PLAN.md` for the rules and the build plan.

Toolchain: Xcode 14.2 / Swift 5.7, iOS 16.2 deployment target. The project doesn't use synchronized folders, so new source files have to be added to their targets in `project.pbxproj`.

## Layout

- `CaboEngine/`: all game rules (`Engine`) and the per-player table logic (`TableModel`: what you can see, tap and press at each step), as a Swift package with no UI. Run its tests with `swift test` from that folder.
- `Cabo MessagesExtension/`: the iMessage extension. `GameController` handles messages, the saved turn in progress and stale bubbles; `Views/` is SwiftUI.
- `CaboPreview/`: a debug-only app that shows the real extension screens inside a mock of Messages, sized like the real compact and expanded views. Pick a scenario, or play pass-and-play on one phone.
- `docs/`: the support page and privacy policy, published with GitHub Pages at https://adarshponaka.github.io/Cambio/.
- `AppStore/listing.md`: the App Store listing text, field by field.

## Tools

- `scripts/preview.sh ["iPhone SE (3rd generation)"] [all|ids] [xxxLarge|accessibility2|…]`: screenshots every scenario on that simulator (optionally at a larger text size) and reports any screen that needs scrolling. Scenarios live in `CaboPreview/Scenarios.swift`.
- `scripts/filmstrip.sh ["iPhone 14 Pro"] ids [seconds between frames]`: plays each scenario's last step and saves a contact sheet of frames, to review animations frame by frame.
- `scripts/store-shots.sh`: renders the six App Store screenshots at 1290×2796 on the iPhone 14 Pro Max simulator into `AppStore/screenshots/`. Captions are in `StoreShot.all` in `CaboPreview/CaboPreviewApp.swift`.
- `scripts/make-icons.sh`: renders the app icon and writes every size into both icon sets.
- Autoplay: `xcrun simctl launch --console-pty <simulator> com.adarshponaka.CaboPreview -autoplay 4 -games 5` plays whole games through the real controller with random moves, reopening mid-turn to check the turn in progress is restored.

## How it behaves

- Every step of a turn is final. The turn in progress is saved after each step, so closing Cambio can't undo a draw or a wrong stack.
- Opening an older bubble (or a game replaced by a rematch) shows it read-only with "Open the latest Cambio bubble".
- The bubble is drawn live on each phone: "Your turn!" for the right person, "Waiting for Sam" for everyone else.

## Testing in the simulator

- The simulator's Messages app hands out new participant IDs every so often, so a side can stop matching the seat it joined with. Debug builds running in the simulator then show "Which player are you?" so you can take your seat back. Real phones keep a stable ID and never show this.
- The simulator's transcript sometimes shows a move's summary line twice. Cambio sends one message per move (no send failures are logged), so this looks like the simulator's two-sided chat; check on real phones.
- Animations run slower and less smoothly on the simulator than on a phone. Judge smoothness on a real iPhone.

## TestFlight builds

[.github/workflows/testflight.yml](.github/workflows/testflight.yml) builds Cambio with the newest Xcode on GitHub's Macs and uploads it to TestFlight. It runs when a push to main changes the app, or by hand from the repo's Actions tab ("Run workflow", or `gh workflow run TestFlight`). This is how builds reach a phone while this Mac is on Xcode 14.2, which can't install on current iPhones or use Xcode Cloud.

- It signs with an App Store Connect API key (Admin access) stored as the `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` repository secrets. Signing is fully automatic: Apple manages the distribution certificate, and the build creates the provisioning profiles it needs.
- At least one device must be registered on the team, or Apple refuses to create the development profile the archive step signs with.
- The build number is the workflow's run number, so every upload is new. Upload settings are in [scripts/ExportOptions.plist](scripts/ExportOptions.plist).

## Known limitations

- The whole game state, including hidden cards, travels inside the message URL. A determined player could decode it and see cards they shouldn't. GamePigeon has the same issue.
- If two people join a lobby at the same moment, one join can overwrite the other. The host can invite them again.
