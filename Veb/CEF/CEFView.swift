import SwiftUI

protocol BrowserControlling: AnyObject {
    func goBack()
    func reload()
    func stop()
    func savePageAs()
    func printPage()
    func inspectElement()
    func loadURLString(_ urlString: String)
    func executeJavaScript(_ script: String)
    func zoomIn()
    func zoomOut()
    func setZoomLevel(_ level: Double)
    func zoomLevel() -> Double
    func canGoBack() -> Bool
    func canGoForward() -> Bool
    func currentURL() -> String
}

// Make CEFContainerView conform to BrowserControlling (methods are implemented in Obj‑C)
extension CEFContainerView: BrowserControlling {}

struct CEFNSViewRepresentable: NSViewRepresentable {
    let urlString: String
    @Binding var controller: BrowserControlling?
    let menuController: BrowserMenuController
    @Binding var progress: Double
    @Binding var isLoading: Bool
    @Binding var title: String

    func makeNSView(context: Context) -> CEFContainerView {
        let v = CEFContainerView(frame: .zero)
        v.translatesAutoresizingMaskIntoConstraints = false
        v.loadURLString(urlString)
        context.coordinator.lastRequestedURL = urlString
        
        // Set up context menu callback to UI layer
        v.setContextMenuRequestCallback { (location, hasSelection, selectedText, isEditable, isImage, imageSourceURL, isVideo, videoSourceURL, isLink, linkURL, pageURL) in
            let info = ContextMenuInfo(
                location: location,
                hasSelection: hasSelection,
                selectedText: selectedText as String,
                isEditable: isEditable,
                isImage: isImage,
                imageSourceURL: imageSourceURL as String,
                isVideo: isVideo,
                videoSourceURL: videoSourceURL as String,
                isLink: isLink,
                linkURL: linkURL as String,
                pageURL: pageURL as String
            )
            menuController.presentContextMenu(with: info, in: v)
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
        context.coordinator.titleObserver = nc.addObserver(forName: NSNotification.Name("CEFTitleChanged"), object: v, queue: .main) { note in
            if let newTitle = note.userInfo?["title"] as? String {
                title = newTitle
            }
        }

        // Set up controller reference asynchronously to avoid state modification during view update
        DispatchQueue.main.async {
            if controller !== v {
                controller = v
            }
            if menuController.browserController !== v {
                menuController.browserController = v
            }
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
            if controller !== nsView {
                controller = nsView
            }
            if menuController.browserController !== nsView {
                menuController.browserController = nsView
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var progressObserver: NSObjectProtocol?
        var stateObserver: NSObjectProtocol?
        var titleObserver: NSObjectProtocol?
        var lastRequestedURL: String?

        deinit {
            let nc = NotificationCenter.default
            if let o = progressObserver { nc.removeObserver(o) }
            if let o = stateObserver { nc.removeObserver(o) }
            if let o = titleObserver { nc.removeObserver(o) }
        }
    }
}

struct CEFWebView: View {
    let urlString: String
    // Optional external bindings for progress/loading/title; if nil, use internal state
    var externalProgress: Binding<Double>? = nil
    var externalIsLoading: Binding<Bool>? = nil
    var externalTitle: Binding<String>? = nil
    var externalController: Binding<BrowserControlling?>? = nil

    @State private var internalProgress: Double = 0
    @State private var internalIsLoading: Bool = false
    @State private var internalTitle: String = ""
    @State private var internalController: BrowserControlling?
    @State private var menuController = BrowserMenuController(browserController: nil)

    private var progressBinding: Binding<Double> {
        externalProgress ?? $internalProgress
    }

    private var isLoadingBinding: Binding<Bool> {
        externalIsLoading ?? $internalIsLoading
    }

    private var titleBinding: Binding<String> {
        externalTitle ?? $internalTitle
    }

    private var controllerBinding: Binding<BrowserControlling?> {
        externalController ?? $internalController
    }

    var body: some View {
        ZStack(alignment: .top) {
            CEFNSViewRepresentable(
                urlString: urlString,
                controller: controllerBinding,
                menuController: menuController,
                progress: progressBinding,
                isLoading: isLoadingBinding,
                title: titleBinding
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
