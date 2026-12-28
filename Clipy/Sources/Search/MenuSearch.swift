//
//  MenuSearch.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import Foundation

/// Finds the clipboard history and snippets for the menu search, best fuzzy matches first.
struct MenuSearch {
    let pasteboardHistoryRepository: any PasteboardHistoryRepositoryProtocol
    let snippetRepository: any SnippetRepositoryProtocol

    /// Returns at most `limit` results in total, chosen by score across history and snippets.
    ///
    /// Every word must match at least one text of an item, and the best scores of the words are added.
    /// Results with the same score keep the menu order. Exact matches that fuzzy matching misses,
    /// such as text beyond `FuzzyMatch.maximumTargetLength`, fill the remaining places.
    func search(
        _ query: String,
        scope: MenuSearchScope,
        sortsByCreatedAt: Bool,
        includesThumbnailAsset: Bool,
        limit: Int
    ) -> (histories: [PasteboardHistoryDetail], snippets: [SnippetSearchResult]) {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty, limit > 0 else { return ([], []) }

        let candidates = historyCandidates(scope: scope, sortsByCreatedAt: sortsByCreatedAt) + snippetCandidates(scope: scope)
        var matches: [(rank: Rank, item: Item)] = []
        for (index, candidate) in candidates.enumerated() {
            // A newer query cancels this search.
            guard !Task.isCancelled else { return ([], []) }
            if let rank = Rank(words: words, candidate: candidate, index: index) {
                matches.append((rank, candidate.item))
            }
        }
        var items = matches.sorted { $0.rank < $1.rank }.prefix(limit).map(\.item)

        if items.count < limit {
            let foundIDs = Set(items.map(\.id))
            let missed = exactMatches(query, scope: scope, sortsByCreatedAt: sortsByCreatedAt, limit: limit)
                .filter { !foundIDs.contains($0.id) }
            items += missed.prefix(limit - items.count)
        }

        return makeResults(items, includesThumbnailAsset: includesThumbnailAsset)
    }
}

// MARK: - Candidates
private extension MenuSearch {
    enum Item {
        case history(PasteboardHistory)
        case snippet(SnippetSearchResult)

        var id: ItemID {
            switch self {
            case .history(let history): .history(history.id)
            case .snippet(let result): .snippet(result.snippet.id)
            }
        }
    }

    enum ItemID: Hashable {
        case history(PasteboardHistory.ID)
        case snippet(Snippet.ID)
    }

    struct Candidate {
        let item: Item
        let texts: [String]
        /// The title of the folder that contains the item. A match here ranks below a direct match with the same score.
        var folderTitle: String?
    }

    struct Rank: Comparable {
        let score: Int
        let matchesDirectly: Bool
        let index: Int

        /// Returns `nil` when a word matches none of the candidate's texts.
        init?(words: [String], candidate: Candidate, index: Int) {
            var score = 0
            var matchesDirectly = false
            for word in words {
                let direct = candidate.texts.compactMap { FuzzyMatch.match(word, in: $0)?.score }.max()
                let folder = candidate.folderTitle.flatMap { FuzzyMatch.match(word, in: $0)?.score }
                guard let best = [direct, folder].compactMap({ $0 }).max() else { return nil }
                score += best
                matchesDirectly = matchesDirectly || direct != nil
            }
            self.score = score
            self.matchesDirectly = matchesDirectly
            self.index = index
        }

        /// A smaller rank is shown first.
        static func < (lhs: Self, rhs: Self) -> Bool {
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if lhs.matchesDirectly != rhs.matchesDirectly { return lhs.matchesDirectly }
            return lhs.index < rhs.index
        }
    }

    func historyCandidates(scope: MenuSearchScope, sortsByCreatedAt: Bool) -> [Candidate] {
        guard scope.includesHistory else { return [] }
        return pasteboardHistoryRepository
            .fetchHistoryDetails(sortsByCreatedAt: sortsByCreatedAt, includesThumbnailAsset: false, limit: .max)
            .map { detail in
                Candidate(item: .history(detail.history), texts: [detail.history.title, detail.history.ocrText ?? ""])
            }
    }

    func snippetCandidates(scope: MenuSearchScope) -> [Candidate] {
        guard scope.includesSnippets else { return [] }
        return snippetRepository.fetchFolderDetails()
            .filter { $0.folder.isEnabled && (scope.folderID == nil || $0.folder.id == scope.folderID) }
            .flatMap { detail in
                detail.snippets.filter(\.isEnabled).map { snippet in
                    Candidate(
                        item: .snippet(SnippetSearchResult(folderTitle: detail.folder.title, snippet: snippet)),
                        texts: [snippet.title, snippet.content],
                        folderTitle: detail.folder.title
                    )
                }
            }
    }

    func exactMatches(_ query: String, scope: MenuSearchScope, sortsByCreatedAt: Bool, limit: Int) -> [Item] {
        let histories = scope.includesHistory
            ? pasteboardHistoryRepository.searchHistoryDetails(
                query: query, sortsByCreatedAt: sortsByCreatedAt, includesThumbnailAsset: false, limit: limit
            )
            : []
        let snippets = scope.includesSnippets
            ? snippetRepository.searchSnippets(query: query, folderID: scope.folderID, limit: limit)
            : []
        return histories.map { .history($0.history) } + snippets.map { .snippet($0) }
    }

    func makeResults(
        _ items: [Item], includesThumbnailAsset: Bool
    ) -> (histories: [PasteboardHistoryDetail], snippets: [SnippetSearchResult]) {
        var histories: [PasteboardHistory] = []
        var snippets: [SnippetSearchResult] = []
        for item in items {
            switch item {
            case .history(let history): histories.append(history)
            case .snippet(let result): snippets.append(result)
            }
        }
        // Load image data only for the histories that are shown.
        let thumbnails = includesThumbnailAsset
            ? pasteboardHistoryRepository.fetchThumbnailAssets(historyIDs: histories.map(\.id))
            : [:]
        return (histories.map { PasteboardHistoryDetail(history: $0, thumbnailAsset: thumbnails[$0.id]) }, snippets)
    }
}

private extension MenuSearchScope {
    var includesHistory: Bool {
        switch self {
        case .menu(.main), .menu(.history): true
        case .menu(.snippet), .snippetFolder: false
        }
    }

    var includesSnippets: Bool {
        switch self {
        case .menu(.main), .menu(.snippet), .snippetFolder: true
        case .menu(.history): false
        }
    }

    var folderID: SnippetFolder.ID? {
        if case .snippetFolder(let id) = self { return id }
        return nil
    }
}
