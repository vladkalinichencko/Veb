import SwiftUI
import AppKit

// An AppDelegate is used to hook into the application lifecycle events,
// which is the correct place to initialize and terminate the CEF framework.
class AppDelegate: NSObject, NSApplicationDelegate {

    // AppKit display link object (returned by NSScreen.displayLink)
    var screenDisplayLink: AnyObject?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Disable system window tab bar (prevents the blank system tab bar from showing)
        NSWindow.allowsAutomaticWindowTabbing = false

        // If this is a CEF sub-process, exit with the appropriate code early.
        // This is critical for Chromium's multi-process architecture.
        let code = CEFExecuteSubprocessIfNeeded()
        if code >= 0 {
            exit(Int32(code))
        }

        // CEF must initialize on the main thread on macOS (AppKit APIs used internally)
        CEFEnsureInitialized()

        // Start display-synchronized message pump after CEF is initialized
        self.startDisplayLink()
    }

    func startDisplayLink() {
        guard let mainScreen = NSScreen.main else { return }
        // Create the display link and schedule it via dynamic selectors for SDK compatibility.
        let link = mainScreen.displayLink(target: self, selector: #selector(onDisplayLink(_:)))
        screenDisplayLink = link as AnyObject
        _ = screenDisplayLink?.perform(NSSelectorFromString("addToRunLoop:forMode:"), with: RunLoop.main, with: RunLoop.Mode.common.rawValue)
    }

    @objc func onDisplayLink(_ link: Any) {
        CEFDoMessageLoopWork()
    }

    @objc func cefDoMessageLoopWork() {
        CEFDoMessageLoopWork()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Stop the display link and perform any cleanup.
        _ = screenDisplayLink?.perform(NSSelectorFromString("invalidate"))
        screenDisplayLink = nil
        // CEF does not require explicit shutdown on macOS when using the
        // multi-threaded message loop. The OS handles process termination.
    }
}
