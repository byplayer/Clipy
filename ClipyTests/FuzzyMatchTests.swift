//
//  FuzzyMatchTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import Testing
@testable import Clipy

struct FuzzyMatchTests {
    // MARK: - Basic matching
    @Test
    func exactMatch() throws {
        let result = try #require(FuzzyMatch.match("hello", in: "hello"))

        #expect(result.score > 50)
        #expect(result.matchedIndices == [0, 1, 2, 3, 4])
    }

    @Test
    func matchesCharactersInOrder() throws {
        let result = try #require(FuzzyMatch.match("hwr", in: "hello world"))

        #expect(result.matchedIndices.first == 0)
    }

    @Test(arguments: [
        ("xyz", "hello world"),
        ("", "hello"),
        ("   ", "hello"),
        ("hello", ""),
        ("ba", "ab")
    ])
    func noMatch(query: String, target: String) {
        #expect(FuzzyMatch.match(query, in: target) == nil)
    }

    @Test
    func matchesJapanese() throws {
        let result = try #require(FuzzyMatch.match("こん", in: "こんにちは"))

        #expect(result.matchedIndices == [0, 1])
    }

    @Test
    func onlyLeadingCharactersAreMatched() {
        let target = String(repeating: "a", count: FuzzyMatch.maximumTargetLength) + "z"

        #expect(FuzzyMatch.match("z", in: target) == nil)
    }

    // MARK: - Smart case
    @Test
    func lowercaseQueryIgnoresCase() throws {
        let result = try #require(FuzzyMatch.match("abc", in: "ABC"))

        #expect(result.matchedIndices == [0, 1, 2])
    }

    @Test
    func uppercaseQueryMatchesCase() {
        #expect(FuzzyMatch.match("Abc", in: "Abc") != nil)
        #expect(FuzzyMatch.match("Abc", in: "abc") == nil)
        #expect(FuzzyMatch.match("FooBar", in: "foobar") == nil)
    }

    // MARK: - Scoring
    @Test
    func consecutiveMatchScoresHigher() throws {
        let consecutive = try #require(FuzzyMatch.match("hel", in: "hello"))
        let scattered = try #require(FuzzyMatch.match("hlo", in: "hello"))

        #expect(consecutive.score > scattered.score)
    }

    @Test
    func prefixMatchScoresHigher() throws {
        let prefix = try #require(FuzzyMatch.match("he", in: "hello"))
        let inner = try #require(FuzzyMatch.match("he", in: "xhello"))

        #expect(prefix.score > inner.score)
    }

    @Test
    func closerMatchScoresHigher() throws {
        let close = try #require(FuzzyMatch.match("ab", in: "aXb"))
        let far = try #require(FuzzyMatch.match("ab", in: "aXXXXXb"))

        #expect(close.score > far.score)
    }

    @Test
    func camelCaseHumpScoresHigher() throws {
        let camelCase = try #require(FuzzyMatch.match("fb", in: "fooBar"))
        let plain = try #require(FuzzyMatch.match("fb", in: "foobxr"))

        #expect(camelCase.score > plain.score)
    }

    @Test(arguments: [
        ("hw", "hello world", [0, 6]),
        ("fb", "foo/bar", [0, 4]),
        ("fb", "foo-bar", [0, 4]),
        ("fb", "foo_bar", [0, 4])
    ])
    func prefersWordBoundary(query: String, target: String, indices: [Int]) throws {
        #expect(try #require(FuzzyMatch.match(query, in: target)).matchedIndices == indices)
    }

    @Test
    func prefersBestAlignment() throws {
        #expect(try #require(FuzzyMatch.match("abc", in: "aXbc")).matchedIndices == [0, 2, 3])
        #expect(try #require(FuzzyMatch.match("ab", in: "xxab")).matchedIndices == [2, 3])
    }

    // MARK: - Multiple words
    @Test
    func allWordsMustMatchInAnyOrder() throws {
        let url = "https://example.com/abc/zzzz-ddee"
        let single = try #require(FuzzyMatch.match("example", in: url))
        let multiple = try #require(FuzzyMatch.match("zz   example", in: url))

        #expect(multiple.score > single.score)
        #expect(FuzzyMatch.match("example xyz", in: url) == nil)
    }
}
