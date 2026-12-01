import XCTest

/// The Kindness pools must hold the "100+" the Welcome cards promise and match the formats the screens expect -
/// the same checks as Android's KindnessContentTest.
final class KindnessContentTests: XCTestCase {
    func testEveryPoolHasAtLeast100Items() {
        XCTAssertGreaterThanOrEqual(KindnessContent.jokes.count, 100)
        XCTAssertGreaterThanOrEqual(KindnessContent.riddles.count, 100)
        XCTAssertGreaterThanOrEqual(KindnessContent.trivia.count, 100)
        XCTAssertGreaterThanOrEqual(KindnessContent.starters.count, 100)
    }

    func testNothingIsRepeatedInsideAPool() {
        XCTAssertEqual(KindnessContent.jokes.count, Set(KindnessContent.jokes).count)
        XCTAssertEqual(KindnessContent.riddles.count, Set(KindnessContent.riddles.map { $0.0 }).count)
        XCTAssertEqual(KindnessContent.riddles.count, Set(KindnessContent.riddles.map { $0.1 }).count)
        XCTAssertEqual(KindnessContent.trivia.count, Set(KindnessContent.trivia.map { $0.question }).count)
        XCTAssertEqual(KindnessContent.starters.count, Set(KindnessContent.starters).count)
    }

    func testJokesSplitIntoASetupAndAPunchlineAtTheFirstQuestionMark() {
        for joke in KindnessContent.jokes {
            XCTAssertEqual(joke.filter { $0 == "?" }.count, 1, "exactly one question mark: \(joke)")
            let i = joke.firstIndex(of: "?")!
            XCTAssertGreaterThan(joke.distance(from: joke.startIndex, to: i), 5, joke)
            XCTAssertFalse(joke[joke.index(after: i)...].trimmingCharacters(in: .whitespaces).isEmpty, joke)
        }
    }

    func testEveryTriviaQuestionHasFourDistinctOptionsIncludingTheAnswer() {
        for t in KindnessContent.trivia {
            XCTAssertEqual(t.options.count, 4, t.question)
            XCTAssertEqual(Set(t.options).count, 4, t.question)
            XCTAssertTrue(t.options.contains(t.correct), t.question)
        }
    }

    func testRiddlesAndStartersAreNotBlankAndStartersAreSafeToSave() {
        for (q, a) in KindnessContent.riddles { XCTAssertFalse(q.isEmpty || a.isEmpty) }
        for s in KindnessContent.starters { XCTAssertFalse(s.isEmpty || s.contains("|||")) }
    }

    func testNoStrayPlaceholdersOrTrailingSpaces() {
        var all = KindnessContent.jokes
        for (q, a) in KindnessContent.riddles { all += [q, a] }
        for t in KindnessContent.trivia { all += [t.question] + t.options }
        all += KindnessContent.starters
        for s in all {
            XCTAssertEqual(s.trimmingCharacters(in: .whitespaces), s, "no leading or trailing spaces: '\(s)'")
            XCTAssertFalse(s.contains("TODO") || s.contains("XXX"), s)
        }
    }
}
