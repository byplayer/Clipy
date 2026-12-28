//
//  AlternaiveSearchMenu.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/11/17.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import AlternativeMenu
import Dependencies
import Sharing
import SwiftUI

@MainActor
final class AlternaiveSearchMenu {
    private let seatchState = AlternativeMenuSearchBar.State()
    let scope: MenuSearchScope
    private let builder: AlternativeMenuBuilder
    private var initialItems: [AlternativeMenuItem] = []
    private var searchTask: Task<Void, Never>?
    private var query = ""
    private var highlightsFirstSearchResult = false
    private var reloadInitialItems: @MainActor () -> [NSMenuItem] = { [] }
    /// The highlighted item when editing the query last changed the results.
    /// `nil` once the user moves through the items, or before the query is edited.
    private var pathAfterEditing: [Int]??
    private lazy var session = makeSession()

    @Dependency(\.continuousClock) private var clock
    @Dependency(\.pasteboardHistoryRepository) private var pasteboardHistoryRepository
    @Dependency(\.snippetRepository) private var snippetRepository

    @Shared(.highlightsFirstItemOnPopUp) private var highlightsFirstItemOnPopUp
    @Shared(.reordersClipsAfterPasting) private var reordersClipsAfterPasting
    @Shared(.showsImagesInMenu) private var showsImagesInMenu
    @Shared(.showsColorPreviewInMenu) private var showsColorPreviewInMenu

    init(scope: MenuSearchScope, builder: AlternativeMenuBuilder) {
        self.scope = scope
        self.builder = builder
    }

    deinit {
        searchTask?.cancel()
    }

    func present(
        at point: NSPoint = NSEvent.mouseLocation,
        initialItems: [NSMenuItem],
        reloadInitialItems: @escaping @MainActor () -> [NSMenuItem]
    ) {
        cancelSearch()
        seatchState.text = ""
        seatchState.isSearching = false
        query = ""
        highlightsFirstSearchResult = false
        pathAfterEditing = nil
        self.reloadInitialItems = reloadInitialItems
        self.initialItems = makeItems(from: initialItems)
        session.present(
            at: point,
            anchorsToFirstItem: true,
            highlightsFirstItem: highlightsFirstItemOnPopUp,
            menu: AlternativeMenu(items: self.initialItems)
        )
        guard session.isVisible else { return }
        seatchState.focusRequest = UUID()
    }

    func dismiss() {
        session.dismiss()
    }

    private func refreshResults() {
        guard session.isVisible else { return }
        let newQuery = seatchState.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query != newQuery else { return }
        query = newQuery
        pathAfterEditing = .some(session.highlightedPath)
        search()
    }

    /// - Parameter path: The position to highlight in the results after deleting an item.
    private func search(highlightingNearest path: [Int]? = nil) {
        cancelSearch()
        if query.isEmpty {
            seatchState.isSearching = false
            updateItems(initialItems, highlightingNearest: path)
            return
        }
        let needsLoadingDelay = !seatchState.isSearching
        let query = query
        let sortsByCreatedAt = !reordersClipsAfterPasting
        let includesThumbnailAsset = showsImagesInMenu || showsColorPreviewInMenu
        searchTask = Task { [weak self, scope, clock, pasteboardHistoryRepository, snippetRepository] in
            await withTaskGroup(of: Void.self) { [weak self] group in
                if needsLoadingDelay {
                    group.addTask { @MainActor [weak self] in
                        try? await clock.sleep(for: .milliseconds(200))
                        guard !Task.isCancelled, let self, session.isVisible else { return }
                        seatchState.isSearching = true
                    }
                }
                let limit = 15
                let (histories, snippets) = await Self.search(
                    query,
                    scope: scope,
                    sortsByCreatedAt: sortsByCreatedAt,
                    includesThumbnailAsset: includesThumbnailAsset,
                    limit: limit,
                    pasteboardHistoryRepository: pasteboardHistoryRepository,
                    snippetRepository: snippetRepository
                )
                group.cancelAll()
                guard !Task.isCancelled, let self, session.isVisible else { return }
                let items = builder.makeSearchItems(
                    histories: histories,
                    snippets: snippets,
                    limit: limit,
                    onDeleteHistory: { [weak self] in self?.deleteHistory($0) }
                )
                updateItems(items, highlightingNearest: path)
                seatchState.isSearching = false
                searchTask = nil
            }
        }
    }

