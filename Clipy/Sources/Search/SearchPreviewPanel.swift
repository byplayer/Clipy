//
//  SearchPreviewPanel.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit

/// Shows the full text of the selected search result beside the search window.
///
/// The panel never becomes key, so the search window keeps keyboard focus while the preview changes.
@MainActor
final class SearchPreviewPanel: NSPanel {
    private static let width: CGFloat = 400
    private static let spacing: CGFloat = 8
    /// Single-line text up to this length is fully visible in the result list, so no preview is shown.
    private static let maximumInlineLength = 60

    private let textView: NSTextView = {
        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = false
        textView.drawsBackground = false
        textView.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 8, height: 12)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        return textView
    }()

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 400),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        isExcludedFromWindowsMenu = true

        let contentView = NSVisualEffectView()
        contentView.material = .popover
        contentView.blendingMode = .behindWindow
        contentView.state = .active
        let scrollView = NSScrollView()
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.autoresizingMask = [.width, .height]
        scrollView.frame = contentView.bounds
        contentView.addSubview(scrollView)
        self.contentView = contentView
    }

    /// Returns the text to preview, or `nil` when the result list already shows the whole text.
    static func previewText(for item: SearchResultItem?) -> String? {
        guard let content = item?.content else { return nil }
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard text.contains(where: \.isNewline) || text.count > maximumInlineLength else { return nil }
        return content
    }

    /// Shows the preview beside `window`, or hides it when there is nothing to preview.
    func update(with item: SearchResultItem?, beside window: NSWindow) {
        guard window.isVisible, let text = Self.previewText(for: item) else {
            orderOut(nil)
            return
        }
        textView.string = text
        textView.scrollToBeginningOfDocument(nil)

        // Prefer the right side of the search window, and use the left side when the screen has no room.
        let windowFrame = window.frame
        let screenFrame = window.screen?.visibleFrame ?? windowFrame
        var originX = windowFrame.maxX + Self.spacing
        if originX + Self.width > screenFrame.maxX {
            originX = windowFrame.minX - Self.spacing - Self.width
        }
        setFrame(NSRect(x: originX, y: windowFrame.minY, width: Self.width, height: windowFrame.height), display: true)
        if parent == nil {
            window.addChildWindow(self, ordered: .above)
        }
        orderFront(nil)
    }
}
