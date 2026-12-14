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

    /// Returns recent history for an empty query.
    /// Otherwise returns history and snippets that fuzzy match the query, best matches first.
    /// Results with the same score keep their order: history in the menu order, then snippets in folder order.
    func search(_ query: String, limit: Int = Self.resultLimit) -> [SearchResultItem] {
        let sortsByCreatedAt = !reordersClipsAfterPasting
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            return pasteboardHistoryRepository
                .fetchHistoryDetails(sortsByCreatedAt: sortsByCreatedAt, includesThumbnailAsset: false, limit: limit)
                .map { SearchResultItem(history: $0.history) }
        }

        let histories = pasteboardHistoryRepository
            .fetchHistoryDetails(sortsByCreatedAt: sortsByCreatedAt, includesThumbnailAsset: false, limit: .max)
            .map { detail in
                let item = SearchResultItem(history: detail.history)
                return (item: item, texts: [item.content.isEmpty ? item.title : item.content])
            }
        let snippets = snippetRepository.fetchFolderDetails()
            .filter(\.folder.isEnabled)
            .flatMap { detail in
                detail.snippets.filter(\.isEnabled).map { snippet in
                    let item = SearchResultItem(snippet: SnippetSearchResult(folderTitle: detail.folder.title, snippet: snippet))
                    return (item: item, texts: [snippet.title, snippet.content])
                }
            }

        // `sorted` is not stable, so the candidate index breaks ties.
        return (histories + snippets)
            .enumerated()
            .compactMap { index, candidate -> (rank: Rank, item: SearchResultItem)? in
                let score = candidate.texts.compactMap { FuzzyMatch.match(trimmedQuery, in: $0)?.score }.max()
                return score.map { (Rank(score: $0, index: index), candidate.item) }
            }
            .sorted { $0.rank < $1.rank }
            .prefix(limit)
            .map(\.item)
    }

    /// Deletes a history item. Returns `false` for snippets, which are edited in the snippet editor.
    @discardableResult
    func delete(_ item: SearchResultItem) -> Bool {
        guard case .history(let id) = item.kind else { return false }
        pasteboardHistoryRepository.deleteHistory(id: id)
        return true
    }

    private struct Rank: Comparable {
        let score: Int
        let index: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            lhs.score != rhs.score ? lhs.score > rhs.score : lhs.index < rhs.index
        }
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
            symbolName: history.primaryAvailableType?.symbol.rawValue ?? Symbol.textAlignLeft.rawValue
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
