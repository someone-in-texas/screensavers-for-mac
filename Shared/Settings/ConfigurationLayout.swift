import AppKit

/// Adapts an options panel after its controls have been built at their preferred
/// coordinates. The bottom footer stays fixed; only the body scrolls when needed.
enum ConfigurationPanelLayout {
    private static let scrollIdentifier = NSUserInterfaceItemIdentifier("configurationBodyScroll")

    /// Distance from the top, for retaining the viewport across a controls rebuild.
    static func distanceFromTop(in window: NSWindow) -> CGFloat {
        guard let scroll = window.contentView?.subviews.first(where: { $0.identifier == scrollIdentifier }) as? NSScrollView,
              let document = scroll.documentView else { return 0 }
        return max(0, document.bounds.height - scroll.contentView.bounds.maxY)
    }

    /// Build body controls using `preferredHeight`, not the window's current height,
    /// then call this once. Views starting at or above `footerHeight` become the body.
    /// `visibleFrame` permits deterministic small-display tests without changing screens.
    static func apply(to window: NSWindow, preferredHeight: CGFloat, footerHeight: CGFloat = 80,
                      distanceFromTop: CGFloat = 0, visibleFrame: NSRect? = nil) {
        guard let content = window.contentView else { return }
        let screenFrame = visibleFrame ?? window.sheetParent?.screen?.visibleFrame
            ?? window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        let chrome = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: content.bounds.width,
                                                            height: preferredHeight)).height - preferredHeight
        // Leave room for sheet attachment and window placement as well as title chrome.
        let availableHeight = screenFrame.map { max(footerHeight + 80, $0.height - chrome - 48) } ?? preferredHeight
        let height = min(preferredHeight, availableHeight)
        let width = content.bounds.width
        window.setContentSize(NSSize(width: width, height: height))
        let scroll: NSScrollView
        let body: NSView
        if let existing = content.subviews.first(where: { $0.identifier == scrollIdentifier }) as? NSScrollView,
           let document = existing.documentView {
            // Resize existing views in place. Reparenting an active field would end
            // editing and publish or lose its draft during a display transition.
            scroll = existing; body = document
            scroll.frame = NSRect(x: 0, y: footerHeight, width: width, height: height - footerHeight)
        } else {
            body = NSView(frame: NSRect(x: 0, y: 0, width: width, height: preferredHeight - footerHeight))
            for view in content.subviews where view.frame.minY >= footerHeight {
                view.removeFromSuperview()
                view.frame.origin.y -= footerHeight
                body.addSubview(view)
            }
            scroll = NSScrollView(frame: NSRect(x: 0, y: footerHeight, width: width, height: height - footerHeight))
            scroll.identifier = scrollIdentifier
            scroll.hasHorizontalScroller = false
            scroll.scrollerStyle = .overlay
            scroll.autohidesScrollers = true
            scroll.drawsBackground = false
            scroll.documentView = body
            scroll.setAccessibilityLabel("Options settings")
            content.addSubview(scroll)
        }
        scroll.hasVerticalScroller = height < preferredHeight
        window.recalculateKeyViewLoop()
        let maximumOffset = max(0, body.bounds.height - scroll.contentView.bounds.height)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: maximumOffset - min(maximumOffset, max(0, distanceFromTop))))
        scroll.reflectScrolledClipView(scroll.contentView)
    }
}

/// Observe only geometry changes; no rebuild, persistence, or scene work here.
final class ConfigurationLayoutObserver {
    private weak var window: NSWindow?
    private let preferredHeight: CGFloat
    private var observations: [NSObjectProtocol] = []
    private var lastFrame: NSRect?
    init(window: NSWindow, preferredHeight: CGFloat) {
        self.window = window; self.preferredHeight = preferredHeight
        for name in [NSWindow.didChangeScreenNotification, NSWindow.didChangeBackingPropertiesNotification,
                     NSApplication.didChangeScreenParametersNotification] {
            observations.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.adapt()
            })
        }
    }
    private func adapt() {
        guard let window, window.isVisible,
              let frame = (window.sheetParent?.screen ?? window.screen)?.visibleFrame,
              frame != lastFrame else { return }
        lastFrame = frame
        ConfigurationPanelLayout.apply(to: window, preferredHeight: preferredHeight,
            distanceFromTop: ConfigurationPanelLayout.distanceFromTop(in: window), visibleFrame: frame)
    }
    deinit { observations.forEach(NotificationCenter.default.removeObserver) }
}
