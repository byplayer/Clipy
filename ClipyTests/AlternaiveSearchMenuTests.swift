//
//  AlternaiveSearchMenuTests.swift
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
    .serialized,
    .dependencies {
        try $0.bootstrapDatabase()
        // SwiftUI starts searches outside the test's task, so the repositories must keep the test database.
        let database = $0.defaultDatabase
        $0.pasteboardHistoryRepository = withDependencies { $0.defaultDatabase = database } operation: {
            PasteboardHistoryRepository()
        }
        $0.snippetRepository = withDependencies { $0.defaultDatabase = database } operation: { SnippetRepository() }
        $0.continuousClock = ContinuousClock()
    }
)
struct AlternaiveSearchMenuTests {
    private let repository = PasteboardHistoryRepository()
    private let nativeBuilder = NSMenuBuilder()

    @Test(arguments: [DeleteKey.delete, .deleteForward])
    func deleteKeysDeleteTheHighlightedHistoryAndKeepTheMenuOpen(key: DeleteKey) async throws {
        ["C", "B", "A"].enumerated().forEach { saveHistory($1, updateAt: $0) }
        let (menu, panel) = try await presentMenu()
        defer { menu.dismiss() }

        // Nothing is highlighted yet.
        try send(key, to: panel)
        #expect(titles == ["A", "B", "C"])

        try sendDown(to: panel)
        try sendDown(to: panel)
        try send(key, isARepeat: true, to: panel)
        #expect(titles == ["A", "B", "C"])
        try send(key, to: panel)
        #expect(titles == ["A", "C"])
        // The next item takes the highlight, then the previous one when it was the last.
        try send(key, to: panel)
        #expect(titles == ["A"])
        try send(key, to: panel)
        #expect(titles.isEmpty)
        #expect(panel.isVisible)
    }

    @Test(arguments: [DeleteKey.delete, .deleteForward])
    func deleteWithTheModifierDeletesASearchResult(key: DeleteKey) async throws {
        saveHistory("apple", updateAt: 1)
        saveHistory("banana", updateAt: 2)
        let (menu, panel) = try await presentMenu()
        defer { menu.dismiss() }
        try sendDown(to: panel)
        let editor = try #require(panel.firstResponder as? NSTextView)
        editor.insertText("apples", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(for: .milliseconds(100))

        // Without the modifier, Delete edits the query.
        try send(.delete, modifiers: [], to: panel)
        #expect(editor.string == "apple")
        #expect(titles == ["banana", "apple"])

        try await Task.sleep(for: .milliseconds(300))
        try send(key, to: panel)
        #expect(titles == ["banana"])
        #expect(editor.string == "apple")
    }

    @Test
    func deleteUsesTheModifierInSettings() async throws {
        saveHistory("apple", updateAt: 1)
        @Shared(.deleteKeyModifier) var deleteKeyModifier
        $deleteKeyModifier.withLock { $0 = 3 }
        let (menu, panel) = try await presentMenu()
        defer { menu.dismiss() }
        try sendDown(to: panel)

        try send(.delete, modifiers: [], to: panel)
        try send(.delete, modifiers: .command, to: panel)
        #expect(titles == ["apple"])
        try send(.delete, modifiers: .option, to: panel)
        #expect(titles.isEmpty)
    }

    @Test
    func deleteKeyCanBeTurnedOff() async throws {
        saveHistory("apple", updateAt: 1)
        @Shared(.deletesHistoryWithDeleteKey) var deletesHistoryWithDeleteKey
        $deletesHistoryWithDeleteKey.withLock { $0 = false }
        let (menu, panel) = try await presentMenu()
        defer { menu.dismiss() }
        try sendDown(to: panel)

        try send(.delete, to: panel)
        #expect(titles == ["apple"])
    }
}

// MARK: - Helpers
extension AlternaiveSearchMenuTests {
    enum DeleteKey {
        case delete, deleteForward

        var event: (key: NSEvent.SpecialKey, code: UInt16) {
            switch self {
            case .delete: (.delete, 51)
            case .deleteForward: (.deleteForward, 117)
            }
        }
    }
}

private extension AlternaiveSearchMenuTests {
    var titles: [String] { details.map(\.history.title) }

    var details: [PasteboardHistoryDetail] {
        repository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10)
    }

    func saveHistory(_ string: String, updateAt: Int) {
        let content = PasteboardContent(assets: [.init(type: .string, data: Data(string.utf8))])!
        repository.save(id: PasteboardHistory.ID(rawValue: content.hash), content: content, updateAt: updateAt)
    }

    func presentMenu() async throws -> (AlternaiveSearchMenu, NSPanel) {
        @Shared(.inlineMenuItemLimit) var inlineMenuItemLimit
        $inlineMenuItemLimit.withLock { $0 = 10 }
        @Shared(.reordersClipsAfterPasting) var reordersClipsAfterPasting
        $reordersClipsAfterPasting.withLock { $0 = true }
        @Shared(.highlightsFirstItemOnPopUp) var highlightsFirstItemOnPopUp
        $highlightsFirstItemOnPopUp.withLock { $0 = false }

        let menu = AlternaiveSearchMenu(scope: .menu(.history), builder: AlternativeMenuBuilder(nativeBuilder: nativeBuilder))
        let screen = try #require(NSScreen.main)
        let existing = Set(NSApp.windows.map(ObjectIdentifier.init))
        menu.present(
            at: NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY),
            initialItems: nativeBuilder.makeHistoryMenu(details: details).items,
            reloadInitialItems: { nativeBuilder.makeHistoryMenu(details: details).items }
        )
        let panel = try #require(
            NSApp.windows.first { !existing.contains(ObjectIdentifier($0)) && $0.isVisible && $0.level == .popUpMenu } as? NSPanel
        )
        try await waitUntil { panel.firstResponder is NSTextView }
        try #require(panel.isKeyWindow)
        return (menu, panel)
    }

    func sendDown(to panel: NSPanel) throws {
        try send(.downArrow, code: 125, modifiers: [], isARepeat: false, to: panel)
    }

    func send(
        _ key: DeleteKey, modifiers: NSEvent.ModifierFlags = .command, isARepeat: Bool = false, to panel: NSPanel
    ) throws {
        try send(key.event.key, code: key.event.code, modifiers: modifiers, isARepeat: isARepeat, to: panel)
    }

    func send(
        _ key: NSEvent.SpecialKey, code: UInt16, modifiers: NSEvent.ModifierFlags, isARepeat: Bool, to panel: NSPanel
    ) throws {
        let characters = String(key.unicodeScalar)
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: panel.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: isARepeat, keyCode: code
        ))
        NSApp.sendEvent(event)
    }
}
