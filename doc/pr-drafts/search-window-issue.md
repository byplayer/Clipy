# Issue draft: propose the search window before opening the PR

Upstream just shipped menu search (#796, opt-in search in shortcut menus), and the maintainer called search "a long-requested feature" in #820. A separate search window overlaps with it, so ask first whether upstream wants it, and whether to send one PR or several.

---

## Title

Proposal: a standalone search window with fuzzy ranking and preview

## Body

Thank you for adding search to the shortcut menus (#796). I've been using a standalone search window for clipboard history and snippets in my fork, and I've ported it onto the current `develop`. Before opening a pull request, I'd like to ask whether it fits Clipy's direction.

### What it is

A window that opens with its own shortcut (**not set by default**, so nothing changes for existing users). It searches history and snippets as you type and pastes the chosen item into the frontmost app.

- **Fuzzy ranking**: results are sorted by an fzf-style score. "hw" finds "hello world", and matches at word starts, after delimiters, at camelCase humps, and consecutive matches rank higher. Space-separated words must all match, in any order. (A port of fzf's FuzzyMatchV2, MIT, with its license included.)
- **Preview**: the full text of the selected result is shown beside the window when the list cannot show it in full.
- **Keyboard only**: ↑/↓ to choose, Return to paste, Tab to move between the field and the list, Escape to close, and Delete to remove the selected history item.
- **Standard controls**: a non-activating `NSPanel` with `NSSearchField` and `NSTableView`, so the frontmost app stays active and receives the paste. Pasting goes through `PasteService`, so reordering after paste and the existing paste settings apply.

### How it differs from menu search

Menu search filters the existing menus in place, which is the right default. The window is for people who search often: a larger list, a preview of long or multiline text, ranking by match quality, and deleting history without leaving the keyboard. Both can coexist. The window uses the same repositories as the menus and adds no new data storage.

### Size and structure

About 1,800 lines including tests (Swift Testing: 48 tests, including window tests in the style of `AlternativeMenuPanelTests`). The branch has five commits that can be split into separate PRs if you prefer:

1. Search window, shortcut setting, and keyboard and mouse handling
2. Preview panel
3. Fuzzy ranking
4. Deleting history from the results
5. Window tests

Branch: https://github.com/byplayer/Clipy/tree/feature/search-window <!-- TODO: add a screenshot or short video -->

### Questions

1. Would you accept a standalone search window alongside menu search?
2. If so, is one PR fine, or would you prefer it split (for example, fuzzy ranking separately, which could also be used for menu search)?

🤖 Generated with [Claude Code](https://claude.com/claude-code)
