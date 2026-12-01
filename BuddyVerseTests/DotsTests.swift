import XCTest

final class DotsTests: XCTestCase {
    private func drawAll(_ edges: Int...) -> DotsPosition {
        var p = DotsPosition()
        for e in edges { p = DotsRules.apply(p, e) }
        return p
    }

    func testBoxGeometry() {
        XCTAssertEqual(Set(Dots.boxEdges(0)), [0, 4, 20, 21])
        XCTAssertEqual(Set(Dots.boxEdges(15)), [15, 19, 38, 39])
        XCTAssertEqual(Dots.boxesOfEdge.map { $0.count }.reduce(0, +), 64)
        XCTAssertEqual(Dots.boxesOfEdge.filter { $0.count == 1 }.count, 16)
        XCTAssertEqual(Dots.boxesOfEdge.filter { $0.count == 2 }.count, 24)
    }

    func testCompletingABoxKeepsTheTurn() {
        var p = DotsPosition()
        p = DotsRules.apply(p, 0)
        XCTAssertFalse(p.firstToMove)
        p = DotsRules.apply(p, 4)
        p = DotsRules.apply(p, 20)
        XCTAssertFalse(p.firstToMove)
        p = DotsRules.apply(p, 21)
        XCTAssertEqual(p.owner[0], 2)
        XCTAssertFalse(p.firstToMove)
    }

    func testOneEdgeCanCompleteTwoBoxes() {
        var p = DotsPosition()
        for e in [0, 4, 20, 1, 5, 22] { p = DotsRules.apply(p, e) }
        let before = p.firstToMove
        p = DotsRules.apply(p, 21)
        XCTAssertNotEqual(p.owner[0], 0)
        XCTAssertEqual(p.owner[0], p.owner[1])
        XCTAssertEqual(p.firstToMove, before)
    }

    func testFullGameEndsAndScoresAddUp() {
        var p = DotsPosition()
        while DotsRules.result(p) == .ongoing { p = DotsRules.apply(p, DotsRules.legalMoves(p).randomElement()!) }
        XCTAssertEqual(DotsRules.score(p, first: true) + DotsRules.score(p, first: false), 16)
        XCTAssertTrue(DotsRules.legalMoves(p).isEmpty)
    }

    func testCannotRedrawAnEdge() {
        let p = drawAll(7)
        XCTAssertFalse(DotsRules.isLegal(p, 7))
        XCTAssertTrue(DotsRules.isLegal(p, 8))
        XCTAssertFalse(DotsRules.isLegal(p, 40))
        XCTAssertFalse(DotsRules.isLegal(p, -1))
    }

    func testBotTakesBoxAndMediumAvoidsGifts() {
        let p = drawAll(0, 4, 20)
        for level in ["MEDIUM", "HARD"] { XCTAssertEqual(DotsBot.chooseMove(p, difficulty: level), 21) }
        let q = drawAll(0, 4)
        for _ in 0..<30 { XCTAssertFalse(DotsRules.givesBoxAway(q.edges, DotsBot.chooseMove(q, difficulty: "MEDIUM")!)) }
    }

    func testBotsAlwaysLegal() {
        for level in ["EASY", "MEDIUM", "HARD"] {
            var p = DotsPosition()
            while DotsRules.result(p) == .ongoing {
                let m = DotsBot.chooseMove(p, difficulty: level)!
                XCTAssertTrue(DotsRules.isLegal(p, m))
                p = DotsRules.apply(p, m)
            }
        }
    }

    // The exact solver, checked against a plain brute-force search without memory.
    private func brute(_ pos: DotsPosition) -> Int {
        let moves = DotsRules.legalMoves(pos)
        if moves.isEmpty { return 0 }
        var best = Int.min
        for m in moves {
            let next = DotsRules.apply(pos, m)
            let gained = DotsRules.score(next, first: pos.firstToMove) - DotsRules.score(pos, first: pos.firstToMove)
            let v = next.firstToMove == pos.firstToMove ? gained + brute(next) : gained - brute(next)
            best = max(best, v)
        }
        return best
    }

    func testExactSolverMatchesBruteForce() {
        for _ in 0..<12 {
            var p = DotsPosition()
            let leave = 8 + Int.random(in: 0...2)
            while DotsRules.legalMoves(p).count > leave { p = DotsRules.apply(p, DotsRules.legalMoves(p).randomElement()!) }
            if DotsRules.result(p) != .ongoing { continue }
            XCTAssertEqual(brute(p), DotsBot.exactValue(p))
        }
    }

    func testHardBeatsEasy() {
        var hardWins = 0
        for g in 0..<6 {
            var p = DotsPosition()
            let hardIsFirst = g % 2 == 0
            while DotsRules.result(p) == .ongoing {
                let level = p.firstToMove == hardIsFirst ? "HARD" : "EASY"
                p = DotsRules.apply(p, DotsBot.chooseMove(p, difficulty: level)!)
            }
            if DotsRules.score(p, first: hardIsFirst) > DotsRules.score(p, first: !hardIsFirst) { hardWins += 1 }
        }
        XCTAssertGreaterThanOrEqual(hardWins, 4)
    }

    func testWire() {
        XCTAssertEqual(DotsWire.parse(DotsWire.move(2, 39)), .move(round: 2, edge: 39))
        XCTAssertEqual(DotsWire.parse(DotsWire.resign(1)), .resign(round: 1))
        XCTAssertEqual(DotsWire.parse(DotsWire.reset(3)), .reset(round: 3))
        XCTAssertEqual(DotsWire.parse(DotsWire.newGameOffer(0)), .newGameOffer(round: 0))
        XCTAssertEqual(DotsWire.parse(DotsWire.newGameDecline(0)), .newGameDecline(round: 0))
        for bad in ["", "x", "1:MOVE", "1:MOVE:40", "1:MOVE:-1", "1:MOVE:07", "1:MOVE:a", "-1:RESIGN", "1:RESET:1", "1:NOPE", "1:MOVE:1:2"] {
            XCTAssertNil(DotsWire.parse(bad), bad)
        }
        XCTAssertEqual(DotsWire.seatToMove(DotsPosition(), round: 1), 1)
        XCTAssertEqual(DotsWire.seatToMove(DotsRules.apply(DotsPosition(), 0), round: 0), 1)
    }
}
