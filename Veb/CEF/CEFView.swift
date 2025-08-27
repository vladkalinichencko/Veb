import SwiftUI

protocol BrowserControlling: AnyObject {
    func goBack()
    func reload()
    func savePageAs()
    func printPage()
    func inspectElement()
    var canGoBack: Bool { get }
    var canGoForward: Bool { get }
    var currentURL: String { get }
}

// Make CEFContainerView conform to BrowserControlling
extension CEFContainerView: BrowserControlling {
    var canGoBack: Bool { canGoBack() }
    var canGoForward: Bool { canGoForward() }
    var currentURL: String { currentURL() }
}

struct CEFNSViewRepresentable: NSViewRepresentable {
    let urlString: String
    @Binding var controller: BrowserControlling?
    let menuController: BrowserMenuController

    func makeNSView(context: Context) -> CEFContainerView {
        let v = CEFContainerView(frame: .zero)
        v.translatesAutoresizingMaskIntoConstraints = false
        v.loadURLString(urlString)
        
        // Set up context menu callback to UI layer
        v.setContextMenuRequestCallback { point in
            menuController.presentContextMenu(at: point, in: v)
        }
        
        // Set up controller reference asynchronously to avoid state modification during view update
        DispatchQueue.main.async {
            controller = v
            menuController.browserController = v
        }
        return v
    }

    func updateNSView(_ nsView: CEFContainerView, context: Context) {
        let current = nsView.currentURL()
        if current != urlString {
            nsView.loadURLString(urlString)
        }
        
        // Update controller references asynchronously to avoid state modification during view update
        DispatchQueue.main.async {
            controller = nsView
            menuController.browserController = nsView
        }
    }
}

struct CEFWebView: View {
    let urlString: String
    @State private var controller: BrowserControlling?
    @State private var menuController = BrowserMenuController(browserController: nil)
    
    var body: some View {
        CEFNSViewRepresentable(
            urlString: urlString,
            controller: $controller,
            menuController: menuController
        )
    }
}


