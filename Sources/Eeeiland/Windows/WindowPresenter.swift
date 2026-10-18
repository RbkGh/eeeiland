import AppKit
import SwiftUI

/// Shows SwiftUI content in a plain titled window, reusing one `NSWindow` per title.
@MainActor
final class WindowPresenter {
    private var windows: [String: NSWindow] = [:]

    func show<Content: View>(title: String, content: @autoclosure () -> Content,
                           onShow: (() -> Void)? = nil, onClose: (() -> Void)? = nil) {
        let window: NSWindow
        if let existing = windows[title] {
            window = existing
        } else {
            window = NSWindow(contentViewController: NSHostingController(rootView: content()))
            window.title = title
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            windows[title] = window
            if let onClose {
                NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                                       queue: .main) { _ in
                    MainActor.assumeIsolated { onClose() }
                }
            }
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        onShow?()
    }
}
