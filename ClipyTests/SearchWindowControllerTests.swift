//
//  SearchWindowControllerTests.swift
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
final class SearchWindowControllerTests {
    let historyRepository = PasteboardHistoryRepository()
    let snippetRepository = SnippetRepository()
    var pastedKinds = [SearchResultItem.Kind]()
    lazy var controller = SearchWindowController { [unowned self] in pastedKinds.append($0) }

    init() {
        _ = NSApplication.shared
        @Shared(.reordersClipsAfterPasting) var reordersClipsAfterPasting
        $reordersClipsAfterPasting.withLock { $0 = true }
    }

    // MARK: - Panel
    @Test
    func panelKeepsFrontmostAppActive() {
        let panel = controller.panel

        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(panel.level == .floating)
        #expect(panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]))
    }

    @Test
    func showListsRecentHistoryAndSelectsFirstRow() {
        saveHistory("Old", updateAt: 1)
        saveHistory("New", updateAt: 2)

        controller.show()
        defer { controller.close() }

        #expect(controller.panel.isVisible)
        #expect(controller.results.map(\.title) == ["New", "Old"])
        #expect(controller.tableView.selectedRow == 0)
        #expect(isSearchFieldFocused)
    }

    @Test
    func showClearsPreviousQuery() {
        saveHistory("Item", updateAt: 1)
        controller.show()
        defer { controller.close() }
        type("zzz")
        controller.close()

        controller.show()

        #expect(controller.searchField.stringValue.isEmpty)
        #expect(controller.results.map(\.title) == ["Item"])
    }

    @Test(.timeLimit(.minutes(1)))
    func typingSearchesAfterShortDelay() async throws {
        saveHistory("apple", updateAt: 1)
        saveHistory("banana", updateAt: 2)
        // The window is not shown, so it cannot close by losing focus while the test waits.
        controller.search("")

        type("ban")
        #expect(controller.results.count == 2)

        try await waitUntil { self.controller.results.count == 1 }
        #expect(controller.results.map(\.title) == ["banana"])
    }

