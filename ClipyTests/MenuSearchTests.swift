//
//  MenuSearchTests.swift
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
import SQLiteData
import Testing
@testable import Clipy

@MainActor
@Suite(.dependencies { try $0.bootstrapDatabase() })
struct MenuSearchTests {
    let historyRepository = PasteboardHistoryRepository()
    let snippetRepository = SnippetRepository()

    // MARK: - Ranking
    @Test
    func matchesCharactersInOrder() {
        saveHistory("git checkout main", updateAt: 1)
        saveHistory("git status", updateAt: 2)

        #expect(historyTitles("gco") == ["git checkout main"])
    }

    @Test
    func betterMatchesComeBeforeNewerOnes() {
        saveHistory("git checkout", updateAt: 1)
        saveHistory("logic hidden echo", updateAt: 2)

        #expect(historyTitles("gch") == ["git checkout", "logic hidden echo"])
    }

    @Test
    func equalScoresKeepMenuOrder() {
        saveHistory("apple pie", updateAt: 1)
        saveHistory("green apple", updateAt: 2)

        #expect(historyTitles("apple") == ["green apple", "apple pie"])
    }

    @Test
    func everyWordMustMatch() {
        saveHistory("red apple", updateAt: 1)
        saveHistory("green apple", updateAt: 2)

        #expect(historyTitles("apple red") == ["red apple"])
        #expect(historyTitles("  ").isEmpty)
    }

    @Test
    func directMatchesComeBeforeFolderMatchesWithTheSameScore() {
        insertSnippets(folder: "Work", [("Address", "Tokyo")])
        insertSnippets(folder: "Home", [("Work", "Osaka")])

        #expect(search("work").snippets.map(\.snippet.title) == ["Work", "Address"])
    }

    @Test
    func wordsCanMatchFolderAndSnippet() {
        insertSnippets(folder: "Work", [("Address", "Tokyo"), ("Phone", "000")])

        #expect(search("work addr").snippets.map(\.snippet.title) == ["Address"])
    }

    // MARK: - Limit
    @Test
    func limitIsSharedByScore() {
        (1...3).forEach { saveHistory("s n i p \($0)", updateAt: $0) }
        insertSnippets(folder: "Folder", [("snip", "")])

        let results = search("snip", limit: 2)

        // The best match is kept even though there are enough histories to fill the limit.
        #expect(results.snippets.map(\.snippet.title) == ["snip"])
        #expect(results.histories.map(\.history.title) == ["s n i p 3"])
    }

    // MARK: - Exact matches that fuzzy matching misses
    @Test
    func textBeyondFuzzyTargetLengthIsFound() {
        let long = String(repeating: "-", count: FuzzyMatch.maximumTargetLength) + "needle"
        saveHistory(long, updateAt: 2)
        saveHistory("needle", updateAt: 1)

        #expect(historyTitles("needle") == ["needle", long])
        #expect(historyTitles("needle", limit: 1) == ["needle"])
    }

    @Test
    func uppercaseQueryPrefersSameCase() {
        saveHistory("Readme", updateAt: 1)
        saveHistory("readme", updateAt: 2)

        #expect(historyTitles("Readme") == ["Readme", "readme"])
    }

    // MARK: - Scope
    @Test
    func scopeLimitsResults() throws {
        saveHistory("item history", updateAt: 1)
        let folder = try #require(insertSnippets(folder: "A", [("item a", "")]).first)
        insertSnippets(folder: "B", [("item b", "")])

        let history = search("item", scope: .menu(.history))
        #expect(history.histories.count == 1)
        #expect(history.snippets.isEmpty)

        let snippet = search("item", scope: .menu(.snippet))
        #expect(snippet.histories.isEmpty)
        #expect(snippet.snippets.map(\.snippet.title) == ["item a", "item b"])

        let folderOnly = search("item", scope: .snippetFolder(folder.folder.id))
        #expect(folderOnly.histories.isEmpty)
        #expect(folderOnly.snippets.map(\.snippet.title) == ["item a"])
    }

    @Test
    func disabledSnippetsAndFoldersAreExcluded() throws {
        let folder = try #require(insertSnippets(folder: "A", [("item on", ""), ("item off", "")]).first)
        let disabled = try #require(folder.snippets.last)
        snippetRepository.updateSnippetIsEnabled(disabled.id, isEnabled: false)
        let disabledFolder = try #require(insertSnippets(folder: "B", [("item b", "")]).first)
        snippetRepository.updateFolderIsEnabled(disabledFolder.folder.id, isEnabled: false)

        #expect(search("item").snippets.map(\.snippet.title) == ["item on"])
    }

    // MARK: - Images
    @Test
    func imagesMatchRecognizedTextAndIncludeThumbnails() throws {
        let id = PasteboardHistory.ID(rawValue: "image")
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.red.setFill()
            rect.fill()
            return true
        }
        let data = try #require(image.tiffRepresentation)
        let content = try #require(PasteboardContent(assets: [.init(type: .tiff, data: data)]))
        historyRepository.save(id: id, content: content, updateAt: 1)
        historyRepository.updateOCRText(id: id, ocrText: "Invoice total")
        let expected = historyRepository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: true, limit: 1)
        #expect(expected.first?.thumbnailAsset != nil)

        #expect(search("invtot", includesThumbnailAsset: true).histories == expected)
        #expect(search("invtot").histories.map(\.thumbnailAsset) == [nil])
    }
}

// MARK: - Helpers
private extension MenuSearchTests {
    func search(
        _ query: String,
        scope: MenuSearchScope = .menu(.main),
        includesThumbnailAsset: Bool = false,
        limit: Int = 15
    ) -> (histories: [PasteboardHistoryDetail], snippets: [SnippetSearchResult]) {
        MenuSearch(pasteboardHistoryRepository: historyRepository, snippetRepository: snippetRepository).search(
            query, scope: scope, sortsByCreatedAt: false, includesThumbnailAsset: includesThumbnailAsset, limit: limit
        )
    }

    func historyTitles(_ query: String, limit: Int = 15) -> [String] {
        search(query, limit: limit).histories.map(\.history.title)
    }

    func saveHistory(_ string: String, updateAt: Int) {
        let content = PasteboardContent(assets: [.init(type: .string, data: Data(string.utf8))])!
        historyRepository.save(id: PasteboardHistory.ID(rawValue: content.hash), content: content, updateAt: updateAt)
    }

    @discardableResult
    func insertSnippets(folder: String, _ snippets: [(title: String, content: String)]) -> [SnippetFolderDetail] {
        snippetRepository.insertFolders([
            .init(title: folder, snippets: snippets.map { .init(title: $0.title, content: $0.content) })
        ]) ?? []
    }
}
