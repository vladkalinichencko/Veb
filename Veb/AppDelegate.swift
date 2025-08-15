import SwiftUI

// An AppDelegate is used to hook into the application lifecycle events,
// which is the correct place to initialize and terminate the CEF framework.
class AppDelegate: NSObject, NSApplicationDelegate {

    var cefTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // If this is a CEF sub-process, exit with the appropriate code early.
        // This is critical for Chromium's multi-process architecture.
        let code = CEFExecuteSubprocessIfNeeded()
        if code >= 0 {
            exit(Int32(code))
        }

        // Initialize CEF on the main thread before any windows or views are created.
        // This ensures thread safety and that the framework is ready when needed.
        CEFEnsureInitialized()

        // Start the external message pump for CEF (required when external_message_pump = true)
        // Use 10ms interval (100Hz) which is a good balance between responsiveness and CPU.
        DispatchQueue.main.async {
            self.cefTimer = Timer.scheduledTimer(timeInterval: 0.01,
                                                 target: self,
                                                 selector: #selector(self.cefDoMessageLoopWork),
                                                 userInfo: nil,
                                                 repeats: true)
        }
    }

    @objc func cefDoMessageLoopWork() {
        CEFDoMessageLoopWork()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Stop the timer and perform any cleanup.
        cefTimer?.invalidate()
        cefTimer = nil
        // CEF does not require explicit shutdown on macOS when using the
        // multi-threaded message loop. The OS handles process termination.
    }
}
