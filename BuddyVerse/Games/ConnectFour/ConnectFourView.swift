import SwiftUI
import UIKit

/// Mirrors ConnectFourActivity.kt + ConnectFourView.kt. Three ways to play:
/// against the computer (you are Red and drop first), two people sharing one
/// phone, or two phones over the internet. The rules and the bot are in
/// ConnectFourEngine.swift and the online message format is in
/// ConnectFourOnline.swift; this screen connects taps to moves, draws the board
/// and shows whose turn it is and how the game ended. Online, the colours swap
/// every new game (seat round % 2 is Red), and every message from the other
/// phone is checked (sender, turn, legal column) before it touches the board.
struct ConnectFourView: View {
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

    // One dialog at a time: SwiftUI only shows a single alert per view.
    private enum C4Alert: Identifiable {
        case resign
        case newGame(gameId: Int)
        var id: String {
            switch self {
            case .resign: return "resign"
            case .newGame: return "newgame"
            }
        }
    }

    @State private var pos = ConnectFourPosition()
    @State private var gameOver = false
    @State private var botThinking = false
    @State private var statusText = "Your move"
    // Bumped on New Game and on exit so a bot still thinking about an old game can't move in the new one.
    @State private var gameId = 0

    // --- Online ("Two Phones") mode ---
    @State private var myId: String?
    @State private var roundId = 0
    @State private var resultText: String?
    @State private var newGameOfferedByMe = false

    @State private var activeAlert: C4Alert?
    @State private var didSetup = false
    @State private var didHandleDisconnect = false
    @State private var toastMessage: String?
    @State private var toastToken = UUID()
    @State private var showFeedback = false
    @State private var showReport = false

    private var mySeat: Int { players.firstIndex { $0.id == myId } ?? -1 }
    private var myIsRed: Bool { mySeat == ConnectFourWire.redSeat(roundId) }
    private var friendName: String { players.first { $0.id != myId }?.name ?? "Your friend" }

    private var newGameTitle: String {
        guard isNearbyGame else { return "NEW GAME" }
        if gameOver { return "NEW GAME" }
        return newGameOfferedByMe ? "WAITING FOR ANSWER..." : "PROPOSE NEW GAME"
    }

    private var scoreText: String {
        "\u{1F534} Red \(ConnectFourRules.count(pos, red: true))  -  \u{1F7E1} Yellow \(ConnectFourRules.count(pos, red: false))"
    }

