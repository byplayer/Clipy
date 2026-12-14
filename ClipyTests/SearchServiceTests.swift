//
//  SearchServiceTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies
import DependenciesTestSupport
import Sharing
import SQLiteData
import Testing
@testable import Clipy

@MainActor
@Suite(
    .dependencies {
        try $0.bootstrapDatabase()
        $0.pasteboardHistoryRepository = PasteboardHistoryRepository()
        $0.snippetRepository = SnippetRepository()
    }
)
struct SearchServiceTests {
    let historyRepository = PasteboardHistoryRepository()
    let snippetRepository = SnippetRepository()
    let service = SearchService()

    @Test
    func emptyQueryReturnsRecentHistory() {
        setReordersClipsAfterPasting(true)
        saveHistory("Old", updateAt: 1)
        saveHistory("New", updateAt: 2)
        insertSnippets(folder: "Folder", snippets: [("Snippet", "Content")])

        #expect(service.search("").map(\.title) == ["New", "Old"])
        #expect(service.search("  ").map(\.title) == ["New", "Old"])
        #expect(service.search("", limit: 1).map(\.title) == ["New"])
    }

    @Test
    func equalScoresKeepMenuOrder() throws {
        setReordersClipsAfterPasting(true)
        saveHistory("apple pie", updateAt: 1)
        saveHistory("banana", updateAt: 2)
        saveHistory("green apple", updateAt: 3)
        insertSnippets(folder: "Fruits", snippets: [("Apple", "Red fruit"), ("Banana", "Yellow fruit")])

        let results = service.search("apple")

        // Each "apple" starts a word, so the scores are equal and the menu order is kept, history first.
        #expect(results.map(\.title) == ["green apple", "apple pie", "Apple"])
        let snippet = try #require(results.first { $0.title == "Apple" })
        #expect(snippet.detail == "Fruits")
        #expect(snippet.content == "Apple\nRed fruit")
        #expect(snippet.symbolName == "text.quote")
        guard case .snippet = snippet.kind else {
            Issue.record("Expected a snippet result")
            return
        }
    }

    @Test
    func multipleWordsMatchAllWords() {
        saveHistory("red apple", updateAt: 1)
        saveHistory("green apple", updateAt: 2)
        saveHistory("red cherry", updateAt: 3)

        #expect(service.search("apple red").map(\.title) == ["red apple"])
    }

    @Test
    func queryMatchesCharactersInOrder() {
        saveHistory("hello world", updateAt: 1)
        saveHistory("world hello", updateAt: 2)
        insertSnippets(folder: "Folder", snippets: [("Greeting", "Hi wide road")])

        // "world hello" has no "w" after the "h". The snippet content has a shorter gap, so it ranks first.
        #expect(service.search("hw").map(\.title) == ["Greeting", "hello world"])
    }

    @Test
    func resultsAreLimited() {
        (1...5).forEach { saveHistory("item \($0)", updateAt: $0) }
        insertSnippets(folder: "Folder", snippets: [("item snippet", "")])

        #expect(service.search("item", limit: 3).count == 3)
    }

    @Test
    func disabledSnippetsAreExcluded() throws {
        let folder = try #require(insertSnippets(folder: "Folder", snippets: [("Enabled", ""), ("Disabled", "")]).first)
        let disabled = try #require(folder.snippets.last)
        snippetRepository.updateSnippetIsEnabled(disabled.id, isEnabled: false)

        #expect(service.search("abled").map(\.title) == ["Enabled"])
    }

    @Test
    func historyTitleIsSingleLine() throws {
        saveHistory("  first line\nsecond\tline  ", updateAt: 1)

        let item = try #require(service.search("").first)

        #expect(item.title == "first line second line")
        #expect(item.content == "  first line\nsecond\tline  ")
        #expect(item.detail == nil)
    }

    @Test
    func historyWithoutTextUsesTypeName() throws {
        let image = try #require(PasteboardContent(assets: [.init(type: .tiff, data: Data([0x00]))]))
        historyRepository.save(id: PasteboardHistory.ID(rawValue: "image"), content: image, updateAt: 1)

        let item = try #require(service.search("").first)

        #expect(item.title == "(Image)")
        #expect(item.kind == .history(PasteboardHistory.ID(rawValue: "image")))
    }

    @Test
    func snippetWithoutTitleUsesContent() throws {
        insertSnippets(folder: "Folder", snippets: [("", "Snippet content\nsecond line")])

        let item = try #require(service.search("content").first)

        #expect(item.title == "Snippet content second line")
    }

    @Test
    func deleteHistory() throws {
        saveHistory("keep", updateAt: 1)
        saveHistory("delete", updateAt: 2)
        let item = try #require(service.search("delete").first)

        #expect(service.delete(item))
        #expect(service.search("").map(\.title) == ["keep"])
    }

    @Test
    func snippetsAreNotDeleted() throws {
        insertSnippets(folder: "Folder", snippets: [("Snippet", "Content")])
        let item = try #require(service.search("snippet").first)

        #expect(!service.delete(item))
        #expect(service.search("snippet").map(\.title) == ["Snippet"])
    }
}

// MARK: - Helpers
private extension SearchServiceTests {
    func setReordersClipsAfterPasting(_ value: Bool) {
        @Shared(.reordersClipsAfterPasting) var reordersClipsAfterPasting
        $reordersClipsAfterPasting.withLock { $0 = value }
    }

    func saveHistory(_ string: String, updateAt: Int) {
        let content = PasteboardContent(assets: [.init(type: .string, data: Data(string.utf8))])!
        historyRepository.save(id: PasteboardHistory.ID(rawValue: content.hash), content: content, updateAt: updateAt)
    }

    @discardableResult
    func insertSnippets(folder: String, snippets: [(title: String, content: String)]) -> [SnippetFolderDetail] {
        snippetRepository.insertFolders([
            .init(title: folder, snippets: snippets.map { .init(title: $0.title, content: $0.content) })
        ]) ?? []
    }
}
