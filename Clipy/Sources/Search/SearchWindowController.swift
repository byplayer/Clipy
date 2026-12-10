//
//  SearchWindowController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies

/// Shows a window that searches clipboard history and snippets as the user types,
/// and pastes the chosen item into the frontmost application.
///
/// The window is a non-activating panel, so the frontmost application stays active and receives the paste.
@MainActor
final class SearchWindowController: NSObject {
    // MARK: - Properties
    private let searchService = SearchService()
    private let paste: @MainActor (SearchResultItem.Kind) -> Void
    private(set) var results = [SearchResultItem]()
    private var searchTask: Task<Void, Never>?
    private(set) lazy var previewPanel = SearchPreviewPanel()

    /// - Parameter paste: Pastes the chosen item. Tests replace it to check what is pasted.
    init(paste: @escaping @MainActor (SearchResultItem.Kind) -> Void = SearchWindowController.pasteWithPasteService) {
        self.paste = paste
        super.init()
    }

    static func pasteWithPasteService(_ kind: SearchResultItem.Kind) {
        @Dependency(\.pasteService) var pasteService
        switch kind {
        case .history(let id):
            pasteService.paste(id: id)
        case .snippet(let id):
            pasteService.paste(id: id)
        }
    }

    private(set) lazy var panel: SearchPanel = {
        let panel = SearchPanel(
            contentRect: NSRect(x: 0, y: 0, width: Layout.width, height: Layout.height),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.title = String(localized: .search)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        panel.delegate = self
        panel.contentView = makeContentView()
        return panel
    }()

    private(set) lazy var searchField: NSSearchField = {
        let field = NSSearchField()
        field.placeholderString = String(localized: .search)
        field.font = .systemFont(ofSize: 18)
        field.controlSize = .large
        field.focusRingType = .none
        field.sendsSearchStringImmediately = true
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        return field
    }()

    private(set) lazy var tableView: SearchResultTableView = {
        let tableView = SearchResultTableView()
        tableView.headerView = nil
        tableView.style = .plain
        tableView.rowHeight = Layout.rowHeight
        tableView.intercellSpacing = .zero
        tableView.backgroundColor = .clear
        tableView.addTableColumn(NSTableColumn(identifier: SearchResultCellView.identifier))
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(tableViewClicked)
        tableView.onEnter = { [weak self] in self?.pasteSelectedItem() }
        tableView.onEscape = { [weak self] in self?.close() }
        tableView.onTab = { [weak self] in self?.focusSearchField() }
        tableView.onDelete = { [weak self] in self?.deleteSelectedItem() }
        return tableView
    }()

    // MARK: - Show / Close
    func show() {
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(
                x: frame.midX - panel.frame.width / 2,
                y: frame.maxY - frame.height * 0.2 - panel.frame.height
            ))
        }
        searchField.stringValue = ""
        search("")
        panel.makeKeyAndOrderFront(nil)
        focusSearchField()
        updatePreview()
    }

    func close() {
        searchTask?.cancel()
        previewPanel.orderOut(nil)
        panel.orderOut(nil)
    }

    private func updatePreview() {
        previewPanel.update(with: selectedItem, beside: panel)
    }
}

// MARK: - Search
extension SearchWindowController {
    private func scheduleSearch(_ query: String) {
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            // Wait briefly so fast typing triggers only one search.
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            self?.search(query)
        }
    }

    func search(_ query: String) {
        searchTask = nil
        results = searchService.search(query)
        tableView.reloadData()
        selectRow(results.isEmpty ? nil : 0)
    }
}

// MARK: - Selection
extension SearchWindowController {
    /// Runs the debounced search now, so Return right after typing uses the latest text.
    func flushPendingSearch() {
        guard let searchTask else { return }
        searchTask.cancel()
        search(searchField.stringValue)
    }

    var selectedItem: SearchResultItem? {
        results.indices.contains(tableView.selectedRow) ? results[tableView.selectedRow] : nil
    }

    func selectRow(_ row: Int?) {
        guard let row, results.indices.contains(row) else {
            tableView.deselectAll(nil)
            return
        }
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        tableView.scrollRowToVisible(row)
    }

    private func moveSelection(by offset: Int) {
        guard !results.isEmpty else { return }
        let row = tableView.selectedRow < 0 ? 0 : tableView.selectedRow + offset
        selectRow(min(max(row, 0), results.count - 1))
    }

    private func focusSearchField() {
        panel.makeFirstResponder(searchField)
        searchField.currentEditor()?.selectedRange = NSRange(location: searchField.stringValue.utf16.count, length: 0)
    }

    private func focusResults() {
        guard !results.isEmpty else { return }
        if tableView.selectedRow < 0 {
            selectRow(0)
        }
        panel.makeFirstResponder(tableView)
    }

    @objc private func tableViewClicked() {
        guard tableView.clickedRow >= 0 else { return }
        selectRow(tableView.clickedRow)
        pasteSelectedItem()
    }

