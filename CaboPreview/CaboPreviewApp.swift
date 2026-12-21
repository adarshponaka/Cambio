import SwiftUI
import UIKit
import Messages
import CaboEngine

/// Debug app that shows the real Cambio screens inside a mock of Messages.
///
/// - No arguments: pick a scenario, or play pass-and-play on one phone.
/// - `-scenario <id>`: open one scenario.
/// - `-snapshot all` (or `-snapshot id1,id2`): screenshot each scenario into Documents/snapshots/<device>/,
///   write report.txt (screens that need scrolling, step errors), print it and quit.
/// - `-dynamicType xxxLarge` (any DynamicTypeSize case name): preview at a larger text size.
/// - `-storeShots YES`: render the App Store screenshots into Documents/store/ and quit. Run it on an
///   iPhone 14 Pro Max simulator: its 1290x2796 screen is a size App Store Connect takes for 6.9" iPhones.
@main
struct CaboPreviewApp: App {
    @StateObject private var harness = Harness()

    var body: some Scene {
        WindowGroup {
            HarnessRoot()
                .environmentObject(harness)
                .environmentObject(harness.game)
                .environment(\.dynamicTypeSize, Harness.dynamicType ?? .large)
                .onAppear { harness.startFromLaunchArguments() }
        }
    }
}

final class Harness: ObservableObject {
    struct Handoff: Equatable {
        let state: GameState
        let player: Int
    }

    let game = GameController()
    @Published var isShowingPicker = true
    @Published var handoff: Handoff?
    /// The App Store screenshot on screen, in `-storeShots` mode.
    @Published var storeShot: StoreShot?
    @Published private(set) var isBatch = false
    private var isPassAndPlay = false
    private var started = false
    private var report: [String] = []

    /// Text size from `-dynamicType <name>`.
    static let dynamicType: DynamicTypeSize? = UserDefaults.standard.string(forKey: "dynamicType")
        .flatMap { name in DynamicTypeSize.allCases.first { "\($0)" == name } }

    /// Snapshot folder suffix for the text size in use.
    static var variant: String {
        dynamicType.map { "-\($0)" } ?? ""
    }

    init() {
        // Stand in for Messages: style requests just happen, and a sent message collapses to compact.
        game.onRequestStyle = { [weak self] style in self?.game.presentationStyle = style }
        game.onSend = { [weak self] _, state in self?.didSend(state) }
    }

    // MARK: Scenarios

    func open(_ scenario: Scenario) {
        isPassAndPlay = false
        handoff = nil
        isShowingPicker = false
        // Each scenario is its own game, like real games, so "new game" effects (the deal) play.
        var state = scenario.make()
        state?.id = "preview-\(scenario.id)"
        game.previewShow(state, as: Fixture.id(scenario.viewer), peeked: scenario.peeked, history: scenario.history)
        game.presentationStyle = scenario.style
        scenario.steps.forEach(apply)
    }

    private func apply(_ step: Scenario.Step) {
        switch step {
        case .action(let action): game.perform(action)
        case .tap(let p, let s): game.tap(CardRef(p: p, s: s))
        case .tapDeck: game.tapDeck()
        case .tapDiscard: game.tapDiscard()
        case .hideResults: game.showsResults = false
        case .showRules: game.showsRules = true
        case .reopen:
            if !reopenRestoresTurn() { game.errorMessage = "Reopening lost the turn in progress" }
        }
    }

    /// Closes and reopens the current bubble (as a fresh load would) and checks the turn in progress came back.
    private func reopenRestoresTurn() -> Bool {
        guard var before = game.table else { return true }
        before.hideGuess() // the brief wrong-guess reveal isn't restored, on purpose
        game.previewShow(before.state, as: before.playerID)
        return game.table == before
    }

    func backToPicker() {
        isShowingPicker = true
        handoff = nil
        isPassAndPlay = false
    }

    // MARK: Pass and play

