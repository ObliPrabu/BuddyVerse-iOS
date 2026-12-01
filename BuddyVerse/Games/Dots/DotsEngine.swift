import Foundation

// Mirrors DotsEngine.kt: the rules of Dots and Boxes and its computer player.
// Foundation only, so the logic tests run without a simulator.
//
// The board is 5x5 dots, which makes 4x4 = 16 boxes and 40 edges. Edges are
// numbered 0...39: the 20 horizontal edges first, edge r*4+c joins dot (r,c) to
// dot (r,c+1) for r in 0...4, c in 0...3; then the 20 vertical edges, edge
// 20 + r*5 + c joins dot (r,c) to dot (r+1,c) for r in 0...3, c in 0...4. Box
// (r,c), numbered r*4+c, has top edge r*4+c, bottom edge (r+1)*4+c, left edge
// 20+r*5+c and right edge 20+r*5+c+1.
//
// Drawing the fourth side of a box takes that box and lets the same player go
// again. Whoever owns more boxes when all 16 are taken wins; 8-8 is a draw.

enum Dots {
    static let size = 4
    static let edgeCount = 40
    static let boxCount = 16

    static func boxEdges(_ box: Int) -> [Int] {
        let r = box / size
        let c = box % size
        return [r * size + c, (r + 1) * size + c, 20 + r * (size + 1) + c, 20 + r * (size + 1) + c + 1]
    }

    /// The one or two boxes an edge touches.
    static let boxesOfEdge: [[Int]] = (0..<edgeCount).map { e in (0..<boxCount).filter { boxEdges($0).contains(e) } }
}

enum DotsResult { case ongoing, firstWins, secondWins, draw }

/// `owner` per box: 0 free, 1 first player, 2 second player.
struct DotsPosition {
    var edges = [Bool](repeating: false, count: Dots.edgeCount)
    var owner = [Int](repeating: 0, count: Dots.boxCount)
    var firstToMove = true
    var lastEdge = -1
}

enum DotsRules {
    static func legalMoves(_ pos: DotsPosition) -> [Int] {
        result(pos) != .ongoing ? [] : (0..<Dots.edgeCount).filter { !pos.edges[$0] }
    }

    static func isLegal(_ pos: DotsPosition, _ edge: Int) -> Bool {
        edge >= 0 && edge < Dots.edgeCount && !pos.edges[edge] && result(pos) == .ongoing
    }

    /// Draws `edge` for the side to move; completing a box takes it and keeps the turn.
    static func apply(_ pos: DotsPosition, _ edge: Int) -> DotsPosition {
        precondition(edge >= 0 && edge < Dots.edgeCount && !pos.edges[edge], "bad edge")
        var next = pos
        next.edges[edge] = true
        var took = false
        for b in Dots.boxesOfEdge[edge] where Dots.boxEdges(b).allSatisfy({ next.edges[$0] }) {
            next.owner[b] = pos.firstToMove ? 1 : 2
            took = true
        }
        next.firstToMove = took ? pos.firstToMove : !pos.firstToMove
        next.lastEdge = edge
        return next
    }

    static func score(_ pos: DotsPosition, first: Bool) -> Int {
        pos.owner.filter { $0 == (first ? 1 : 2) }.count
    }

    static func result(_ pos: DotsPosition) -> DotsResult {
        if pos.owner.contains(0) { return .ongoing }
        let a = score(pos, first: true)
        let b = score(pos, first: false)
        return a > b ? .firstWins : (b > a ? .secondWins : .draw)
    }

    /// How many sides of `box` are drawn.
    static func sides(_ edges: [Bool], _ box: Int) -> Int { Dots.boxEdges(box).filter { edges[$0] }.count }

    /// True if drawing `edge` would complete at least one box.
    static func completesBox(_ edges: [Bool], _ edge: Int) -> Bool { Dots.boxesOfEdge[edge].contains { sides(edges, $0) == 3 } }

