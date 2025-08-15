import SwiftUI

struct CEFNSViewRepresentable: NSViewRepresentable {
    let urlString: String

    func makeNSView(context: Context) -> CEFContainerView {
        CEFEnsureInitialized()
        let v = CEFContainerView(frame: .zero)
        v.translatesAutoresizingMaskIntoConstraints = false
        v.loadURLString(urlString)
        return v
    }

    func updateNSView(_ nsView: CEFContainerView, context: Context) {
        nsView.loadURLString(urlString)
    }
}