    /// Deletes the selected history item and selects the next one. Snippets cannot be deleted here.
    private func deleteSelectedItem() {
        let row = tableView.selectedRow
        guard let item = selectedItem, searchService.delete(item) else {
            NSSound.beep()
            return
        }
        results.remove(at: row)
        tableView.removeRows(at: IndexSet(integer: row), withAnimation: .effectFade)
        if results.isEmpty {
            focusSearchField()
        }
        selectRow(results.isEmpty ? nil : min(row, results.count - 1))
        updatePreview()
    }

    private func pasteSelectedItem() {
        guard let item = selectedItem else {
            NSSound.beep()
            return
        }
        close()
        paste(item.kind)
    }
}

// MARK: - NSWindowDelegate
extension SearchWindowController: NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        close()
    }
}

// MARK: - NSSearchFieldDelegate
extension SearchWindowController: NSSearchFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        scheduleSearch(searchField.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(by: 1)
        case #selector(NSResponder.insertNewline(_:)):
            flushPendingSearch()
            pasteSelectedItem()
        case #selector(NSResponder.cancelOperation(_:)):
            close()
        case #selector(NSResponder.insertTab(_:)):
            focusResults()
        default:
            return false
        }
        return true
    }
}

// MARK: - NSTableViewDataSource / NSTableViewDelegate
extension SearchWindowController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        results.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = tableView.makeView(withIdentifier: SearchResultCellView.identifier, owner: nil) as? SearchResultCellView
            ?? SearchResultCellView()
        cell.configure(with: results[row])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updatePreview()
    }
}

// MARK: - Layout
private extension SearchWindowController {
    enum Layout {
        static let width: CGFloat = 640
        static let height: CGFloat = 420
        static let rowHeight: CGFloat = 30
        static let margin: CGFloat = 12
    }

    func makeContentView() -> NSView {
        let contentView = NSVisualEffectView()
        contentView.material = .popover
        contentView.blendingMode = .behindWindow
        contentView.state = .active

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(searchField)
        contentView.addSubview(separator)
        contentView.addSubview(scrollView)
        NSLayoutConstraint.activate([
            // Leave room for the transparent title bar so the window can be dragged above the field.
            searchField.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 28),
            searchField.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Layout.margin),
            searchField.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -Layout.margin),

            separator.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: Layout.margin),
            separator.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: separator.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        return contentView
    }
}

// MARK: - SearchPanel
/// A non-activating panel that can take keyboard focus for the search field.
final class SearchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - SearchResultTableView
/// Handles keys that select, close, or move focus back to the search field while the list has focus.
final class SearchResultTableView: NSTableView {
    var onEnter: (() -> Void)?
    var onEscape: (() -> Void)?
    var onTab: (() -> Void)?
    var onDelete: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.specialKey {
        case .carriageReturn, .enter, .newline:
            onEnter?()
        case .tab, .backTab:
            onTab?()
        case .delete, .deleteForward:
            onDelete?()
        default:
            if event.keyCode == 53 { // Escape
                onEscape?()
            } else {
                super.keyDown(with: event)
            }
        }
    }
}

// MARK: - SearchResultCellView
final class SearchResultCellView: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("SearchResultCell")

    private let iconView = NSImageView()
    private let titleField = NSTextField(labelWithString: "")
    private let detailField = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier

        iconView.contentTintColor = .secondaryLabelColor
        iconView.translatesAutoresizingMaskIntoConstraints = false
        titleField.lineBreakMode = .byTruncatingTail
        titleField.font = .systemFont(ofSize: NSFont.systemFontSize)
        titleField.translatesAutoresizingMaskIntoConstraints = false
        titleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        detailField.lineBreakMode = .byTruncatingTail
        detailField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detailField.textColor = .secondaryLabelColor
        detailField.translatesAutoresizingMaskIntoConstraints = false
        detailField.setContentHuggingPriority(.required, for: .horizontal)

        addSubview(iconView)
        addSubview(titleField)
        addSubview(detailField)
        imageView = iconView
        textField = titleField
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),

            titleField.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            titleField.centerYAnchor.constraint(equalTo: centerYAnchor),

            detailField.leadingAnchor.constraint(greaterThanOrEqualTo: titleField.trailingAnchor, constant: 8),
            detailField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            detailField.centerYAnchor.constraint(equalTo: centerYAnchor),
            detailField.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.3)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: SearchResultItem) {
        iconView.image = NSImage(systemSymbolName: item.symbolName, accessibilityDescription: nil)
        titleField.stringValue = item.title
        detailField.stringValue = item.detail ?? ""
        detailField.isHidden = item.detail == nil
    }
}

extension DependencyValues {
    var searchWindowController: SearchWindowController {
        get { self[SearchWindowControllerKey.self] }
        set { self[SearchWindowControllerKey.self] = newValue }
    }

    private enum SearchWindowControllerKey: DependencyKey {
        static let liveValue: SearchWindowController = MainActor.assumeIsolated { SearchWindowController() }
    }
}
