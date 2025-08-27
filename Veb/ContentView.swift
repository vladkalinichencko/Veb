//
//  ContentView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import AppKit
import ObjectiveC
import QuartzCore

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

	// Listen for toolbar plus tapped
	init() {
		NotificationCenter.default.addObserver(forName: NSNotification.Name("VebAddTab"), object: nil, queue: .main) { _ in
			// noop here; handled in onReceive below (avoid mutating @State in init)
		}
	}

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
		.onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("VebAddTab"))) { _ in
			addNewTab()
		}
		.background(WindowConfigurator())
	}

	private func addNewTab() {
		let new = TabData(title: "New Tab", url: "https://ya.ru")
		tabs.append(new)
		currentIndex = tabs.count - 1
	}
}

// MARK: - Titlebar accessory: host SwiftUI TabStrip inside NSTitlebarAccessoryViewController
private struct TitlebarAccessory<Content: View>: NSViewRepresentable {
	let content: () -> Content

	final class Coordinator {
		var accessory: NSTitlebarAccessoryViewController?
		var hosting: TitlebarHostingView?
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
				let hosting = TitlebarHostingView(rootView: anyView)
				hosting.translatesAutoresizingMaskIntoConstraints = false
				let accessory = NSTitlebarAccessoryViewController()
				accessory.view = hosting
				accessory.layoutAttribute = .top
				context.coordinator.accessory = accessory
				context.coordinator.hosting = hosting
				window.addTitlebarAccessoryViewController(accessory)
				hosting.heightAnchor.constraint(equalToConstant: 56).isActive = true
				if let sv = hosting.superview {
					hosting.leadingAnchor.constraint(equalTo: sv.leadingAnchor).isActive = true
					hosting.trailingAnchor.constraint(equalTo: sv.trailingAnchor).isActive = true
					hosting.topAnchor.constraint(equalTo: sv.topAnchor).isActive = true
					hosting.bottomAnchor.constraint(equalTo: sv.bottomAnchor).isActive = true
				}
				// Start hidden until hovered
				hosting.setHidden(true, animated: false)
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
		Button(action: { NotificationCenter.default.post(name: NSNotification.Name("VebAddTab"), object: nil) }) {
			Image(systemName: "plus")
				.font(.system(size: 16, weight: .semibold))
		}
		.buttonStyle(.borderless)
		.controlSize(.regular)
		.frame(width: 40, height: 40)
		.background(.ultraThinMaterial, in: Circle())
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
				// toolbar + button handles adding tabs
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

// Titlebar hosting view that can auto-hide and intercept right-clicks for the titlebar area
private final class TitlebarHostingView: NSHostingView<AnyView> {
    private var trackingArea: NSTrackingArea?
    private var isHiddenState: Bool = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        setupTracking()
        wantsLayer = true
        layer?.masksToBounds = false
    }

    func setupTracking() {
        if let ta = trackingArea {
            removeTrackingArea(ta)
        }
        let opts: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
        trackingArea = NSTrackingArea(rect: bounds, options: opts, owner: self, userInfo: nil)
        if let ta = trackingArea {
            addTrackingArea(ta)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        setHidden(false, animated: true)
    }

    override func mouseExited(with event: NSEvent) {
        setHidden(true, animated: true)
    }

    func setHidden(_ hidden: Bool, animated: Bool) {
        guard hidden != isHiddenState else { return }
        isHiddenState = hidden
        let targetY: CGFloat = hidden ? -bounds.height : 0
        if animated {
            let duration: CFTimeInterval = 0.22
            if let lay = layer {
                // Animate translation.y
                let transAnim = CABasicAnimation(keyPath: "transform.translation.y")
                transAnim.toValue = targetY
                transAnim.duration = duration
                transAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                // Animate opacity
                let alphaAnim = CABasicAnimation(keyPath: "opacity")
                alphaAnim.toValue = hidden ? 0.0 : 1.0
                alphaAnim.duration = duration
                alphaAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

                CATransaction.begin()
                CATransaction.setAnimationDuration(duration)
                lay.add(transAnim, forKey: "transformY")
                lay.add(alphaAnim, forKey: "opacityAnim")
                // Update model layer
                lay.setAffineTransform(CGAffineTransform(translationX: 0, y: targetY))
                lay.opacity = hidden ? 0.0 : 1.0
                CATransaction.commit()
            } else {
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = duration
                    self.alphaValue = hidden ? 0.0 : 1.0
                }, completionHandler: nil)
            }
        } else {
            layer?.setAffineTransform(CGAffineTransform(translationX: 0, y: targetY))
            alphaValue = hidden ? 0.0 : 1.0
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? { nil }
    override func rightMouseDown(with event: NSEvent) { /* swallow */ }
}

#Preview {
	ContentView()
}
