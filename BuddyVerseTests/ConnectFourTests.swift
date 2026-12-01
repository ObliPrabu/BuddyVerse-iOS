import XCTest

final class ConnectFourTests: XCTestCase {
    private func play(_ cols: Int...) -> ConnectFourPosition {
        var p = ConnectFourPosition()
        for c in cols { p = ConnectFourRules.drop(p, c) }
        return p
    }

    // Published counts of move sequences from the empty board (7^n until wins start at 7 discs).
    func testPerftMatchesPublishedCounts() {
        let expected = [1, 7, 49, 343, 2401, 16807, 117649, 823536]
        for (d, e) in expected.enumerated() { XCTAssertEqual(ConnectFourRules.perft(ConnectFourPosition(), depth: d), e, "depth \(d)") }
    }

    func testDiscsFallToTheBottom() {
        let p = play(3, 3)
        XCTAssertEqual(p.cells[5 * 7 + 3], 1)
        XCTAssertEqual(p.cells[4 * 7 + 3], 2)
    }

    func testFullColumnIsRefused() {
        let p = play(0, 0, 0, 0, 0, 0)
        XCTAssertFalse(ConnectFourRules.isLegal(p, 0))
        XCTAssertTrue(ConnectFourRules.isLegal(p, 1))
    }

    func testWins() {
        XCTAssertEqual(ConnectFourRules.result(play(0, 0, 1, 1, 2, 2, 3)), .redWins)
        XCTAssertEqual(ConnectFourRules.winningCells(play(0, 0, 1, 1, 2, 2, 3)).count, 4)
        XCTAssertEqual(ConnectFourRules.result(play(0, 1, 0, 1, 0, 1, 2, 1)), .yellowWins)
        XCTAssertEqual(ConnectFourRules.result(play(0, 1, 1, 2, 2, 3, 2, 3, 3, 0, 3)), .redWins)
        XCTAssertEqual(ConnectFourRules.result(play(6, 5, 5, 4, 4, 3, 4, 3, 3, 6, 3)), .redWins)
        XCTAssertEqual(ConnectFourRules.result(play(0, 0, 1, 1, 2)), .ongoing)
        XCTAssertTrue(ConnectFourRules.legalMoves(play(0, 0, 1, 1, 2, 2, 3)).isEmpty)
    }

    func testFullBoardWithNoFourIsADraw() {
        let cells = (0..<42).map { 1 + (($0 / 7 / 2) + ($0 % 7)) % 2 }
        for i in 0..<42 { XCTAssertTrue(ConnectFourRules.runThrough(cells, i).isEmpty, "four at \(i)") }
        let full = ConnectFourPosition(cells: cells, redToMove: true, lastIndex: 0)
        XCTAssertEqual(ConnectFourRules.result(full), .draw)
    }

    func testBotWinsAndBlocks() {
        for level in ["MEDIUM", "HARD"] {
            XCTAssertEqual(ConnectFourBot.chooseMove(play(0, 6, 1, 6, 2, 5), difficulty: level), 3)
            XCTAssertEqual(ConnectFourBot.chooseMove(play(0, 4, 0, 5, 1, 6), difficulty: level), 3)
        }
    }

    func testBotAlwaysLegalAndHardBeatsEasy() {
        var hardWins = 0
        for g in 0..<6 {
            var p = ConnectFourPosition()
            let hardIsRed = g % 2 == 0
            while ConnectFourRules.result(p) == .ongoing {
                let level = p.redToMove == hardIsRed ? "HARD" : "EASY"
                let m = ConnectFourBot.chooseMove(p, difficulty: level)!
                XCTAssertTrue(ConnectFourRules.isLegal(p, m))
                p = ConnectFourRules.drop(p, m)
            }
            let r = ConnectFourRules.result(p)
            if r != .draw && (r == .redWins) == hardIsRed { hardWins += 1 }
        }
        XCTAssertGreaterThanOrEqual(hardWins, 4)
    }

    func testWire() {
        XCTAssertEqual(ConnectFourWire.parse(ConnectFourWire.move(2, 5)), .move(round: 2, col: 5))
        XCTAssertEqual(ConnectFourWire.parse(ConnectFourWire.resign(1)), .resign(round: 1))
        XCTAssertEqual(ConnectFourWire.parse(ConnectFourWire.reset(3)), .reset(round: 3))
        XCTAssertEqual(ConnectFourWire.parse(ConnectFourWire.newGameOffer(0)), .newGameOffer(round: 0))
        XCTAssertEqual(ConnectFourWire.parse(ConnectFourWire.newGameDecline(0)), .newGameDecline(round: 0))
        for bad in ["", "x", "1", "1:MOVE", "1:MOVE:7", "1:MOVE:-1", "1:MOVE:01", "1:MOVE:a", "-1:RESIGN", "1:RESIGN:2", "1:BOGUS", "1:MOVE:1:2"] {
            XCTAssertNil(ConnectFourWire.parse(bad), bad)
        }
        XCTAssertEqual(ConnectFourWire.seatToMove(ConnectFourPosition(), round: 0), 0)
        XCTAssertEqual(ConnectFourWire.seatToMove(ConnectFourPosition(), round: 1), 1)
        XCTAssertTrue(ConnectFourWire.acceptableResetRound(current: 2, received: 5))
        XCTAssertFalse(ConnectFourWire.acceptableResetRound(current: 2, received: 6))
    }
}