    /// True if drawing `edge` would leave some box with three sides (a gift to the other player).
    static func givesBoxAway(_ edges: [Bool], _ edge: Int) -> Bool {
        !completesBox(edges, edge) && Dots.boxesOfEdge[edge].contains { sides(edges, $0) == 2 }
    }

    static func edgeMask(_ edges: [Bool]) -> UInt64 {
        var m: UInt64 = 0
        for i in 0..<Dots.edgeCount where edges[i] { m |= (1 << UInt64(i)) }
        return m
    }
}

/// The computer player. EASY takes a box when it sees one most of the time and
/// otherwise plays at random. MEDIUM always takes boxes and avoids giving them
/// away while it can. HARD does the same, gives away as little as possible when
/// it must, and once 18 or fewer edges are left it solves the rest of the game
/// exactly, so it plays the real chain endgame perfectly.
enum DotsBot {
    private static let exactLimit = 18

    static func chooseMove(_ pos: DotsPosition, difficulty: String) -> Int? {
        let moves = DotsRules.legalMoves(pos)
        if moves.isEmpty { return nil }
        let takes = moves.filter { DotsRules.completesBox(pos.edges, $0) }
        if difficulty == "EASY" {
            return (!takes.isEmpty && Int.random(in: 0..<100) < 70) ? takes.randomElement() : moves.randomElement()
        }
        if difficulty == "HARD" && moves.count <= exactLimit { return exactBest(pos.edges, moves) }
        if !takes.isEmpty { return takes.randomElement() }
        let safe = moves.filter { !DotsRules.givesBoxAway(pos.edges, $0) }
        if !safe.isEmpty { return safe.randomElement() }
        if difficulty == "MEDIUM" { return moves.randomElement() }
        // Every move gives something away: give the least (the opponent takes greedily).
        return moves.min { giftSize(pos, $0) < giftSize(pos, $1) }
    }

    // Boxes the other player could grab in a row after `edge`, taking greedily.
    private static func giftSize(_ pos: DotsPosition, _ edge: Int) -> Int {
        var edges = pos.edges
        edges[edge] = true
        var taken = 0
        while let next = (0..<Dots.edgeCount).first(where: { !edges[$0] && DotsRules.completesBox(edges, $0) }) {
            for b in Dots.boxesOfEdge[next] where DotsRules.sides(edges, b) == 3 { taken += 1 }
            edges[next] = true
        }
        return taken
    }

    private static func exactBest(_ start: [Bool], _ moves: [Int]) -> Int {
        var edges = start
        var memo: [UInt64: Int] = [:]
        var best = moves[0]
        var bestValue = Int.min
        for m in moves {
            let v = valueAfter(&edges, m, &memo)
            if v > bestValue { bestValue = v; best = m }
        }
        return best
    }

    // Value (boxes gained minus boxes lost from now on) for the player who just drew `edge`.
    private static func valueAfter(_ edges: inout [Bool], _ edge: Int, _ memo: inout [UInt64: Int]) -> Int {
        let gained = Dots.boxesOfEdge[edge].filter { DotsRules.sides(edges, $0) == 3 }.count
        edges[edge] = true
        let rest = valueToMove(&edges, &memo)
        edges[edge] = false
        // Completing a box keeps the turn, so what follows is also this player's.
        return gained > 0 ? gained + rest : -rest
    }

    // Best value for whoever is to move with this set of edges drawn.
    private static func valueToMove(_ edges: inout [Bool], _ memo: inout [UInt64: Int]) -> Int {
        let key = DotsRules.edgeMask(edges)
        if let v = memo[key] { return v }
        var best = Int.min
        for e in 0..<Dots.edgeCount where !edges[e] {
            let v = valueAfter(&edges, e, &memo)
            if v > best { best = v }
        }
        let result = best == Int.min ? 0 : best
        memo[key] = result
        return result
    }

    /// Exposed for tests: the exact value for the side to move.
    static func exactValue(_ pos: DotsPosition) -> Int {
        var edges = pos.edges
        var memo: [UInt64: Int] = [:]
        return valueToMove(&edges, &memo)
    }
}
