import Foundation

/// Mirrors ConnectFourOnline.kt: the text messages two phones send each other
/// during an online Connect Four game. Every message is "<round>:<kind>[:details]":
///   - "<round>:MOVE:<col>"  drop a disc in column 0..6
///   - "<round>:RESIGN"      the sender gives up
///   - "<round>:RESET"       start a new game (round + 1); only believed if the game is over or this player agreed
///   - "<round>:NEWGAME" / "NEWNO"  propose a new game mid-game / turn it down
/// Seat (round % 2) plays Red and drops first, so the colours swap every game;
/// seat 0 is the host on both phones. Must stay identical to Android.
enum ConnectFourWireMessage: Equatable {
    case move(round: Int, col: Int)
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

enum ConnectFourWire {
    static func move(_ round: Int, _ col: Int) -> String { "\(round):MOVE:\(col)" }
    static func resign(_ round: Int) -> String { "\(round):RESIGN" }
    static func reset(_ round: Int) -> String { "\(round):RESET" }
    static func newGameOffer(_ round: Int) -> String { "\(round):NEWGAME" }
    static func newGameDecline(_ round: Int) -> String { "\(round):NEWNO" }

    static func parse(_ raw: String) -> ConnectFourWireMessage? {
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard let first = parts.first, let round = Int(first), round >= 0, parts.count >= 2 else { return nil }
        switch parts[1] {
        case "RESIGN": return parts.count == 2 ? .resign(round: round) : nil
        case "RESET": return parts.count == 2 ? .reset(round: round) : nil
        case "NEWGAME": return parts.count == 2 ? .newGameOffer(round: round) : nil
        case "NEWNO": return parts.count == 2 ? .newGameDecline(round: round) : nil
        case "MOVE":
            guard parts.count == 3, let col = Int(parts[2]), String(col) == parts[2], col >= 0, col < ConnectFour.cols else { return nil }
            return .move(round: round, col: col)
        default: return nil
        }
    }

    static func redSeat(_ round: Int) -> Int { round % 2 }
    static func seatToMove(_ pos: ConnectFourPosition, round: Int) -> Int { pos.redToMove ? redSeat(round) : 1 - redSeat(round) }
    static func acceptableResetRound(current: Int, received: Int) -> Bool { received >= current + 1 && received <= current + 3 }
}
