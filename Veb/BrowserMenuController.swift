import SwiftUI
import AppKit

/// Handles browser context menu creation and presentation - separated from engine concerns
final class BrowserMenuController {
    weak var browserController: BrowserControlling?
    
    init(browserController: BrowserControlling?) {
        self.browserController = browserController
    }
    
    /// Present native macOS context menu at the specified point within the given view
    func presentContextMenu(at point: CGPoint, in view: NSView) {
        guard let controller = browserController else { return }
        
        // Convert coordinates: CEF uses bottom-left origin, but menu positioning needs to be flipped
        let flippedY = view.bounds.height - point.y
        let menuPoint = NSPoint(x: point.x, y: flippedY)
        
        let menu = NSMenu(title: "Browser")
        menu.autoenablesItems = false
        
        // Back
        let backItem = NSMenuItem(title: "Back", action: #selector(menuGoBack), keyEquivalent: "")
        backItem.target = self
        backItem.isEnabled = controller.canGoBack
        menu.addItem(backItem)
        
        // Reload
        let reloadItem = NSMenuItem(title: "Reload Page", action: #selector(menuReload), keyEquivalent: "")
        reloadItem.target = self
        menu.addItem(reloadItem)
        
        menu.addItem(.separator())
        
        // Save Page As
        let saveItem = NSMenuItem(title: "Save Page As...", action: #selector(menuSavePageAs), keyEquivalent: "")
        saveItem.target = self
        menu.addItem(saveItem)
        
        // Print
        let printItem = NSMenuItem(title: "Print Page", action: #selector(menuPrintPage), keyEquivalent: "")
        printItem.target = self
        menu.addItem(printItem)
        
        menu.addItem(.separator())
        
        // Inspect Element
        let inspectItem = NSMenuItem(title: "Inspect Element", action: #selector(menuInspectElement), keyEquivalent: "")
        inspectItem.target = self
        menu.addItem(inspectItem)
        
        // Present menu at the click location
        menu.popUp(positioning: nil, at: menuPoint, in: view)
    }
    
    // MARK: - Menu Actions
    
    @objc private func menuGoBack() {
        browserController?.goBack()
    }
    
    @objc private func menuReload() {
        browserController?.reload()
    }
    
    @objc private func menuSavePageAs() {
        browserController?.savePageAs()
    }
    
    @objc private func menuPrintPage() {
        browserController?.printPage()
    }
    
    @objc private func menuInspectElement() {
        browserController?.inspectElement()
    }
}
