# Changelog (byplayer/Clipy fork)

This file tracks changes specific to the [byplayer/Clipy](https://github.com/byplayer/Clipy) fork.
Upstream changes are listed in [Clipy/Clipy releases](https://github.com/Clipy/Clipy/releases).

Versions use `<upstream version>+fork.<n>`. The fork number restarts at 1 when the upstream version changes.
Each entry records the upstream commit it is based on.

## [2.0.0+fork.2] - 2026-12-28

### Based on

- Clipy/Clipy `develop` @ `19ec623` (2.0.0, 2026-12-27)

### Added

- The menu search ranks results with fzf-style fuzzy matching, so `gco` finds `git checkout`. The best 15 results across history and snippets are shown.
- Delete the highlighted history with Command-Delete while a menu with a search bar is open. The Beta settings can change the modifier key or turn this off.

### Removed

- The separate search window, with its shortcut, preview, and list of up to 100 results. Turn on the search bar in Settings and use the menu instead. The code is kept on the `feature/search-window` branch for now.

## [2.0.0+fork.1] - 2026-12-27

### Based on

- Clipy/Clipy `develop` @ `19ec623` (2.0.0, 2026-12-27)

### Changed

- Rebuilt the fork on top of upstream `develop`. The previous Realm-based 2.x fork is kept as the `legacy-main` branch and the `legacy-main-2026-12-10` tag.
- Clipboard history export and import now come from upstream ([#825](https://github.com/Clipy/Clipy/pull/825)) instead of a fork branch.
- Old fork data is not migrated automatically. Export clipboard history and snippets from the 2.x fork and import them into this version.

### Fork Customizations

- Build with ad-hoc signing via `Configurations/Fork.xcconfig` (included from `Clipy.xcconfig` with `#include?`).
- Optionally sign with your own certificate through `Configurations/Fork.local.xcconfig`, which is not committed (see `Fork.local.xcconfig.example`). macOS then keeps the Accessibility permission across rebuilds.
- Disable Sparkle updates (`CLIPY_FORK`), so the upstream appcast cannot replace fork builds.
- Show the version as `<upstream>+fork.<n>` (`ClipyForkVersion` in Info.plist, set by `CLIPY_FORK_VERSION`).
- Add `install.sh` to build a Release app locally and install it to `/Applications`.
- Disable crash reports and usage logs (Firebase Crashlytics and Analytics) with `CLIPY_FORK`, even if `GoogleService-Info.plist` is bundled, and hide the Diagnostics setting in General settings.

---

## Legacy (2.x, Realm-based fork)

The history below is from the previous fork, which is kept on the `legacy-main` branch.

### [2.4.1] - 2026-05-07

#### Bug Fixes

- Skip accessibility permission prompt and login item registration when running unit tests (detected via `XCTestConfigurationFilePath`), preventing the test host app from being added to Login Items.
- Skip `ClipService`/`DataCleanService`/`ExcludeAppService` background monitors when the host app launches under XCTest, fixing flaky `ClipServiceSpec.Import__Import_clipboard` failures (`got <11>` instead of `<10>`). The pasteboard monitor was writing stray clips into each spec's in-memory Realm via the shared `Realm.Configuration.defaultConfiguration`.
- Skip Sparkle `startUpdater()` during XCTest runs. The unsigned debug build trips Sparkle's EdDSA-key fatal check, which terminated the test host before XCTest could inject (`Test runner never began executing tests after launching`).

### [2.4.0] - 2026-05-07

#### Features

- Allow deleting clipboard history items from the search window: press Tab to move focus to the result list, then press Delete or Forward Delete to remove the selected clip. Press Tab again to return focus to the search field.

#### Refactoring

- Split `CPYSearchWindowController.swift` into `CPYSearchWindowController.swift`, `CPYSearchWindowController+TableView.swift`, and `SearchResultTableView.swift` to satisfy swiftlint `file_length` rule.

### [2.3.1] - 2026-04-30

#### Bug Fixes

- Fix Enter key not selecting candidate when search result list has focus (e.g. after pressing Tab from the search field)

### [2.3.0] - 2026-04-16

#### Improvements

- Reduce clipboard polling interval from 750μs to 250ms to drastically lower idle CPU usage
- Lower clipboard monitoring thread priority from `.userInteractive` to `.utility`

### [2.2.1] - 2026-04-16

#### Refactoring

- Fix swiftlint `for_where` violations in FuzzyMatch.swift by converting to `while` loops and `where` clauses
- Fix swiftlint `function_body_length` violation by splitting FuzzyMatchSpec into FuzzyMatchBasicSpec and FuzzyMatchScoringSpec

### [2.2.0] - 2026-04-16

#### Features

- Replace fuzzy matching algorithm with fzf's FuzzyMatchV2 (ported from junegunn/fzf)
  - Dynamic programming based optimal alignment instead of greedy matching
  - Smart case: case-insensitive when query is all lowercase, case-sensitive when query contains uppercase
  - Improved scoring with camelCase bonus, word boundary bonus, and first character multiplier
  - fzf-compatible scoring constants (scoreMatch=16, bonusBoundary=8, bonusCamel123=7, etc.)

### [2.1.0] - 2026-04-15

#### Features

- Support multi-word fuzzy match queries in search window

#### Bug Fixes

- Enable single-click to paste from search dialog

### [2.0.1] - 2026-03-26

#### Bug Fixes

- Fix incremental search paste not reordering clipboard history to match history menu behavior
- Remove ad-hoc re-signing in install script to preserve macOS accessibility permission across reinstalls
- Upgrade realm-swift from v10 to v20 to fix build failure with Xcode 26.4

### [2.0.0] - 2026-03-09

#### Features

- Add fuzzy search window for clips and snippets
- Add preview panel in search window and increase max results to 100
- Add clipboard history export/import with import completion alert

#### Improvements

- Migrate CocoaPods to Swift Package Manager
- Raise macOS deployment target to 11.0
- Update runner to macOS 15 and use default Xcode
- Fix deprecated APIs and resolve build warnings
- Remove Ruby toolchain (Fastlane, Danger, Bundler)
- Remove Fabric/Crashlytics that has ended service
- Update dependency libraries for M1 native build
- Update dependency libraries for Reactive Extensions and global hotkeys
- Build with Swift 5.2 / Xcode 12.2
- Fix spacing between "Export clipboard history" section and status bar icon in General preferences

#### Bug Fixes

- Fix CI test failure and newline handling in search results
- Fix status bar item to use variableLength
- Embed RealmSwift framework and fix install script
- Resolve Xcode build phase issues for SPM migration
- Fix xcodebuild command syntax in CI
- Fix an issue where whitespace was removed when importing snippets

### [1.2.1] - 2018-10-15

- Update LoginServiceKit.framework