    func startPassAndPlay(players: Int) {
        let state = Fixture.dealt(players: players)
        isPassAndPlay = true
        isShowingPicker = false
        game.presentationStyle = .compact
        handoff = Handoff(state: state, player: state.turn)
    }

    func acceptHandoff() {
        guard let next = handoff else { return }
        game.previewShow(next.state, as: Fixture.id(next.player))
        game.presentationStyle = .expanded
        handoff = nil
    }

    private var lastSent: GameState?

    private func didSend(_ sent: GameState) {
        lastSent = sent
        game.presentationStyle = .compact
        guard isPassAndPlay, let state = try? GameState.decode(url: sent.url()) else { return }
        if state.phase == .playing {
            handoff = Handoff(state: state, player: state.turn)
        }
    }

    // MARK: Launch arguments and snapshots

    func startFromLaunchArguments() {
        guard !started else { return }
        started = true
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "renderIcons") {
            Task { @MainActor in Harness.renderIcons() }
        } else if let list = defaults.string(forKey: "filmstrip") {
            let ids = list == "all" ? Scenario.all.map { $0.id } : list.split(separator: ",").map(String.init)
            runFilmstrips(ids.compactMap { id in Scenario.all.first { $0.id == id } })
        } else if defaults.integer(forKey: "autoplay") > 0 {
            let players = min(4, max(2, defaults.integer(forKey: "autoplay")))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.runAutoplay(players: players, games: max(1, defaults.integer(forKey: "games")))
            }
        } else if defaults.bool(forKey: "storeShots") {
            runStoreShots()
        } else if let list = defaults.string(forKey: "snapshot") {
            let ids = list == "all" ? Scenario.all.map { $0.id } : list.split(separator: ",").map(String.init)
            runBatch(ids.compactMap { id in Scenario.all.first { $0.id == id } })
        } else if let id = defaults.string(forKey: "scenario"), let scenario = Scenario.all.first(where: { $0.id == id }) {
            open(scenario)
        }
    }

    // MARK: App Store screenshots

    private func runStoreShots() {
        isBatch = true
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("store")
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self.captureStoreShots(StoreShot.all, index: 0, folder: folder) }
    }

    private func captureStoreShots(_ shots: [StoreShot], index: Int, folder: URL) {
        guard index < shots.count else {
            print("Store screenshots: \(folder.path)")
            exit(0)
        }
        let shot = shots[index]
        if let scenario = shot.scenario {
            open(scenario)
            shot.steps.forEach(apply)
        } else {
            isShowingPicker = false
        }
        storeShot = shot
        // Long enough for the deal, flips and the game-over panel to settle.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            guard let window = self.keyWindow() else { return }
            // Opaque, because App Store Connect rejects screenshots with an alpha channel.
            let format = UIGraphicsImageRendererFormat()
            format.opaque = true
            format.scale = UIScreen.main.scale
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try? image.pngData()?.write(to: folder.appendingPathComponent("\(index + 1)-\(shot.id).png"))
            self.captureStoreShots(shots, index: index + 1, folder: folder)
        }
    }

    // MARK: App icon

    /// Renders the app icon art at 1024px, square and 4:3 (Messages' shape), without alpha, into
    /// Documents/icons/. scripts/make-icons.sh resizes these into the asset catalogs.
    @MainActor
    static func renderIcons() {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("icons")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, wide) in [("icon-square", false), ("icon-wide", true)] {
            let renderer = ImageRenderer(content: IconArt(wide: wide))
            renderer.scale = 1
            guard let art = renderer.uiImage else { continue }
            let format = UIGraphicsImageRendererFormat()
            format.opaque = true
            format.scale = 1
            let flat = UIGraphicsImageRenderer(size: art.size, format: format).image { _ in art.draw(at: .zero) }
            try? flat.pngData()?.write(to: folder.appendingPathComponent("\(name).png"))
        }
        print("Icons: \(folder.path)")
        exit(0)
    }

    // MARK: Autoplay

    /// Plays whole games through the real GameController, one seat after another like pass-and-play, picking
    /// random moves from what each screen offers. Randomly closes and reopens mid-turn to check the turn in
    /// progress is restored. Prints a report and quits.
    private func runAutoplay(players: Int, games: Int) {
        isBatch = true
        var rng = SystemRandomNumberGenerator()
        var lines = ["Cambio autoplay · \(players) players · \(games) games"]
        var totalProblems = 0

        for number in 1...games {
            var state = Fixture.dealt(players: players)
            var turns = 0, steps = 0, reopens = 0
            var problems: [String] = []
            var endings: [String] = []

            while state.phase == .playing && turns < 300 && problems.count < 5 {
                turns += 1
                game.previewShow(state, as: Fixture.id(state.turn), history: turns == 1 ? .fresh : .keep)
                if game.table?.staleness != nil { problems.append("turn \(turns): fresh bubble opened as stale") }
                lastSent = nil
                var turnSteps = 0
                while lastSent == nil && problems.count < 5 {
                    turnSteps += 1
                    steps += 1
                    guard let table = game.table, turnSteps < 200 else {
                        problems.append("turn \(turns): stuck at \(String(describing: game.table?.step))")
                        break
                    }
                    if table.isMyTurn && Int.random(in: 0..<6, using: &rng) == 0 {
                        reopens += 1
                        if !reopenRestoresTurn() { problems.append("turn \(turns): reopen lost the turn at \(table.step)") }
                    }
                    guard let choice = autoplayChoice(game.table!, steps: turnSteps, turns: turns, rng: &rng) else {
                        problems.append("turn \(turns): nothing to do at \(table.step)")
                        break
                    }
                    switch choice {
                    case .button(let action): game.perform(action)
                    case .tap(let ref): game.tap(ref)
                    }
                    if let error = game.errorMessage { problems.append("turn \(turns): \(error) at \(table.step)") }
                }
                guard let sent = lastSent else { break }
                state = sent
            }

            if state.phase == .finished {
                endings.append(state.endReasonText)
            } else {
                problems.append("game didn't finish")
            }
            totalProblems += problems.count
            lines.append("\(problems.isEmpty ? "OK  " : "FAIL") game \(number): \(turns) turns, \(steps) steps, \(reopens) reopen checks · \(endings.joined()) · \(state.winnerLine)")
            lines += problems.map { "     \($0)" }
        }
        lines.append(totalProblems == 0 ? "All games OK" : "\(totalProblems) problems")
        print(lines.joined(separator: "\n"))
        exit(totalProblems == 0 ? 0 : 1)
    }

    private enum AutoplayChoice { case button(TableAction), tap(CardRef) }

    private func autoplayChoice(_ table: TableModel, steps: Int, turns: Int, rng: inout SystemRandomNumberGenerator) -> AutoplayChoice? {
        let buttons = table.buttons.map { $0.action }
        let targets = Array(table.validTargets)
        if buttons.contains(.gotIt) { return .button(.gotIt) }
        if buttons.contains(.callCabo) && (turns > 50 || Int.random(in: 0..<30, using: &rng) == 0) {
            return .button(.callCabo)
        }
        if steps > 25 {
            for action in [TableAction.doneRevealing, .dontSwap, .doneStacking, .endTurn, .discardHeld, .drawFromDeck, .takeDiscard]
            where buttons.contains(action) {
                return .button(action)
            }
            if let first = targets.first { return .tap(first) }
        }
        if case .stacking = table.step, let top = table.displayState.topDiscard, Bool.random(using: &rng),
           let hit = targets.filter({ table.displayState.card(at: $0)?.rank == top.rank }).randomElement(using: &rng) {
            return .tap(hit)
        }
        let options = buttons.filter { $0 != .callCabo }.map { AutoplayChoice.button($0) } + targets.map { AutoplayChoice.tap($0) }
        return options.randomElement(using: &rng)
    }

    // MARK: Filmstrips

    /// For each scenario: set it up without its last step, play that step, and capture 16 frames ~70ms apart
    /// into one contact sheet (Documents/snapshots/filmstrips/<id>.png), so motion can be reviewed frame by
    /// frame. A scenario with no steps is filmed from the moment it opens (deals, reveals).
    private func runFilmstrips(_ scenarios: [Scenario]) {
        isBatch = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self.filmstrip(scenarios, index: 0) }
    }

    private func filmstrip(_ scenarios: [Scenario], index: Int) {
        guard index < scenarios.count else {
            print("Filmstrips: \(filmstripFolder().path)")
            exit(0)
        }
        var setup = scenarios[index]
        let action = setup.steps.popLast()
        open(setup)
        DispatchQueue.main.asyncAfter(deadline: .now() + (action == nil ? 0.02 : 0.9)) {
            self.filmStart = CACurrentMediaTime()
            if let action = action { self.apply(action) }
            self.captureFrames(remaining: 16, interval: UserDefaults.standard.double(forKey: "frameInterval").nonZero ?? 0.04, frames: []) { frames in
                self.saveFilmstrip(frames, name: setup.id)
                print("filmstrip \(setup.id): \(frames.count) frames")
                self.filmstrip(scenarios, index: index + 1)
            }
        }
    }

    private var filmStart: CFTimeInterval = 0
    private var frameTimes: [Int] = []

    private func captureFrames(remaining: Int, interval: Double, frames: [UIImage], done: @escaping ([UIImage]) -> Void) {
        guard remaining > 0, let window = keyWindow() else { return done(frames) }
        if frames.isEmpty { frameTimes = [] }
        frameTimes.append(Int((CACurrentMediaTime() - filmStart) * 1000))
        // afterScreenUpdates: false captures what's on screen right now, mid-animation. Crop to the extension's
        // area below the mock sheet header, where the motion is.
        let metrics = ChromeMetrics.forScreen(height: window.bounds.height)
        let top = game.isCompact ? 0 : window.safeAreaInsets.top + metrics.sheetGap + metrics.sheetHeader
        let area = CGRect(x: 0, y: top, width: window.bounds.width, height: window.bounds.height - top - window.safeAreaInsets.bottom)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let frame = UIGraphicsImageRenderer(size: area.size, format: format).image { _ in
            window.drawHierarchy(in: CGRect(origin: CGPoint(x: 0, y: -top), size: window.bounds.size), afterScreenUpdates: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + interval) {
            self.captureFrames(remaining: remaining - 1, interval: interval, frames: frames + [frame], done: done)
        }
    }

    private func saveFilmstrip(_ frames: [UIImage], name: String) {
        guard let first = frames.first else { return }
        let columns = 4
        let scale: CGFloat = 0.6
        let interval = Int((UserDefaults.standard.double(forKey: "frameInterval").nonZero ?? 0.04) * 1000)
        let cell = CGSize(width: first.size.width * scale, height: first.size.height * scale)
        let labelHeight: CGFloat = 16
        let rows = (frames.count + columns - 1) / columns
        let size = CGSize(width: cell.width * CGFloat(columns) + 6 * CGFloat(columns + 1),
                          height: (cell.height + labelHeight) * CGFloat(rows) + 6 * CGFloat(rows + 1))
        let sheet = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (i, frame) in frames.enumerated() {
                let x = 6 + CGFloat(i % columns) * (cell.width + 6)
                let y = 6 + CGFloat(i / columns) * (cell.height + labelHeight + 6)
                frame.draw(in: CGRect(x: x, y: y + labelHeight, width: cell.width, height: cell.height))
                let time = i < frameTimes.count ? frameTimes[i] : i * interval
                ("\(time) ms" as NSString).draw(at: CGPoint(x: x + 2, y: y), withAttributes: [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: UIColor.white,
                ])
            }
        }
        try? sheet.pngData()?.write(to: filmstripFolder().appendingPathComponent("\(name).png"))
    }

    private func filmstripFolder() -> URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("snapshots")
            .appendingPathComponent("filmstrips")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: Snapshots

    private func runBatch(_ scenarios: [Scenario]) {
        isBatch = true
        report = ["Cambio preview · \(UIDevice.current.name) · \(Int(UIScreen.main.bounds.width))x\(Int(UIScreen.main.bounds.height))\(Harness.variant)"]
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self.snapshot(scenarios, index: 0) }
    }

    private func snapshot(_ scenarios: [Scenario], index: Int) {
        guard index < scenarios.count else { return finishBatch() }
        let scenario = scenarios[index]
        open(scenario)
        let stepError = game.errorMessage
        // Long enough for the deal, flips and the game-over panel to settle.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            self.capture(scenario, stepError: stepError)
            self.snapshot(scenarios, index: index + 1)
        }
    }

    private func capture(_ scenario: Scenario, stepError: String?) {
        guard let window = keyWindow() else {
            report.append("FAIL \(scenario.id): no window")
            return
        }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: snapshotFolder().appendingPathComponent("\(scenario.id).png"))

        var issues = scrollIssues(in: window).filter { !(scenario.scrolls && $0.hasPrefix("needs vertical")) }
        if let error = stepError { issues.append("step error: \(error)") }
        report.append((issues.isEmpty ? "OK   " : "WARN ") + scenario.id + (issues.isEmpty ? "" : " — " + issues.joined(separator: "; ")))
    }

    private func finishBatch() {
        let text = report.joined(separator: "\n") + "\n"
        try? text.write(to: snapshotFolder().appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        print(text)
        print("Snapshots: \(snapshotFolder().path)")
        exit(0)
    }

    /// Scroll views whose content doesn't fit: vertical ones mean the screen needs scrolling.
    private func scrollIssues(in view: UIView) -> [String] {
        var issues: [String] = []
        func visit(_ view: UIView) {
            if let scroll = view as? UIScrollView, !(view is UITextView), scroll.bounds.height > 1, !scroll.isHidden {
                // SwiftUI scroll views reach under the home indicator and inset their content by that much.
                let insets = scroll.adjustedContentInset
                let visibleHeight = scroll.bounds.height - insets.top - insets.bottom
                let extraHeight = scroll.contentSize.height - visibleHeight
                let extraWidth = scroll.contentSize.width - (scroll.bounds.width - insets.left - insets.right)
                if extraHeight > 0.5 {
                    issues.append("needs vertical scrolling: \(Int(extraHeight.rounded()))pt too tall (\(Int(scroll.contentSize.height)) in \(Int(visibleHeight)))")
                }
                if extraWidth > 0.5 {
                    issues.append("scrolls sideways \(Int(extraWidth.rounded()))pt")
                }
            }
            view.subviews.forEach(visit)
        }
        visit(view)
        return issues
    }

    private var folder: URL?

    private func snapshotFolder() -> URL {
        if let folder = folder { return folder }
        let device = UIDevice.current.name.replacingOccurrences(of: " ", with: "-")
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("snapshots")
        let url = root.appendingPathComponent(device + Harness.variant)
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        folder = url
        return url
    }

    private func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }
}