    // MARK: - Keyboard in the search field
    @Test
    func arrowKeysMoveSelectionWithinResults() {
        (1...3).forEach { saveHistory("Item \($0)", updateAt: $0) }
        controller.show()
        defer { controller.close() }

        command(#selector(NSResponder.moveDown(_:)))
        command(#selector(NSResponder.moveDown(_:)))
        #expect(controller.tableView.selectedRow == 2)

        command(#selector(NSResponder.moveDown(_:)))
        #expect(controller.tableView.selectedRow == 2)

        command(#selector(NSResponder.moveUp(_:)))
        command(#selector(NSResponder.moveUp(_:)))
        command(#selector(NSResponder.moveUp(_:)))
        #expect(controller.tableView.selectedRow == 0)
    }

    @Test
    func returnPastesSelectedHistoryAndCloses() throws {
        let old = saveHistory("Old", updateAt: 1)
        saveHistory("New", updateAt: 2)
        controller.show()
        defer { controller.close() }
        command(#selector(NSResponder.moveDown(_:)))

        command(#selector(NSResponder.insertNewline(_:)))

        #expect(pastedKinds == [.history(old)])
        #expect(!controller.panel.isVisible)
    }

    @Test
    func returnPastesSnippet() throws {
        let snippet = try #require(insertSnippet(title: "Greeting", content: "Hello"))
        controller.show()
        defer { controller.close() }
        type("greeting")
        command(#selector(NSResponder.insertNewline(_:)))

        #expect(pastedKinds == [.snippet(snippet.id)])
    }

    @Test
    func returnRightAfterTypingUsesLatestQuery() {
        saveHistory("apple", updateAt: 1)
        saveHistory("banana", updateAt: 2)
        let cherry = saveHistory("cherry", updateAt: 0)
        controller.show()
        defer { controller.close() }

        // Return arrives before the debounced search runs.
        type("cherry")
        command(#selector(NSResponder.insertNewline(_:)))

        #expect(pastedKinds == [.history(cherry)])
    }

    @Test
    func returnWithoutResultsDoesNotPaste() {
        saveHistory("Item", updateAt: 1)
        controller.show()
        defer { controller.close() }
        type("zzz")

        command(#selector(NSResponder.insertNewline(_:)))

        #expect(pastedKinds.isEmpty)
        #expect(controller.panel.isVisible)
    }

    @Test
    func escapeClosesWithoutPasting() {
        saveHistory("Item", updateAt: 1)
        controller.show()
        defer { controller.close() }

        command(#selector(NSResponder.cancelOperation(_:)))

        #expect(!controller.panel.isVisible)
        #expect(pastedKinds.isEmpty)
    }

    @Test
    func losingFocusCloses() {
        saveHistory("Item", updateAt: 1)
        controller.show()
        defer { controller.close() }

        controller.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))

        #expect(!controller.panel.isVisible)
        #expect(!controller.previewPanel.isVisible)
    }

    @Test
    func tabMovesFocusBetweenFieldAndList() throws {
        saveHistory("Item", updateAt: 1)
        controller.show()
        defer { controller.close() }

        command(#selector(NSResponder.insertTab(_:)))
        #expect(controller.panel.firstResponder === controller.tableView)

        controller.tableView.keyDown(with: try key("\t", keyCode: 48))
        #expect(isSearchFieldFocused)
    }

    @Test
    func tabWithoutResultsKeepsFocusInField() {
        controller.show()
        defer { controller.close() }

        command(#selector(NSResponder.insertTab(_:)))

        #expect(isSearchFieldFocused)
    }

    // MARK: - Keyboard in the list
    @Test
    func returnInListPastes() throws {
        let item = saveHistory("Item", updateAt: 1)
        controller.show()
        defer { controller.close() }
        command(#selector(NSResponder.insertTab(_:)))

        controller.tableView.keyDown(with: try key("\r", keyCode: 36))

        #expect(pastedKinds == [.history(item)])
    }

    @Test
    func escapeInListCloses() throws {
        saveHistory("Item", updateAt: 1)
        controller.show()
        defer { controller.close() }
        command(#selector(NSResponder.insertTab(_:)))

        controller.tableView.keyDown(with: try key("\u{1B}", keyCode: 53))

        #expect(!controller.panel.isVisible)
    }

    @Test(arguments: [
        ("\u{7F}", UInt16(51)),
        (String(Character(UnicodeScalar(UInt32(NSDeleteFunctionKey))!)), UInt16(117))
    ])
    func deleteRemovesHistoryAndSelectsNextRow(characters: String, keyCode: UInt16) throws {
        (1...3).forEach { saveHistory("Item \($0)", updateAt: $0) }
        controller.show()
        defer { controller.close() }
        command(#selector(NSResponder.moveDown(_:)))
        command(#selector(NSResponder.insertTab(_:)))

        controller.tableView.keyDown(with: try key(characters, keyCode: keyCode))

        #expect(controller.results.map(\.title) == ["Item 3", "Item 1"])
        #expect(controller.tableView.selectedRow == 1)
        #expect(historyRepository.fetchHistoryID(contentHash: content("Item 2").hash) == nil)
    }

    @Test
    func deletingLastResultReturnsFocusToField() throws {
        saveHistory("Item", updateAt: 1)
        controller.show()
        defer { controller.close() }
        command(#selector(NSResponder.insertTab(_:)))

        controller.tableView.keyDown(with: try key("\u{7F}", keyCode: 51))

        #expect(controller.results.isEmpty)
        #expect(isSearchFieldFocused)
    }

    @Test
    func deleteKeepsSnippets() throws {
        _ = try #require(insertSnippet(title: "Greeting", content: "Hello"))
        controller.show()
        defer { controller.close() }
        type("greeting")
        controller.flushPendingSearch()
        command(#selector(NSResponder.insertTab(_:)))

        controller.tableView.keyDown(with: try key("\u{7F}", keyCode: 51))

        #expect(controller.results.map(\.title) == ["Greeting"])
    }

    // MARK: - Preview
    @Test
    func previewShowsForMultilineTextOnly() {
        saveHistory("Short", updateAt: 1)
        saveHistory("first line\nsecond line", updateAt: 2)
        controller.show()
        defer { controller.close() }

        #expect(controller.previewPanel.isVisible)

        command(#selector(NSResponder.moveDown(_:)))
        #expect(!controller.previewPanel.isVisible)
    }
}

// MARK: - Helpers
private extension SearchWindowControllerTests {
    var isSearchFieldFocused: Bool {
        (controller.panel.firstResponder as? NSText)?.delegate === controller.searchField
    }

    func content(_ string: String) -> PasteboardContent {
        PasteboardContent(assets: [.init(type: .string, data: Data(string.utf8))])!
    }

    @discardableResult
    func saveHistory(_ string: String, updateAt: Int) -> PasteboardHistory.ID {
        let content = content(string)
        let id = PasteboardHistory.ID(rawValue: content.hash)
        historyRepository.save(id: id, content: content, updateAt: updateAt)
        return id
    }

    func insertSnippet(title: String, content: String) -> Snippet? {
        snippetRepository.insertFolders([.init(title: "Folder", snippets: [.init(title: title, content: content)])])?
            .first?.snippets.first
    }

    /// Types text into the search field in the same way as the field editor does.
    func type(_ text: String) {
        controller.searchField.stringValue = text
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: controller.searchField))
    }

    /// Sends a key binding command from the search field, such as an arrow key or Return.
    func command(_ selector: Selector) {
        _ = controller.control(controller.searchField, textView: NSTextView(), doCommandBy: selector)
    }

    func key(_ characters: String, keyCode: UInt16) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: controller.panel.windowNumber,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        ))
    }
}
