//
//  ContentView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import WebKit

struct WebView: NSViewRepresentable {
    let url: URL

	private static let sharedProcessPool = WKProcessPool()

	final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            print("WKWebView didFinish")
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            print("WKWebView didFail: \(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            print("WKWebView didFailProvisional: \(error.localizedDescription)")
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            print("WKWebView web content process terminated; attempting reload once")
            if let currentURL = webView.url {
                webView.load(URLRequest(url: currentURL))
            }
        }

		// Open target=_blank links in the same web view
		func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
			if navigationAction.targetFrame == nil, let request = navigationAction.request as URLRequest? {
				webView.load(request)
			}
			return nil
		}

		// Allow JS alerts to avoid blocking
		func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
			print("JS alert: \(message)")
			completionHandler()
		}

        // Decide policy for links: allow internal schemes, open known externals
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            let lowercased = url.absoluteString.lowercased()
            let scheme = url.scheme?.lowercased() ?? ""

            // Always allow common internal schemes used by WebKit and sites
            let internalSchemes: Set<String> = ["http", "https", "about", "file", "data", "blob", "applewebdata", "javascript"]
            if lowercased == "about:blank" || internalSchemes.contains(scheme) {
                decisionHandler(.allow)
                return
            }

            // Known external schemes we want the system to handle
            let externalSchemes: Set<String> = ["mailto", "tel", "sms", "facetime", "maps"]
            if externalSchemes.contains(scheme) {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }

            // Default: let WebKit decide
            decisionHandler(.allow)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

	func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.defaultWebpagePreferences.preferredContentMode = .desktop
		configuration.websiteDataStore = .default()
		configuration.processPool = Self.sharedProcessPool
		configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.preferences.setValue(true, forKey: "developerExtrasEnabled")
        if #available(macOS 11.0, *) {
            configuration.mediaTypesRequiringUserActionForPlayback = []
        }

		let webView = WKWebView(frame: .zero, configuration: configuration)
		webView.navigationDelegate = context.coordinator
		webView.uiDelegate = context.coordinator
		webView.allowsBackForwardNavigationGestures = true
		webView.allowsLinkPreview = false
        webView.setValue(false, forKey: "drawsBackground")
        if #available(macOS 13.0, *) {
            webView.isInspectable = true
        } else {
            UserDefaults.standard.set(true, forKey: "WebKitDeveloperExtras")
        }

		// Add content rule lists (no DOM injection): block fonts and heavy images on chatgpt.com
		guard let ruleStore = WKContentRuleListStore.default() else {
			print("ContentRule: default store unavailable")
			webView.load(URLRequest(url: url))
			return webView
		}
		let rules = """
		[
		  {
			"trigger": { "url-filter": ".*", "resource-type": ["font"], "if-domain": ["chatgpt.com", "*.chatgpt.com"] },
			"action": { "type": "block" }
		  }
		]
		"""
		ruleStore.compileContentRuleList(forIdentifier: "perf-font-block-chatgpt", encodedContentRuleList: rules) { ruleList, error in
			if let ruleList = ruleList {
				webView.configuration.userContentController.add(ruleList)
				if webView.url != nil { webView.reload() }
			} else if let error = error {
				print("ContentRule compile error: \(error.localizedDescription)")
			}
		}

		// Block heavy WEBP/GIF images on chatgpt.com to reduce decoding/render load
		let mediaRules = """
		[
		  {
			"trigger": { "url-filter": ".*\\.(webp|gif)(\\?.*)?$", "resource-type": ["image"], "if-domain": ["chatgpt.com", "*.chatgpt.com"] },
			"action": { "type": "block" }
		  }
		]
		"""
		ruleStore.compileContentRuleList(forIdentifier: "perf-media-block-chatgpt", encodedContentRuleList: mediaRules) { ruleList, error in
			if let ruleList = ruleList {
				webView.configuration.userContentController.add(ruleList)
				if webView.url != nil { webView.reload() }
			} else if let error = error {
				print("ContentRule compile error: \(error.localizedDescription)")
			}
		}

        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.url != url {
            nsView.load(URLRequest(url: url))
        }
    }
}

struct ContentView: View {
    var body: some View {
        Group {
            #if USE_WK
            WebView(url: URL(string: "https://chatgpt.com")!)
            #else
            CEFNSViewRepresentable(urlString: "https://chatgpt.com")
            #endif
        }
    }
}

#Preview {
    ContentView()
}