private extension Double {
    var nonZero: Double? { self == 0 ? nil : self }
}

/// The app icon, Midnight Table style: felt with a dark edge, a navy card back with gold trim, and a white
/// card with a red diamond in front.
private struct IconArt: View {
    let wide: Bool

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0x23845A), Color(hex: 0x145236), Color(hex: 0x0A2A1C)], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 720)
            RadialGradient(colors: [.clear, .black.opacity(0.35)], center: .center, startRadius: 360, endRadius: 760)
            ZStack {
                RoundedRectangle(cornerRadius: 46, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x2A3A72), Color(hex: 0x141C3B)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(Color(hex: 0xF2B544).opacity(0.8), lineWidth: 8)
                            .padding(26)
                    )
                    .frame(width: 330, height: 462)
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                    .rotationEffect(.degrees(-13))
                    .offset(x: -78, y: 12)
                RoundedRectangle(cornerRadius: 46, style: .continuous)
                    .fill(Color.white)
                    .frame(width: 330, height: 462)
                    .overlay(Text("♦").font(.system(size: 250)).foregroundColor(Color(hex: 0xD7263D)).offset(y: 8))
                    .compositingGroup() // one shadow for the card; the diamond casts none on it
                    .shadow(color: .black.opacity(0.4), radius: 34, y: 18)
                    .rotationEffect(.degrees(9))
                    .offset(x: 66)
            }
            .scaleEffect(wide ? 0.8 : 1)
        }
        .frame(width: 1024, height: wide ? 768 : 1024)
    }
}

