//
//  SearchService.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import Dependencies
import Foundation
import Sharing

/// A clipboard history item or snippet shown in the search window.
struct SearchResultItem: Equatable, Identifiable {
    enum Kind: Equatable, Hashable {
        case history(PasteboardHistory.ID)
        case snippet(Snippet.ID)
    }

    let kind: Kind
    /// Single-line title shown in the result list.
    let title: String
    /// Secondary text, such as the snippet folder title.
    let detail: String?
    /// Searchable text of the item.
    let content: String
    let symbolName: String

    var id: Kind { kind }
}

/// Searches clipboard history and snippets for the search window.
struct SearchService {
    static let resultLimit = 100

    @Dependency(\.pasteboardHistoryRepository)
    private var pasteboardHistoryRepository
    @Dependency(\.snippetRepository)
    private var snippetRepository

    @Shared(.reordersClipsAfterPasting)
    private var reordersClipsAfterPasting

    /// Returns recent history for an empty query. Otherwise returns matching history followed by matching snippets.
    func search(_ query: String, limit: Int = Self.resultLimit) -> [SearchResultItem] {
        let sortsByCreatedAt = !reordersClipsAfterPasting
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            return pasteboardHistoryRepository
                .fetchHistoryDetails(sortsByCreatedAt: sortsByCreatedAt, includesThumbnailAsset: false, limit: limit)
                .map { SearchResultItem(history: $0.history) }
        }

        let histories = pasteboardHistoryRepository
            .searchHistoryDetails(
                query: trimmedQuery,
                sortsByCreatedAt: sortsByCreatedAt,
                includesThumbnailAsset: false,
                limit: limit
            )
            .map { SearchResultItem(history: $0.history) }
        let snippets = snippetRepository
            .searchSnippets(query: trimmedQuery, folderID: nil, limit: limit)
            .map(SearchResultItem.init(snippet:))
        return Array((histories + snippets).prefix(limit))
    }
}

extension SearchResultItem {
    init(history: PasteboardHistory) {
        self.init(
            kind: .history(history.id),
            // Fall back to the menu title, such as "(Image)", for history without text.
            title: history.title.singleLineSearchTitle ?? history.menuTitle,
            detail: nil,
            content: history.title,
            symbolName: history.primaryAvailableType?.symbolName ?? "text.alignleft"
        )
    }

    init(snippet result: SnippetSearchResult) {
        self.init(
            kind: .snippet(result.snippet.id),
            title: result.snippet.title.singleLineSearchTitle ?? result.snippet.content.singleLineSearchTitle ?? "",
            detail: result.folderTitle,
            content: result.snippet.title + "\n" + result.snippet.content,
            symbolName: "text.quote"
        )
    }
}

private extension String {
    /// Text with line breaks and tabs replaced by spaces, or `nil` when it has no visible characters.
    /// The result list truncates long titles, so only the length shown in one row is kept.
    var singleLineSearchTitle: String? {
        let title = prefix(500)
            .components(separatedBy: .newlines)
            .joined(separator: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : title
    }
}
