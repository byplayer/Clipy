# PR draft: feature/history-export-import → Clipy/Clipy develop

- Branch: `byplayer:feature/history-export-import` (based on `develop` @ `c4b13a7`)
- Size: 6 files, +887 / −31 (including 250 lines of tests and 341 lines of String Catalog entries)
- Upstream merges PRs by squashing, so the title below becomes the commit title.

---

## Title

Add clipboard history export and import

## Body

Related to #613. That issue asks for export as part of history management; this PR covers export and import. Duplicates #515 and #501 asked for the same thing.

### Summary

Add **Export History…** and **Import History…** buttons to a new **History backup** section in General settings. Use them to back up text history or move it to another Mac. Snippets already have export and import in the snippet editor. This PR adds the same for clipboard history.

### Behavior

- **Export** writes text histories to an XML file, oldest first. Each entry keeps its created and updated times.
  ```xml
  <histories>
    <history createdAt="1765340000" updateAt="1765343600"><content>…</content></history>
  </histories>
  ```
- **Import** reads the same format. It also reads files without dates, such as files exported by the byplayer/Clipy fork (2.x), which use plain `<history><content>` elements.
  - Skips histories whose content already exists, and blank text.
  - Uses the timestamp that matches the current sort order: updated time when "Reorder clips after pasting" is on, created time when it is off. Files without dates are placed below the existing history, in file order.
  - Then deletes histories over the history limit, starting from the oldest, in the same way as normal copying.
  - Saves all imported histories in one transaction, so the menu is rebuilt once. Saving them one by one froze the app for minutes with about 1,000 histories.
- Shows an alert with the result, or a warning if the file cannot be read.

### Privacy

The exported file contains clipboard contents in plain text. It is written only to the location the user chooses in the save panel. Nothing is sent anywhere, and no contents are logged or added to analytics.

### Scope

- Only text histories are exported. Images, files and other types are not.
- The format is XML, the same as snippet export, using AEXML, which Clipy already depends on. CSV or JSON could be added later if needed.

### Implementation

- `PasteboardHistoryTransfer` (new): builds and parses the XML, and imports through `PasteboardHistoryRepository`. It is a dependency (`\.pasteboardHistoryTransfer`), so it can be tested with an in-memory database.
- `PasteboardHistoryRepository`: adds `save(_:)`, which saves several histories in one transaction. The existing `save(id:content:updateAt:)` now calls it, and its behavior is unchanged.
- `GeneralSettingsView`: adds the **History backup** section, with `NSSavePanel`, `NSOpenPanel` and `NSAlert`.
- `Settings.xcstrings`: 7 new strings for all supported languages. **All translations other than English are machine translations** <!-- TODO: say "(Japanese checked by a native speaker)" after checking ja -->, so please let me know if you prefer to leave some languages untranslated.

### Tests

`PasteboardHistoryTransferTests` (Swift Testing, 11 tests): parsing files without dates, a round trip with dates, ignoring unknown elements, rejecting invalid documents, export order, import timestamps for both sort orders, skipping existing and blank content, deleting histories over the limit, pasting an imported history, and checking that one import notifies observers only once.

Tested on macOS 27 with Xcode 27.2: all tests in the `Clipy` test plan pass, and SwiftLint reports no new violations. I also imported 998 histories exported from the byplayer/Clipy fork (2.x) on a real Mac.

### Screenshots

<!-- TODO: add a screenshot of General settings showing the History backup section -->

🤖 Generated with [Claude Code](https://claude.com/claude-code)
