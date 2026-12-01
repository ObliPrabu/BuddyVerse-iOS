import SwiftUI
import UIKit

/// Mirrors DotsBoxesActivity.kt + DotsView.kt. Three ways to play: against the
/// computer (you are the first player), two people sharing one phone, or two
/// phones over the internet. The rules and the bot are in DotsEngine.swift and
/// the online message format is in DotsOnline.swift. Taking a box earns another
/// turn, so the same player can move several times in a row; the bot keeps
/// playing (with a short pause so you can follow) for as long as it keeps
/// completing boxes. Online, the seat that moves first swaps every new game, and
/// every message from the other phone is checked (sender, turn, undrawn edge)
/// before it touches the board.
struct DotsBoxesView: View {
    @EnvironmentObject private var router: Router
    @StateObject private var confetti = ConfettiController()

    private let difficulty: String
    private let isBotGame: Bool
    private let isNearbyGame: Bool
    private let players: [Player]

    init(selection: GameSelection) {
        self.difficulty = selection.difficulty ?? "EASY"
        self.isBotGame = selection.isBot
        self.isNearbyGame = selection.isNearby
        self.players = selection.players ?? []
    }

    private enum DotsAlert: Identifiable {
        case resign
        case newGame(gameId: Int)
        var id: String {
            switch self {
            case .resign: return "resign"
            case .newGame: return "newgame"
            }
        }
    }

    @State private var pos = DotsPosition()
    @State private var gameOver = false
    @State private var botThinking = false
    @State private var tookBoxLast = false
    @State private var statusText = "Your move"
    @State private var gameId = 0

    // --- Online ("Two Phones") mode ---
    @State private var myId: String?
    @State private var roundId = 0
    @State private var resultText: String?
    @State private var newGameOfferedByMe = false

    @State private var activeAlert: DotsAlert?
    @State private var didSetup = false
    @State private var didHandleDisconnect = false
    @State private var toastMessage: String?
    @State private var toastToken = UUID()
    @State private var showFeedback = false
    @State private var showReport = false

    private let firstColor = Color(hex: 0x42A5F5)
    private let secondColor = Color(hex: 0xFF9800)

    private var mySeat: Int { players.firstIndex { $0.id == myId } ?? -1 }
    private var iAmFirst: Bool { mySeat == DotsWire.firstSeat(roundId) }
    private var friendName: String { players.first { $0.id != myId }?.name ?? "Your friend" }

    // Letters shown inside taken boxes.
    private var letters: (String, String) {
        if isNearbyGame {
            let me = players.indices.contains(mySeat) ? String(players[mySeat].name.prefix(1)).uppercased() : "Y"
            let fr = String(friendName.prefix(1)).uppercased()
            let other = me == fr ? "2" : fr
            return iAmFirst ? (me, other) : (other, me)
        }
        return isBotGame ? ("Y", "B") : ("1", "2")
    }

    private var newGameTitle: String {
        guard isNearbyGame else { return "NEW GAME" }
        if gameOver { return "NEW GAME" }
        return newGameOfferedByMe ? "WAITING FOR ANSWER..." : "PROPOSE NEW GAME"
    }

    private var scoreText: String {
        "\(letters.0): \(DotsRules.score(pos, first: true))  -  \(letters.1): \(DotsRules.score(pos, first: false))"
    }

    var body: some View {
        ZStack {
            Color(hex: 0x00473E).ignoresSafeArea()

            VStack(spacing: 0) {
                Text("\u{1F532} Dots and Boxes")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.top, 8)

                Text(statusText)
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: 0xFFEB3B))
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
                    .padding(.bottom, 4)

