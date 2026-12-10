//
//  SearchPreviewPanelTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import Testing
@testable import Clipy

@MainActor
struct SearchPreviewPanelTests {
    @Test
    func previewMultilineText() {
        let content = "  first line\nsecond line\n"

        #expect(SearchPreviewPanel.previewText(for: item(content: content)) == content)
    }

    @Test
    func previewLongSingleLineText() {
        let content = String(repeating: "a", count: 61)

        #expect(SearchPreviewPanel.previewText(for: item(content: content)) == content)
    }

    @Test(arguments: [
        "",
        " \n\t ",
        "Short text",
        String(repeating: "a", count: 60)
    ])
    func noPreviewForTextShownInList(_ content: String) {
        #expect(SearchPreviewPanel.previewText(for: item(content: content)) == nil)
    }

    @Test
    func noPreviewWithoutSelection() {
        #expect(SearchPreviewPanel.previewText(for: nil) == nil)
    }
}

private extension SearchPreviewPanelTests {
    func item(content: String) -> SearchResultItem {
        SearchResultItem(
            kind: .history(PasteboardHistory.ID(rawValue: "id")),
            title: content,
            detail: nil,
            content: content,
            symbolName: "text.alignleft"
        )
    }
}
