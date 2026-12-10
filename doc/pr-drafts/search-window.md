# PR draft: feature/search-window → Clipy/Clipy develop

- Branch: `byplayer:feature/search-window` (based on `develop` @ `c4b13a7`)
- Size: 15 files, +1,803 / −1 (including 701 lines of tests and the 300-line fzf port)
- Open this only after the proposal issue (`search-window-issue.md`) gets a positive answer. If the maintainer asks for a split, cut PRs from the commits listed below.
- Upstream merges PRs by squashing, so the title below becomes the commit title.

---

## Title

Add a search window for clipboard history and snippets

## Body

Closes #<!-- TODO: proposal issue number -->

### Summary

Add a window that searches clipboard history and snippets as you type and pastes the chosen item into the frontmost app. It opens with a new **Search Window** shortcut in Shortcut settings. **The shortcut is not set by default**, so nothing changes for existing users.

### Behavior

- **Opening**: the window appears near the top of the screen with the pointer. It lists recent history and selects the first row.
- **Search**: runs 50 ms after typing stops. An empty query shows recent history. Otherwise history and snippets that fuzzy match the query are shown, best matches first. Equal scores keep the menu order, with history before snippets. Disabled snippets and folders are excluded. Up to 100 results are shown.
- **Fuzzy ranking** (fzf FuzzyMatchV2):
  - All query characters must appear in order, so "hw" finds "hello world".
  - Matches at word starts, after delimiters, at camelCase humps, and consecutive matches rank higher.
  - Case is ignored unless the query contains an uppercase letter.
  - Space-separated words must all match, in any order.
  - Only the first 1,000 characters of each item are matched, to keep typing responsive.
- **Preview**: a panel beside the window shows the full text of the selected result when the list cannot show it, such as multiline text or a single line longer than 60 characters. The panel uses the left side when there is no room on the right, and never takes keyboard focus.
- **Keyboard and mouse**:

  | Key | Action |
  |---|---|
  | ↑ / ↓ | Choose a result |
  | Return or click | Paste the result and close |
  | Tab | Move focus between the field and the list |
  | Escape, or clicking outside | Close |
  | Delete / Forward Delete (in the list) | Delete the selected history item; snippets are not deleted |

  Return right after typing uses the latest text, even before the delayed search runs.
- **Pasting** goes through `PasteService.paste(id:)`, so "Paste automatically", the modifier settings, and reordering after paste work as they do for the menus.

### Interface

- The window is a non-activating `NSPanel` with `NSSearchField` and `NSTableView`, so the frontmost app stays active and receives the paste. It follows the guideline to prefer standard macOS controls.
- It shows on all Spaces and over full-screen apps, and closes when it loses focus.

### Privacy

The window only reads and deletes local history and snippets through the existing repositories. It adds no analytics events and does not log contents.

### Implementation

| File | Purpose |
|---|---|
| `Search/SearchService.swift` | Fetches candidates from `PasteboardHistoryRepository` and `SnippetRepository`, ranks them, and deletes history. |
| `Search/FuzzyMatch.swift` | The fzf FuzzyMatchV2 port. The file header credits fzf, and `LICENSE_FZF` contains its MIT license. |
| `Search/SearchWindowController.swift` | The window, search field, result list and keyboard handling. A `\.searchWindowController` dependency. |
| `Search/SearchPreviewPanel.swift` | The preview panel. |
| `HotKeyService`, `ShortcutSettingsView`, `AppStorageKeys/Values` | The new shortcut and its setting. |
| `Settings.xcstrings` | 1 new string ("Search Window:"). All translations other than English are machine translations. The search field reuses the existing "Search" string. |

### Commits

The commits are split by feature so they can be reviewed or split one by one:

1. Add a search window for clipboard history and snippets
2. Show a preview of the selected search result
3. Rank search window results with fuzzy matching
4. Delete history items from the search window
5. Add tests for the search window controller

### Tests

Swift Testing, 48 tests:

- `SearchServiceTests` (11): recent history for an empty query, ranking and tie order, multiple words, limits, disabled snippets, titles, and deletion.
- `FuzzyMatchTests` (14): matching, smart case, scoring bonuses, best alignment, multiple words, and the length limit.
- `SearchPreviewPanelTests` (4): when the preview is shown.
- `SearchWindowControllerTests` (19), in the style of `AlternativeMenuPanelTests`: panel configuration, showing, delayed search, arrow keys, Return (history, snippet, right after typing, no results), Escape, losing focus, Tab, keys in the list, deletion, and the preview.

Tested on macOS 27 with Xcode 27.2: all tests in the `Clipy` test plan pass, and SwiftLint reports no new violations. <!-- TODO: add "I have also used the window on a real Mac." after trying it -->

### Screenshots

<!-- TODO: add a screenshot of the window with a preview, and of the Shortcut settings -->

🤖 Generated with [Claude Code](https://claude.com/claude-code)
