import Foundation

/// Mirrors DotsOnline.kt: wire messages for online Dots and Boxes, "<round>:<kind>[:details]".
///   - "<round>:MOVE:<edge>"  draw edge 0...39 (a box-completing move is the same message; the sender simply moves again)
///   - "<round>:RESIGN", "<round>:RESET" (round + 1), "<round>:NEWGAME", "<round>:NEWNO"
/// Seat (round % 2) is the first player and moves first, so it swaps every game.
/// Must stay identical to Android.
enum DotsWireMessage: Equatable {
    case move(round: Int, edge: Int)
    case resign(round: Int)
    case reset(round: Int)
    case newGameOffer(round: Int)
    case newGameDecline(round: Int)

    var round: Int {
        switch self {
        case .move(let r, _), .resign(let r), .reset(let r), .newGameOffer(let r), .newGameDecline(let r): return r
        }
    }
}

enum DotsWire {
    static func move(_ round: Int, _ edge: Int) -> String { "\(round):MOVE:\(edge)" }
    static func resign(_ round: Int) -> String { "\(round):RESIGN" }
    static func reset(_ round: Int) -> String { "\(round):RESET" }
    static func newGameOffer(_ round: Int) -> String { "\(round):NEWGAME" }
    static func newGameDecline(_ round: Int) -> String { "\(round):NEWNO" }

    static func parse(_ raw: String) -> DotsWireMessage? {
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard let first = parts.first, let round = Int(first), round >= 0, parts.count >= 2 else { return nil }
        switch parts[1] {
        case "RESIGN": return parts.count == 2 ? .resign(round: round) : nil
        case "RESET": return parts.count == 2 ? .reset(round: round) : nil
        case "NEWGAME": return parts.count == 2 ? .newGameOffer(round: round) : nil
        case "NEWNO": return parts.count == 2 ? .newGameDecline(round: round) : nil
        case "MOVE":
            guard parts.count == 3, let e = Int(parts[2]), String(e) == parts[2], e >= 0, e < Dots.edgeCount else { return nil }
            return .move(round: round, edge: e)
        default: return nil
        }
    }

    static func firstSeat(_ round: Int) -> Int { round % 2 }
    static func seatToMove(_ pos: DotsPosition, round: Int) -> Int { pos.firstToMove ? firstSeat(round) : 1 - firstSeat(round) }
    static func acceptableResetRound(current: Int, received: Int) -> Bool { received >= current + 1 && received <= current + 3 }
}