    var body: some View {
        ZStack {
            Color(hex: 0x0D2A5C).ignoresSafeArea()

            VStack(spacing: 0) {
                Text("\u{1F7E1} Connect Four")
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
                    .foregroundColor(Color(hex: 0x0D2A5C))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                if isNearbyGame {
                    // Online games only: resign.
                    actionButton("RESIGN", enabled: !gameOver) { activeAlert = .resign }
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
        .sheet(isPresented: $showFeedback) { FeedbackSheetView(gameType: "CONNECT4") }
        .sheet(isPresented: $showReport) { ReportSheetView(gameType: "CONNECT4") }
        .alert(item: $activeAlert) { alert in c4Alert(alert) }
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

    private func actionButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(Color(hex: 0x333333))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Color(hex: 0xDDDDDD, opacity: 0xAA / 255.0))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .opacity(enabled ? 1 : 0.4)
            .disabled(!enabled)
    }

    // MARK: - Dialogs

    private func c4Alert(_ alert: C4Alert) -> Alert {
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
                    InternetConnectionManager.shared.sendMessage(ConnectFourWire.newGameDecline(roundId))
                }
            )
        }
    }

    // MARK: - Board drawing

    // 7 wide and 6 tall; each column is one tap target.
    private var boardView: some View {
        GeometryReader { geo in
            let width = min(geo.size.width, geo.size.height * 7 / 6)
            let cell = width / 7
            let winning = ConnectFourRules.winningCells(pos)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { col in
                    VStack(spacing: 0) {
                        ForEach(0..<6, id: \.self) { row in
                            discView(pos.cells[row * 7 + col], winning: winning.contains(row * 7 + col), cell: cell)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { onColumnTapped(col) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Column \(col + 1)"))
                    .accessibilityIdentifier("connect4-col-\(col)")
                }
            }
            .frame(width: width, height: cell * 6)
            .background(RoundedRectangle(cornerRadius: cell * 0.25).fill(Color(hex: 0x1565C0)))
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func discView(_ v: Int, winning: Bool, cell: CGFloat) -> some View {
        let d = cell * 0.8
        return ZStack {
            Circle().fill(v == 1 ? Color(hex: 0xE53935) : (v == 2 ? Color(hex: 0xFDD835) : Color(hex: 0x0D3C7A)))
                .frame(width: d, height: d)
            if v != 0 {
                Circle().stroke(v == 1 ? Color(hex: 0xFF8A80) : Color(hex: 0xFFF59D), lineWidth: cell * 0.05)
                    .frame(width: d * 0.7, height: d * 0.7)
            }
            if winning {
                Circle().stroke(Color.white, lineWidth: cell * 0.09).frame(width: d, height: d)
            }
        }
        .frame(width: cell, height: cell)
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
        // Online Connect Four is exactly two players and we must be one of them.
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
        // The ZStack Router keeps this view mounted when another screen is pushed on top, so stop explicitly.
        InternetConnectionManager.shared.stop()
        router.push(.opponentDisconnected)
    }

    // MARK: - Messages from the other phone

    private func receiveNearbyMessage(_ sender: String, _ raw: String) {
        if sender == myId { return }
        guard let senderSeat = players.firstIndex(where: { $0.id == sender }),
              let msg = ConnectFourWire.parse(raw) else { return }

        if case .reset(let round) = msg {
            if !ConnectFourWire.acceptableResetRound(current: roundId, received: round) { return }
            // A game in progress can only be wiped if this player agreed (we proposed a new game), or it was already over.
            if !gameOver && !newGameOfferedByMe { return }
            roundId = round
            newGame()
            return
        }
        if msg.round != roundId || gameOver { return } // stale, or the game is already decided

        switch msg {
        case .move(_, let col):
            if senderSeat != ConnectFourWire.seatToMove(pos, round: roundId) { return }
            if !ConnectFourRules.isLegal(pos, col) { return }
            play(col, fromPeer: true)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .resign:
            gameOver = true
            resultText = "\(players[senderSeat].name) resigned - you win! \u{1F389}"
            confetti.start()
            updateStatus()
        case .newGameOffer:
            if newGameOfferedByMe {
                // We proposed at the same moment: the host does the reset, the guest waits for it.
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
            startNextRound() // a finished game can be restarted by either player; the colours swap
        } else {
            proposeNewGame()
        }
    }

    private func confirmResign() {
        if gameOver { return }
        InternetConnectionManager.shared.sendMessage(ConnectFourWire.resign(roundId))
        gameOver = true
        resultText = "You resigned"
        updateStatus()
    }

    private func startNextRound() {
        roundId += 1
        InternetConnectionManager.shared.sendMessage(ConnectFourWire.reset(roundId))
        newGame()
    }

    private func proposeNewGame() {
        if newGameOfferedByMe {
            showToast("Still waiting for \(friendName) to answer.")
            return
        }
        newGameOfferedByMe = true
        InternetConnectionManager.shared.sendMessage(ConnectFourWire.newGameOffer(roundId))
        showToast("New game proposed - waiting for \(friendName). To end this game yourself, resign.", duration: 3.5)
    }

    private func newGame() {
        gameId += 1
        pos = ConnectFourPosition()
        gameOver = false
        botThinking = false
        resultText = nil
        newGameOfferedByMe = false
        updateStatus()
    }

    private var canMoveNow: Bool {
        !gameOver && !botThinking && !(isBotGame && !pos.redToMove) && !(isNearbyGame && pos.redToMove != myIsRed)
    }

    private func onColumnTapped(_ col: Int) {
        if !canMoveNow { return }
        if !ConnectFourRules.isLegal(pos, col) {
            showToast("That column is full.")
            return
        }
        play(col)
    }

    private func play(_ col: Int, fromPeer: Bool = false) {
        // Tag with the round the move belongs to and send before anything else can change it.
        if isNearbyGame && !fromPeer {
            InternetConnectionManager.shared.sendMessage(ConnectFourWire.move(roundId, col))
        }
        pos = ConnectFourRules.drop(pos, col)
        updateStatus()
        if !gameOver && isBotGame && !pos.redToMove { startBot() }
    }

    private func startBot() {
        botThinking = true
        statusText = "Bot is thinking..."
        let myGame = gameId
        let snapshot = pos
        let level = difficulty
        DispatchQueue.global(qos: .userInitiated).async {
            let move = ConnectFourBot.chooseMove(snapshot, difficulty: level)
            DispatchQueue.main.async {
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
        let result = ConnectFourRules.result(pos)
        if result != .ongoing {
            let alreadyOver = gameOver   // confetti only the first time, not on every later refresh
            gameOver = true
            let redWon = result == .redWins
            let humanWon: Bool
            if result == .draw { humanWon = false }
            else if isNearbyGame { humanWon = redWon == myIsRed }
            else if isBotGame { humanWon = redWon }
            else { humanWon = true }
            if result == .draw {
                statusText = "Draw - the board is full"
            } else if isNearbyGame {
                statusText = humanWon ? "You win! \u{1F389}" : "\(friendName) wins"
            } else if isBotGame {
                statusText = redWon ? "You win! \u{1F389}" : "The bot wins"
            } else {
                statusText = "\(redWon ? "Red" : "Yellow") wins! \u{1F389}"
            }
            if humanWon && !alreadyOver { confetti.start() }
            return
        }
        if botThinking { return }
        let side = pos.redToMove ? "Red" : "Yellow"
        if isNearbyGame {
            statusText = pos.redToMove == myIsRed ? "Your move (\(myIsRed ? "Red" : "Yellow"))" : "\(friendName)'s move"
        } else if isBotGame {
            statusText = "Your move"
        } else {
            statusText = "\(side) to move"
        }
    }
}
