//
//  ContentView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import AppKit
import ObjectiveC

// Associated key for storing the right-click monitor on the window
private var kRightClickMonitorKey: UInt8 = 0

struct TabData: Identifiable, Equatable {
	let id = UUID()
	var title: String
	var url: String
}

struct ContentView: View {
	@State private var tabs: [TabData] = [TabData(title: "Yandex", url: "https://ya.ru")]
	@State private var currentIndex: Int = 0

	var body: some View {
		ZStack {
			// Web content fills entire window; show current tab
			if tabs.indices.contains(currentIndex) {
				CEFWebView(urlString: tabs[currentIndex].url)
					.ignoresSafeArea()
			} else {
				Color.clear.ignoresSafeArea()
			}
		}
		.background(TitlebarAccessory {
			TabStripView(tabs: $tabs, currentIndex: $currentIndex)
		})
		.background(WindowConfigurator())
	}
}

// MARK: - Titlebar accessory: host SwiftUI TabStrip inside NSTitlebarAccessoryViewController
private struct TitlebarAccessory<Content: View>: NSViewRepresentable {
	let content: () -> Content

	final class Coordinator {
		var accessory: NSTitlebarAccessoryViewController?
		var hosting: NSHostingView<AnyView>?
	}

	func makeCoordinator() -> Coordinator { Coordinator() }
	func makeNSView(context: Context) -> NSView { NSView() }

	func updateNSView(_ nsView: NSView, context: Context) {
		DispatchQueue.main.async {
			guard let window = nsView.window else { return }

			let anyView = AnyView(content())
			if let hosting = context.coordinator.hosting {
				hosting.rootView = anyView
				hosting.needsLayout = true
			} else {
				let hosting = NoMenuHostingView(rootView: anyView)
				hosting.translatesAutoresizingMaskIntoConstraints = false
				let accessory = NSTitlebarAccessoryViewController()
				accessory.view = hosting
				accessory.layoutAttribute = .top
				context.coordinator.accessory = accessory
				context.coordinator.hosting = hosting
				window.addTitlebarAccessoryViewController(accessory)
				hosting.heightAnchor.constraint(equalToConstant: 44).isActive = true
				if let sv = hosting.superview {
					hosting.leadingAnchor.constraint(equalTo: sv.leadingAnchor).isActive = true
					hosting.trailingAnchor.constraint(equalTo: sv.trailingAnchor).isActive = true
					hosting.topAnchor.constraint(equalTo: sv.topAnchor).isActive = true
					hosting.bottomAnchor.constraint(equalTo: sv.bottomAnchor).isActive = true
				}
			}
		}
	}
}

// MARK: - Window configuration with proper NSToolbar and right-click monitor limited to titlebar
private struct WindowConfigurator: NSViewRepresentable {
	func makeNSView(context: Context) -> NSView { NSView() }
	func updateNSView(_ nsView: NSView, context: Context) {
		DispatchQueue.main.async {
			guard let window = nsView.window else { return }

			// Configure window appearance
			window.titleVisibility = .hidden
			window.titlebarAppearsTransparent = true
			window.title = ""
			window.titlebarSeparatorStyle = .none
			window.toolbarStyle = .unified
			window.styleMask.insert(.fullSizeContentView)
			window.isMovableByWindowBackground = true

			// Make window background transparent to let toolbar blend
			window.isOpaque = false
			window.backgroundColor = NSColor.clear

			// Create and configure toolbar if needed
			if window.toolbar == nil {
				let tb = NSToolbar(identifier: NSToolbar.Identifier("Veb.Toolbar"))
				tb.displayMode = .iconOnly
				tb.sizeMode = .regular
				tb.allowsUserCustomization = false
				tb.autosavesConfiguration = false
				tb.delegate = ToolbarHolder.shared
				window.toolbar = tb
			}

			// Ensure toolbar settings are enforced and visible
			if let tb = window.toolbar {
				tb.allowsUserCustomization = false
				tb.autosavesConfiguration = false
				window.toolbar?.isVisible = true
			}

			// Install local monitor that only swallows right-clicks inside the titlebar area
			if objc_getAssociatedObject(window, &kRightClickMonitorKey) == nil {
				let monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .otherMouseDown]) { event in
					guard let w = event.window else { return event }
					// Only act on our window
					if w !== window { return event }
					// Determine titlebar view frame
					if let tbView = window.standardWindowButton(.closeButton)?.superview?.superview {
						let p = event.locationInWindow
						// tbView.frame is in window coordinates' superview; compare using its frame
						if tbView.frame.contains(p) {
							// Swallow right-clicks in titlebar/toolbar area only
							return nil
						}
					}
					return event
				}
				if let monitor = monitor {
					objc_setAssociatedObject(window, &kRightClickMonitorKey, monitor, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
					// Remove monitor when window closes
					NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
						if let m = objc_getAssociatedObject(window, &kRightClickMonitorKey) {
							NSEvent.removeMonitor(m)
							objc_setAssociatedObject(window, &kRightClickMonitorKey, nil, .OBJC_ASSOCIATION_ASSIGN)
						}
					}
				}
			}
		}
	}
}