    private func makeItems(from items: [NSMenuItem]) -> [AlternativeMenuItem] {
        builder.makeItems(from: items) { [weak self] in self?.deleteHistory($0) }
    }

    private func updateItems(_ items: [AlternativeMenuItem], highlightingNearest path: [Int]? = nil) {
        if let path {
            session.updateItems(items, highlightingNearest: path)
            return
        }
        highlightsFirstSearchResult = highlightsFirstItemOnPopUp || session.hasHighlightedItem || highlightsFirstSearchResult
        session.updateItems(items, highlightsFirstItem: highlightsFirstSearchResult)
        if pathAfterEditing != nil { pathAfterEditing = .some(session.highlightedPath) }
    }

    /// Deletes a history while keeping the menu open, and highlights the item that takes its place.
    private func deleteHistory(_ id: PasteboardHistory.ID) {
        let path = session.highlightedPath
        pasteboardHistoryRepository.deleteHistory(id: id)
        initialItems = makeItems(from: reloadInitialItems())
        search(highlightingNearest: path)
    }

    /// The search field keeps the focus, so the delete keys edit the query while there is text to delete.
    ///
    /// Delete also stays in the field after the query is cleared, until the user moves to an item.
    /// Pressing it once too often must not delete a history that search highlighted automatically.
    private func shouldHandleMenuKey(_ event: NSEvent) -> Bool {
        switch event.specialKey {
        case .delete, .backspace:
            guard seatchState.text.isEmpty else { return false }
            if let path = pathAfterEditing { return path != session.highlightedPath }
            return true
        case .deleteForward:
            guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return true }
            return editor.selectedRange() == NSRange(location: editor.string.utf16.count, length: 0)
        case .upArrow, .downArrow:
            pathAfterEditing = nil
            return true
        default:
            return true
        }
    }

    private func cancelSearch() {
        searchTask?.cancel()
        searchTask = nil
    }

    private func makeSession() -> AlternativeMenuSession {
        // Match the search field in AppKit's Help menu.
        let fieldHeight: CGFloat = 24
        let topPadding: CGFloat = 10
        let bottomPadding: CGFloat = 2
        let session = AlternativeMenuSession(
            headerHeight: topPadding + fieldHeight + bottomPadding,
            minimumSymbolColumnWidth: builder.minimumSymbolColumnWidth,
            passesScrollWheelToHeader: false,
            shouldHandleMenuKey: { [weak self] event in
                guard let self else { return true }
                refreshResults()
                return shouldHandleMenuKey(event)
            },
            onDismiss: { [weak self] in
                self?.cancelSearch()
                self?.seatchState.isSearching = false
                self?.seatchState.focusRequest = nil
            },
            header: {
                AlternativeMenuSearchBar(state: seatchState) { [weak self] in self?.refreshResults() }
                    .frame(height: fieldHeight)
                    .padding(.horizontal, 10)
                    .padding(.top, topPadding)
                    .padding(.bottom, bottomPadding)
            }
        )
        session.isVerticalArrowKeyNavigationLoopingEnabled = true
        return session
    }
}

private extension AlternaiveSearchMenu {
    @concurrent
    nonisolated static func search( // swiftlint:disable:this function_parameter_count
        _ query: String,
        scope: MenuSearchScope,
        sortsByCreatedAt: Bool,
        includesThumbnailAsset: Bool,
        limit: Int,
        pasteboardHistoryRepository: any PasteboardHistoryRepositoryProtocol,
        snippetRepository: any SnippetRepositoryProtocol
    ) async -> (histories: [PasteboardHistoryDetail], snippets: [SnippetSearchResult]) {
        guard !Task.isCancelled else {
            return ([], [])
        }

        let histories: [PasteboardHistoryDetail]
        switch scope {
        case .menu(.main), .menu(.history):
            histories = pasteboardHistoryRepository.searchHistoryDetails(
                query: query,
                sortsByCreatedAt: sortsByCreatedAt,
                includesThumbnailAsset: includesThumbnailAsset,
                limit: limit
            )
        case .menu(.snippet), .snippetFolder:
            histories = []
        }

        let snippets: [SnippetSearchResult]
        switch scope {
        case .menu(.main), .menu(.snippet):
            snippets = snippetRepository.searchSnippets(query: query, folderID: nil, limit: limit)
        case .menu(.history):
            snippets = []
        case .snippetFolder(let id):
            snippets = snippetRepository.searchSnippets(query: query, folderID: id, limit: limit)
        }

        return (histories, snippets)
    }
}
