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
    @Binding var progress: Double
    @Binding var isLoading: Bool

    func makeNSView(context: Context) -> CEFContainerView {
        let v = CEFContainerView(frame: .zero)
        v.translatesAutoresizingMaskIntoConstraints = false
        v.loadURLString(urlString)
        context.coordinator.lastRequestedURL = urlString
        
        // Set up context menu callback to UI layer
        v.setContextMenuRequestCallback { point in
            menuController.presentContextMenu(at: point, in: v)
        }
        
        // Observe loading progress/state notifications scoped to this view instance
        let nc = NotificationCenter.default
        context.coordinator.progressObserver = nc.addObserver(forName: NSNotification.Name("CEFLoadingProgressChanged"), object: v, queue: .main) { note in
            if let value = note.userInfo?["progress"] as? NSNumber {
                progress = min(max(value.doubleValue, 0.0), 1.0)
            }
        }
        context.coordinator.stateObserver = nc.addObserver(forName: NSNotification.Name("CEFLoadingStateChanged"), object: v, queue: .main) { note in
            if let value = note.userInfo?["isLoading"] as? NSNumber {
                isLoading = value.boolValue
                if !isLoading { progress = 1.0 }
            }
        }

        // Set up controller reference asynchronously to avoid state modification during view update
        DispatchQueue.main.async {
            controller = v
            menuController.browserController = v
        }
        return v
    }

    func updateNSView(_ nsView: CEFContainerView, context: Context) {
        // Only trigger a load when the intended URL changes from SwiftUI state,
        // not when the page navigates via redirects/links. This avoids reload loops.
        if context.coordinator.lastRequestedURL != urlString {
            nsView.loadURLString(urlString)
            context.coordinator.lastRequestedURL = urlString
            // Reset progress for the new navigation
            isLoading = true
            progress = 0
        }
        
        // Update controller references asynchronously to avoid state modification during view update
        DispatchQueue.main.async {
            controller = nsView
            menuController.browserController = nsView
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var progressObserver: NSObjectProtocol?
        var stateObserver: NSObjectProtocol?
        var lastRequestedURL: String?

        deinit {
            let nc = NotificationCenter.default
            if let o = progressObserver { nc.removeObserver(o) }
            if let o = stateObserver { nc.removeObserver(o) }
        }
    }
}

struct CEFWebView: View {
    let urlString: String
    // Optional external bindings for progress/loading; if nil, use internal state
    var externalProgress: Binding<Double>? = nil
    var externalIsLoading: Binding<Bool>? = nil

    @State private var internalProgress: Double = 0
    @State private var internalIsLoading: Bool = false
    @State private var controller: BrowserControlling?
    @State private var menuController = BrowserMenuController(browserController: nil)

    private var progressBinding: Binding<Double> {
        externalProgress ?? $internalProgress
    }

    private var isLoadingBinding: Binding<Bool> {
        externalIsLoading ?? $internalIsLoading
    }

    var body: some View {
        ZStack(alignment: .top) {
            CEFNSViewRepresentable(
                urlString: urlString,
                controller: $controller,
                menuController: menuController,
                progress: progressBinding,
                isLoading: isLoadingBinding
            )
        }
    }
}

private struct TopLoadingProgressLine: View {
    let progress: Double
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let clamped = max(0, min(1, progress))
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.clear)
                Rectangle()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.9) : Color.black.opacity(0.9))
                    .frame(width: CGFloat(clamped) * width, height: 2)
                    .animation(.easeOut(duration: 0.15), value: clamped)
            }
        }
        .frame(height: 2)
        .padding(.top, 0)
    }
}


