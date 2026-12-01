#!/bin/bash
# Runs the game-logic unit tests natively on this Mac, with no simulator: it copies the Foundation-only
# logic files and their XCTest files into a throwaway Swift package in a temp folder and runs `swift test`.
# (The full BuddyVerseTests target needs a simulator to run, which this project's rules don't allow
# unless the owner asks, so this is the way to run the rules/content tests.)
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PK="$(mktemp -d)/exptests"
mkdir -p "$PK/Sources/GameLogic" "$PK/Tests/GameLogicTests"
cat > "$PK/Package.swift" <<'PKG'
// swift-tools-version:5.5
import PackageDescription
let package = Package(
    name: "GameLogic",
    targets: [
        .target(name: "GameLogic"),
        .testTarget(name: "GameLogicTests", dependencies: ["GameLogic"])
    ]
)
PKG
for f in "$ROOT"/BuddyVerse/Games/Expedition/*.swift; do
  [ "$(basename "$f")" = "ExpeditionView.swift" ] && continue
  cp "$f" "$PK/Sources/GameLogic/"
done
cp "$ROOT"/BuddyVerse/Games/Checkers/CheckersEngine.swift "$ROOT"/BuddyVerse/Games/Checkers/CheckersOnline.swift "$PK/Sources/GameLogic/"
cp "$ROOT"/BuddyVerse/Games/ConnectFour/ConnectFourEngine.swift "$ROOT"/BuddyVerse/Games/ConnectFour/ConnectFourOnline.swift "$ROOT"/BuddyVerse/Games/Dots/DotsEngine.swift "$ROOT"/BuddyVerse/Games/Dots/DotsOnline.swift "$PK/Sources/GameLogic/"
cp "$ROOT"/BuddyVerse/Games/Kindness/KindnessContent.swift "$PK/Sources/GameLogic/"
for f in "$ROOT"/BuddyVerseTests/Expedition*Tests.swift "$ROOT"/BuddyVerseTests/CheckersTests.swift "$ROOT"/BuddyVerseTests/ConnectFourTests.swift "$ROOT"/BuddyVerseTests/DotsTests.swift "$ROOT"/BuddyVerseTests/KindnessContentTests.swift; do
  { echo "@testable import GameLogic"; cat "$f"; } > "$PK/Tests/GameLogicTests/$(basename "$f")"
done
cd "$PK" && swift test $SWIFT_TEST_ARGS 2>&1 | grep -E "error:|Executed|failed|passed|Test Suite .All" | tail -12