private final class ToolbarHolder { static let shared = ToolbarDelegate() }

private final class ToolbarDelegate: NSObject, NSToolbarDelegate {
	func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		return [.flexibleSpace, NSToolbarItem.Identifier("PlusButton")]
	}

	func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		return [.flexibleSpace, NSToolbarItem.Identifier("PlusButton")]
	}

	func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
		if itemIdentifier == NSToolbarItem.Identifier("PlusButton") {
			let item = NSToolbarItem(itemIdentifier: itemIdentifier)
			// Host SwiftUI plus button; let it size naturally
			let plusView = NSHostingView(rootView: PlusButtonView())
			item.view = plusView
			item.label = "Add"
			item.toolTip = "Add new tab"
			return item
		}
		return nil
	}
}

private struct PlusButtonView: View {
	var body: some View {
		Button(action: { /* hook: create new tab/window */ }) {
			Image(systemName: "plus")
				.font(.system(size: 15, weight: .semibold))
		}
		.buttonStyle(.borderless)
		.controlSize(.large)
		.glassEffect(.regular, in: Circle())
	}
}

// MARK: - Tab strip (simple Safari-like pills)
private struct TabStripView: View {
	@Binding var tabs: [TabData]
	@Binding var currentIndex: Int

	var body: some View {
		ScrollView(.horizontal, showsIndicators: false) {
			HStack(spacing: 8) {
				ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
					Button(action: { currentIndex = index }) {
						HStack(spacing: 8) {
							Image(systemName: "globe")
							Text(tab.title)
								.font(.system(size: 13, weight: .semibold))
						}
						.padding(.horizontal, 12)
						.padding(.vertical, 8)
						.background(
							Group {
								if index == currentIndex {
									Capsule().fill(.ultraThinMaterial)
								} else {
									Color.clear
								}
							}
						)
						.clipShape(Capsule())
					}
					.buttonStyle(.plain)
				}
				Button(action: addNewTab) {
					Image(systemName: "plus")
						.padding(8)
						.background(.ultraThinMaterial, in: Circle())
				}
			}
			.padding(.horizontal, 10)
		}
		.frame(height: 44)
	}

	private func addNewTab() {
		let new = TabData(title: "New Tab", url: "https://ya.ru")
		tabs.append(new)
		currentIndex = tabs.count - 1
	}
}

// Hosting view that suppresses the toolbar contextual menu for accessory hosting
private final class NoMenuHostingView: NSHostingView<AnyView> {
	override func menu(for event: NSEvent) -> NSMenu? { nil }
	override func rightMouseDown(with event: NSEvent) { /* swallow */ }
}

#Preview {
	ContentView()
}
