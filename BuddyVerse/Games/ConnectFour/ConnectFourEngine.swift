import Foundation

// Mirrors ConnectFourEngine.kt: the rules of Connect Four and a small
// alpha-beta bot, written from scratch. Foundation only, so the logic tests run
// without a simulator.
//
// Board: 7 columns by 6 rows, cell index = row * 7 + col with row 0 at the TOP,
// so a dropped disc lands in the lowest empty row of its column. Cell values:
// 0 empty, 1 Red (moves first), 2 Yellow.

enum ConnectFour {
    static let cols = 7
    static let rows = 6
    static let cellCount = 42
}

enum ConnectFourResult { case ongoing, redWins, yellowWins, draw }

struct ConnectFourPosition {
    var cells = [Int](repeating: 0, count: ConnectFour.cellCount)
    var redToMove = true
    /// Index of the disc dropped last, or -1 at the start; the only place a new four can appear.
    var lastIndex = -1
}

enum ConnectFourRules {
    private static let order = [3, 2, 4, 1, 5, 0, 6]
    private static let dirs = [(0, 1), (1, 0), (1, 1), (1, -1)]

    /// Columns that still have room, centre first.
    static func legalMoves(_ pos: ConnectFourPosition) -> [Int] {
        if result(pos) != .ongoing { return [] }
        return order.filter { pos.cells[$0] == 0 }
    }

    static func isLegal(_ pos: ConnectFourPosition, _ col: Int) -> Bool {
        col >= 0 && col < ConnectFour.cols && legalMoves(pos).contains(col)
    }

    /// The row a disc dropped in `col` would land on, or -1 if the column is full.
    static func landingRow(_ cells: [Int], _ col: Int) -> Int {
        var r = ConnectFour.rows - 1
        while r >= 0 {
            if cells[r * ConnectFour.cols + col] == 0 { return r }
            r -= 1
        }
        return -1
    }

    /// Drops a disc for the side to move. The move must be legal.
    static func drop(_ pos: ConnectFourPosition, _ col: Int) -> ConnectFourPosition {
        let row = landingRow(pos.cells, col)
        precondition(row >= 0, "column full")
        var next = pos
        let idx = row * ConnectFour.cols + col
        next.cells[idx] = pos.redToMove ? 1 : 2
        next.redToMove = !pos.redToMove
        next.lastIndex = idx
        return next
    }

    /// The four-or-more run through the last disc, as cell indexes, or empty if there is none.
    static func winningCells(_ pos: ConnectFourPosition) -> Set<Int> {
        pos.lastIndex < 0 ? [] : runThrough(pos.cells, pos.lastIndex)
    }

    static func result(_ pos: ConnectFourPosition) -> ConnectFourResult {
        if !winningCells(pos).isEmpty {
            return pos.cells[pos.lastIndex] == 1 ? .redWins : .yellowWins
        }
        return pos.cells.contains(0) ? .ongoing : .draw
    }

    static func count(_ pos: ConnectFourPosition, red: Bool) -> Int {
        pos.cells.filter { $0 == (red ? 1 : 2) }.count
    }

    /// Number of move sequences of exactly `depth` discs, a won game not being continued (for tests).
    static func perft(_ pos: ConnectFourPosition, depth: Int) -> Int {
        if depth == 0 { return 1 }
        var total = 0
        for c in legalMoves(pos) { total += perft(drop(pos, c), depth: depth - 1) }
        return total
    }

    static func runThrough(_ cells: [Int], _ idx: Int) -> Set<Int> {
        let me = cells[idx]
        if me == 0 { return [] }
        let r0 = idx / ConnectFour.cols
        let c0 = idx % ConnectFour.cols
        for d in dirs {
            var line = [idx]
            for sign in [1, -1] {
                var r = r0 + sign * d.0
                var c = c0 + sign * d.1
                while r >= 0 && r < ConnectFour.rows && c >= 0 && c < ConnectFour.cols && cells[r * ConnectFour.cols + c] == me {
                    line.append(r * ConnectFour.cols + c)
                    r += sign * d.0
                    c += sign * d.1
                }
            }
            if line.count >= 4 { return Set(line) }
        }
        return []
    }
}

/// The computer player: alpha-beta search; EASY looks 2 discs ahead (and sometimes plays a random column), MEDIUM 4, HARD 7.
enum ConnectFourBot {
    private static let win = 100000
    private static let order = [3, 2, 4, 1, 5, 0, 6]

    static func chooseMove(_ pos: ConnectFourPosition, difficulty: String) -> Int? {
        let moves = ConnectFourRules.legalMoves(pos)
        if moves.isEmpty { return nil }
        if difficulty == "EASY" && Int.random(in: 0..<100) < 25 { return moves.randomElement() }
        let depth = difficulty == "HARD" ? 7 : (difficulty == "MEDIUM" ? 4 : 2)
        var cells = pos.cells
        let me = pos.redToMove ? 1 : 2
        var best = moves[0]
        var bestScore = Int.min
        var alpha = -win * 2
        for c in moves {
            let idx = ConnectFourRules.landingRow(cells, c) * ConnectFour.cols + c
            cells[idx] = me
            let score = ConnectFourRules.runThrough(cells, idx).isEmpty
                ? -negamax(&cells, 3 - me, depth - 1, -win * 2, -alpha)
                : win + depth
            cells[idx] = 0
            if score > bestScore { bestScore = score; best = c }
            if score > alpha { alpha = score }
        }
        return best
    }

    // Score for the side `me` to move, assuming the previous disc did not already win.
    private static func negamax(_ cells: inout [Int], _ me: Int, _ depth: Int, _ alphaIn: Int, _ beta: Int) -> Int {
        if depth == 0 { return evaluate(cells, me) }
        var alpha = alphaIn
        var any = false
        var best = -win * 2
        for c in order {
            if cells[c] != 0 { continue }
            any = true
            let idx = ConnectFourRules.landingRow(cells, c) * ConnectFour.cols + c
            cells[idx] = me
            let score = ConnectFourRules.runThrough(cells, idx).isEmpty
                ? -negamax(&cells, 3 - me, depth - 1, -beta, -alpha)
                : win + depth
            cells[idx] = 0
            if score > best { best = score }
            if score > alpha { alpha = score }
            if alpha >= beta { break }
        }
        return any ? best : 0 // a full board is a draw
    }

    // Every window of four cells: mostly-mine windows are good, mostly-theirs are bad, centre discs help.
    private static func evaluate(_ cells: [Int], _ me: Int) -> Int {
        var score = 0
        for r in 0..<ConnectFour.rows {
            let v = cells[r * ConnectFour.cols + 3]
            if v == me { score += 3 } else if v != 0 { score -= 3 }
        }
        let dirs = [(0, 1), (1, 0), (1, 1), (1, -1)]
        for r in 0..<ConnectFour.rows {
            for c in 0..<ConnectFour.cols {
                for d in dirs {
                    let er = r + 3 * d.0
                    let ec = c + 3 * d.1
                    if er < 0 || er >= ConnectFour.rows || ec < 0 || ec >= ConnectFour.cols { continue }
                    var mine = 0, theirs = 0
                    for k in 0...3 {
                        let v = cells[(r + k * d.0) * ConnectFour.cols + c + k * d.1]
                        if v == me { mine += 1 } else if v != 0 { theirs += 1 }
                    }
                    if theirs == 0 { score += mine == 3 ? 6 : (mine == 2 ? 2 : 0) }
                    else if mine == 0 { score -= theirs == 3 ? 6 : (theirs == 2 ? 2 : 0) }
                }
            }
        }
        return score
    }
}