                Text(scoreText)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.bottom, 6)

                boardView

                Button(newGameTitle) { onNewGamePressed() }
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Color(hex: 0x00473E))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                if isNearbyGame {
                    Button("RESIGN") { activeAlert = .resign }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0x333333))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color(hex: 0xDDDDDD, opacity: 0xAA / 255.0))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .opacity(gameOver ? 0.4 : 1)
                        .disabled(gameOver)
                        .padding(.bottom, 6)
                }

                HStack(spacing: 6) {
                    smallButton("Back") { router.pop() }
                    smallButton("Home") { router.popToRoot() }
                    smallButton("Feedback") { showFeedback = true }
                    smallButton("Report") { showReport = true }
                }
            }
            .buttonStyle(.plain)
            .padding(12)

            toastOverlay
        }
        .confettiOverlay(confetti)
        .onAppear { setupIfNeeded() }
        .onDisappear {
            gameId += 1
            if isNearbyGame { InternetConnectionManager.shared.stop() }
        }
        .sheet(isPresented: $showFeedback) { FeedbackSheetView(gameType: "DOTS") }
        .sheet(isPresented: $showReport) { ReportSheetView(gameType: "DOTS") }
        .alert(item: $activeAlert) { alert in dotsAlert(alert) }
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 13))
            .foregroundColor(Color(hex: 0x333333))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color(hex: 0xDDDDDD, opacity: 0xAA / 255.0))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    // MARK: - Dialogs

    private func dotsAlert(_ alert: DotsAlert) -> Alert {
        switch alert {
        case .resign:
            return Alert(
                title: Text("Resign this game?"),
                primaryButton: .destructive(Text("Resign")) { confirmResign() },
                secondaryButton: .cancel(Text("Keep playing"))
            )
        case .newGame(let openedGame):
            return Alert(
                title: Text("New game?"),
                message: Text("\(friendName) would like to stop this game and start a new one. Do you agree?"),
                primaryButton: .default(Text("Agree")) {
                    if openedGame != gameId {
                        showToast("That proposal has expired.")
                        return
                    }
                    startNextRound()
                },
                secondaryButton: .cancel(Text("Keep playing")) {
                    InternetConnectionManager.shared.sendMessage(DotsWire.newGameDecline(roundId))
                }
            )
        }
    }

    // MARK: - Board drawing

    private let margin: CGFloat = 0.08

    // The 5 dots span the square with a margin so the end dots and taps near the border still fit.
    private func dotPoint(_ r: Int, _ c: Int, side: CGFloat) -> CGPoint {
        let m = side * margin
        let step = (side - 2 * m) / CGFloat(Dots.size)
        return CGPoint(x: m + CGFloat(c) * step, y: m + CGFloat(r) * step)
    }

    private func edgeEnds(_ e: Int, side: CGFloat) -> (CGPoint, CGPoint) {
        if e < 20 {
            let r = e / Dots.size, c = e % Dots.size
            return (dotPoint(r, c, side: side), dotPoint(r, c + 1, side: side))
        }
        let k = e - 20
        let r = k / (Dots.size + 1), c = k % (Dots.size + 1)
        return (dotPoint(r, c, side: side), dotPoint(r + 1, c, side: side))
    }

    private var boardView: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let step = (side - 2 * side * margin) / CGFloat(Dots.size)
            let l = letters
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    // Taken boxes first, under the lines.
                    for b in 0..<Dots.boxCount where pos.owner[b] != 0 {
                        let r = b / Dots.size, c = b % Dots.size
                        let tl = dotPoint(r, c, side: side)
                        let rect = CGRect(x: tl.x + 3, y: tl.y + 3, width: step - 6, height: step - 6)
                        ctx.fill(Path(rect), with: .color((pos.owner[b] == 1 ? firstColor : secondColor).opacity(0.6)))
                        let text = Text(pos.owner[b] == 1 ? l.0 : l.1).font(.system(size: step * 0.45, weight: .bold)).foregroundColor(.white)
                        ctx.draw(text, at: CGPoint(x: tl.x + step / 2, y: tl.y + step / 2))
                    }
                    // Edges: faint guide if undrawn, solid if drawn (newest one highlighted).
                    for e in 0..<Dots.edgeCount {
                        let (a, b) = edgeEnds(e, side: side)
                        var path = Path()
                        path.move(to: a)
                        path.addLine(to: b)
                        let drawn = pos.edges[e]
                        let color: Color = !drawn ? Color.white.opacity(0.2) : (e == pos.lastEdge ? Color(hex: 0xFFEB3B) : Color.white)
                        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: drawn ? step * 0.09 : step * 0.03, lineCap: .round))
                    }
                    for r in 0...Dots.size {
                        for c in 0...Dots.size {
                            let p = dotPoint(r, c, side: side)
                            let rad = step * 0.08
                            ctx.fill(Path(ellipseIn: CGRect(x: p.x - rad, y: p.y - rad, width: rad * 2, height: rad * 2)), with: .color(.white))
                        }
                    }
                }
                .frame(width: side, height: side)
                .contentShape(Rectangle())
                // The tap goes to the nearest edge middle, if it is close enough to mean it.
                .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    var best = -1
                    var bestDist = CGFloat.greatestFiniteMagnitude
                    for e in 0..<Dots.edgeCount {
                        let (a, b) = edgeEnds(e, side: side)
                        let d = abs(value.location.x - (a.x + b.x) / 2) + abs(value.location.y - (a.y + b.y) / 2)
                        if d < bestDist { bestDist = d; best = e }
                    }
                    if best >= 0 && bestDist < step * 0.8 { onEdgeTapped(best) }
                })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Dots and Boxes board"))
                .accessibilityIdentifier("dots-board")
            }
            .frame(width: side, height: side)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var toastOverlay: some View {
        VStack {
            Spacer()
            if let toastMessage {
                Text(toastMessage)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.75))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
    }

    private func showToast(_ text: String, duration: Double = 2.0) {
        toastMessage = text
        let token = UUID()
        toastToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            if toastToken == token { toastMessage = nil }
        }
    }

    // MARK: - Setup

    private func setupIfNeeded() {
        guard !didSetup else { return }
        didSetup = true

        guard isNearbyGame else {
            newGame()
            return
        }
        let me = InternetConnectionManager.shared.myPlayerId()
        myId = me
        guard players.count == 2, players.contains(where: { $0.id == me }) else {
            showToast("Could not start the online game.")
            router.pop()
            return
        }
        // Attached after the first newGame() so a message buffered during the lobby is replayed onto a fresh board.
        newGame()
        InternetConnectionManager.shared.setListeners(
            onMessage: { _ in },
            onDisconnected: { DispatchQueue.main.async { handleOpponentDisconnected() } },
            onMessageWithSender: { sender, msg in DispatchQueue.main.async { receiveNearbyMessage(sender, msg) } }
        )
    }

    private func handleOpponentDisconnected() {
        guard !didHandleDisconnect else { return }
        didHandleDisconnect = true
        InternetConnectionManager.shared.stop()
        router.push(.opponentDisconnected)
    }

    // MARK: - Messages from the other phone

    private func receiveNearbyMessage(_ sender: String, _ raw: String) {
        if sender == myId { return }
        guard let senderSeat = players.firstIndex(where: { $0.id == sender }),
              let msg = DotsWire.parse(raw) else { return }

        if case .reset(let round) = msg {
            if !DotsWire.acceptableResetRound(current: roundId, received: round) { return }
            if !gameOver && !newGameOfferedByMe { return }
            roundId = round
            newGame()
            return
        }
        if msg.round != roundId || gameOver { return }

        switch msg {
        case .move(_, let edge):
            if senderSeat != DotsWire.seatToMove(pos, round: roundId) { return }
            if !DotsRules.isLegal(pos, edge) { return }
            play(edge, fromPeer: true)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .resign:
            gameOver = true
            resultText = "\(players[senderSeat].name) resigned - you win! \u{1F389}"
            confetti.start()
            updateStatus()
        case .newGameOffer:
            if newGameOfferedByMe {
                if mySeat == 0 { startNextRound() }
            } else {
                activeAlert = .newGame(gameId: gameId)
            }
        case .newGameDecline:
            if newGameOfferedByMe {
                newGameOfferedByMe = false
                showToast("\(friendName) wants to keep playing this game.")
            }
        case .reset:
            break
        }
    }

    // MARK: - Game flow

    private func onNewGamePressed() {
        if !isNearbyGame {
            newGame()
        } else if gameOver {
            startNextRound()
        } else {
            proposeNewGame()
        }
    }

    private func confirmResign() {
        if gameOver { return }
        InternetConnectionManager.shared.sendMessage(DotsWire.resign(roundId))
        gameOver = true
        resultText = "You resigned"
        updateStatus()
    }

    private func startNextRound() {
        roundId += 1
        InternetConnectionManager.shared.sendMessage(DotsWire.reset(roundId))
        newGame()
    }

    private func proposeNewGame() {
        if newGameOfferedByMe {
            showToast("Still waiting for \(friendName) to answer.")
            return
        }
        newGameOfferedByMe = true
        InternetConnectionManager.shared.sendMessage(DotsWire.newGameOffer(roundId))
        showToast("New game proposed - waiting for \(friendName). To end this game yourself, resign.", duration: 3.5)
    }

    private func newGame() {
        gameId += 1
        pos = DotsPosition()
        gameOver = false
        botThinking = false
        tookBoxLast = false
        resultText = nil
        newGameOfferedByMe = false
        updateStatus()
    }

    private var canMoveNow: Bool {
        !gameOver && !botThinking && !(isBotGame && !pos.firstToMove) && !(isNearbyGame && pos.firstToMove != iAmFirst)
    }

    private func onEdgeTapped(_ edge: Int) {
        if !canMoveNow { return }
        if !DotsRules.isLegal(pos, edge) { return }
        play(edge)
    }

    private func play(_ edge: Int, fromPeer: Bool = false) {
        if isNearbyGame && !fromPeer {
            InternetConnectionManager.shared.sendMessage(DotsWire.move(roundId, edge))
        }
        let before = DotsRules.score(pos, first: true) + DotsRules.score(pos, first: false)
        pos = DotsRules.apply(pos, edge)
        tookBoxLast = DotsRules.score(pos, first: true) + DotsRules.score(pos, first: false) > before
        updateStatus()
        if !gameOver && isBotGame && !pos.firstToMove { startBot() }
    }

    private func startBot() {
        botThinking = true
        statusText = "Bot is thinking..."
        let myGame = gameId
        let snapshot = pos
        let level = difficulty
        DispatchQueue.global(qos: .userInitiated).async {
            let move = DotsBot.chooseMove(snapshot, difficulty: level)
            // A short pause so the player can see each line the bot draws.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                guard myGame == gameId else { return }
                botThinking = false
                if let move, !gameOver { play(move) } else { updateStatus() }
            }
        }
    }

    private func updateStatus() {
        if let text = resultText {
            gameOver = true
            statusText = text
            return
        }
        let result = DotsRules.result(pos)
        if result != .ongoing {
            let alreadyOver = gameOver
            gameOver = true
            let firstWon = result == .firstWins
            let humanWon: Bool
            if result == .draw { humanWon = false }
            else if isNearbyGame { humanWon = firstWon == iAmFirst }
            else if isBotGame { humanWon = firstWon }
            else { humanWon = true }
            let a = DotsRules.score(pos, first: true)
            let b = DotsRules.score(pos, first: false)
            if result == .draw {
                statusText = "Draw - \(a) boxes each"
            } else if isNearbyGame {
                statusText = humanWon ? "You win \(iAmFirst ? a : b)-\(iAmFirst ? b : a)! \u{1F389}" : "\(friendName) wins"
            } else if isBotGame {
                statusText = firstWon ? "You win \(a)-\(b)! \u{1F389}" : "The bot wins \(b)-\(a)"
            } else {
                statusText = "Player \(firstWon ? 1 : 2) wins! \u{1F389}"
            }
            if humanWon && !alreadyOver { confetti.start() }
            return
        }
        if botThinking { return }
        let again = tookBoxLast ? " - you took a box, go again!" : ""
        if isNearbyGame {
            statusText = pos.firstToMove == iAmFirst ? "Your move\(again)" : "\(friendName)'s move" + (tookBoxLast ? " (again)" : "")
        } else if isBotGame {
            statusText = "Your move\(again)"
        } else {
            statusText = "Player \(pos.firstToMove ? 1 : 2) to move" + (tookBoxLast ? " (again)" : "")
        }
    }
}