// MARK: - Views

struct HarnessRoot: View {
    @EnvironmentObject var harness: Harness
    @EnvironmentObject var game: GameController

    var body: some View {
        if let shot = harness.storeShot {
            StoreFrame(shot: shot) {
                if shot.scenario == nil {
                    StoreBubbles()
                } else {
                    RootView()
                        .padding(.top, 16)
                        .padding(.bottom, 26) // clear of the frame's rounded corners
                        .background(AppBackground())
                }
            }
        } else if harness.isShowingPicker {
            ScenarioPicker()
        } else {
            MessagesChrome(style: game.presentationStyle, onMenu: harness.isBatch ? nil : { harness.backToPicker() }) {
                RootView()
            }
            .overlay {
                if let next = harness.handoff {
                    HandoffCover(name: next.state.name(next.player))
                }
            }
        }
    }
}

private struct ScenarioPicker: View {
    @EnvironmentObject var harness: Harness

    var body: some View {
        NavigationView {
            List {
                Section("Pass and play on this phone") {
                    ForEach(2...4, id: \.self) { count in
                        Button("\(count) players") { harness.startPassAndPlay(players: count) }
                    }
                }
                Section("Scenarios") {
                    ForEach(Scenario.all) { scenario in
                        Button { harness.open(scenario) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(scenario.title).foregroundColor(.primary)
                                Text(scenario.id).font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Cambio Preview")
        }
        .navigationViewStyle(.stack)
    }
}

/// Hides the screen between turns in pass-and-play.
private struct HandoffCover: View {
    @EnvironmentObject var harness: Harness
    let name: String

    var body: some View {
        let palette = Palette.midnightTable
        ZStack {
            AppBackground()
            VStack(spacing: 16) {
                Text("Pass the phone to")
                    .font(Theme.font(.subheadline))
                    .foregroundColor(palette.secondaryText)
                Text(name)
                    .font(Theme.font(.largeTitle, .bold))
                    .foregroundColor(palette.text)
                Button("I'm \(name)") { harness.acceptHandoff() }
                    .buttonStyle(AppButtonStyle(primary: true))
                    .frame(maxWidth: 240)
                Button("Back to scenarios") { harness.backToPicker() }
                    .font(Theme.font(.subheadline, .medium))
                    .foregroundColor(palette.accent)
            }
        }
        .environment(\.palette, palette)
    }
}


// MARK: App Store screenshots

/// One App Store screenshot: a caption over a scenario, or over a few message bubbles when `scenario` is nil.
struct StoreShot: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    var scenario: Scenario?
    /// Taps after the scenario's own steps.
    var steps: [Scenario.Step] = []

    /// In App Store order. The first two show in search results, so they carry the pitch.
    static let all: [StoreShot] = [
        StoreShot(id: "table", title: "Card night,\nright in iMessage", subtitle: "Play Cambio with 2–4 friends in any conversation.",
                  scenario: .named("before-main-4p")),
        StoreShot(id: "bubbles", title: "Every move\nis a message", subtitle: "The bubble always says whose turn it is."),
        StoreShot(id: "peek", title: "Memorize two cards", subtitle: "You only see them once.",
                  scenario: .named("peek")),
        StoreShot(id: "spy", title: "Peek, spy and swap", subtitle: "Sevens to Queens and black Kings have powers.",
                  scenario: .named("choose-spy"), steps: [.tap(1, 0)]),
        StoreShot(id: "call", title: "Call Cambio", subtitle: "Think you're lowest? Everyone else gets one last turn.",
                  scenario: .named("cabo-round")),
        // A low winning total makes the point better than the regular game-over fixture.
        StoreShot(id: "win", title: "Lowest total wins", subtitle: "Every card flips up at the end.",
                  scenario: Scenario(id: "store-win", title: "Game over · low winning total", make: {
                      Fixture.table([["AS", "KD", "XR", "2C"], ["9S", "2H", "JD", "4C"]], cabo: 0, phase: .finished, end: .cabo)
                  })),
    ]
}

/// A screenshot's layout: the caption up top, then the game's screen in a rounded frame, on the dark room
/// with felt light behind the caption.
private struct StoreFrame<Content: View>: View {
    let shot: StoreShot
    @ViewBuilder let content: () -> Content
    /// The game's expanded area on an iPhone 14 Pro, plus the frame's top and bottom margins.
    private let screen = CGSize(width: 393, height: 767)
    private let palette = Palette.midnightTable

    var body: some View {
        VStack(spacing: 30) {
            VStack(spacing: 12) {
                Text(shot.title)
                    .font(.system(size: 38, weight: .bold))
                    .tracking(-0.8)
                    .foregroundColor(palette.text)
                Text(shot.subtitle)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(palette.secondaryText)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 30)
            .padding(.top, 72)

            GeometryReader { geo in
                let scale = min(geo.size.width / screen.width, geo.size.height / screen.height)
                content()
                    .frame(width: screen.width, height: screen.height)
                    .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 46, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1.5))
                    .scaleEffect(scale)
                    .frame(width: screen.width * scale, height: screen.height * scale)
                    .shadow(color: .black.opacity(0.55), radius: 34, y: 18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .padding(.horizontal, 34)
            .padding(.bottom, 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                RadialGradient(colors: [palette.roomCenter, palette.roomEdge], center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: 700)
                RadialGradient(colors: [palette.feltLight.opacity(0.45), palette.feltMid.opacity(0.15), .clear],
                               center: UnitPoint(x: 0.5, y: 0.08), startRadius: 0, endRadius: 300)
                    .scaleEffect(x: 1.5, y: 1, anchor: .top)
            }
        )
        .ignoresSafeArea()
        .statusBarHidden()
        .environment(\.showsDebugInfo, false)
        .environment(\.palette, palette)
        .environment(\.colorScheme, .dark)
    }
}

/// Three bubbles as they appear in a conversation: an invite, your move, then your turn again.
private struct StoreBubbles: View {
    var body: some View {
        VStack(spacing: 30) {
            bubble("compact-invited", from: "James", mine: false)
            bubble("compact-waiting", from: "You", mine: true)
            bubble("compact-your-turn", from: "James", mine: false)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppBackground())
    }

    private func bubble(_ id: String, from name: String, mine: Bool) -> some View {
        let scenario = Scenario.all.first { $0.id == id }
        return VStack(alignment: mine ? .trailing : .leading, spacing: 7) {
            Text(name)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Palette.midnightTable.secondaryText)
                .padding(.horizontal, 12)
            BubbleView(state: scenario?.make(), viewerID: scenario.map { Fixture.id($0.viewer) })
                .frame(width: BubbleView.size.width, height: BubbleView.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }
}

extension Scenario {
    static func named(_ id: String) -> Scenario? { all.first { $0.id == id } }
}
