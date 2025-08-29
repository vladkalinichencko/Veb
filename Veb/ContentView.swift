//
//  ContentView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import AppKit

struct TabData: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var url: String
}

struct ContentView: View {
	@State private var tabs: [TabData] = [TabData(title: "Veb", url: "https://ya.ru")]
	@State private var currentIndex: Int = 0
	@State private var isBarVisible: Bool = false
	@State private var hideWork: DispatchWorkItem? = nil

    var body: some View {
		ZStack(alignment: .bottom) {
			// Web content
			CEFWebView(urlString: tabs[currentIndex].url)
                    .ignoresSafeArea()

			// Invisible hover strip at bottom that controls bar visibility
			Rectangle()
				.fill(Color.clear)
				.contentShape(Rectangle())
				.frame(height: 72)
				.onHover { over in
					if over {
						hideWork?.cancel()
						withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { isBarVisible = true }
            } else {
						hideWork?.cancel()
						let w = DispatchWorkItem {
							withAnimation(.easeOut(duration: 0.22)) { isBarVisible = false }
						}
						hideWork = w
						DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: w)
					}
				}

			// Bottom bar
			BottomBarView(tabs: $tabs, currentIndex: $currentIndex, isVisible: isBarVisible)
				.padding(.bottom, safeAreaBottom())
				.animation(.easeOut(duration: 0.22), value: isBarVisible)
		}
		.overlay(alignment: .top) {
			ToolbarHoverController()
				.frame(height: 36)
		}
	}

	private func safeAreaBottom() -> CGFloat {
		// small helper to avoid overlap with dock areas
		if let window = NSApplication.shared.windows.first {
			return window.contentLayoutRect.minY
		}
		return 0
	}
}

private struct BottomBarView: View {
	@Binding var tabs: [TabData]
	@Binding var currentIndex: Int
	let isVisible: Bool

    var body: some View {
		HStack(spacing: 12) {
			// left: sample traffic-lights look
			HStack(spacing: 6) {
				Circle().fill(Color.red.opacity(0.9)).frame(width: 12, height: 12)
				Circle().fill(Color.yellow.opacity(0.9)).frame(width: 12, height: 12)
				Circle().fill(Color.green.opacity(0.9)).frame(width: 12, height: 12)
			}
			.padding(.leading, 10)

			// tabs
                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
					ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
						Button(action: { currentIndex = index }) {
                                        Text(tab.title)
								.font(.system(size: 13, weight: .semibold))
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
				}
			}

			Spacer()

			// plus button
			Button(action: addTab) {
				Image(systemName: "plus")
					.font(.system(size: 16, weight: .semibold))
			}
			.buttonStyle(.plain)
			.frame(width: 40, height: 40)
			.background(.ultraThinMaterial, in: Circle())
			.glassEffect(.regular, in: Circle())
			.padding(.trailing, 12)
		}
		.padding(.horizontal, 8)
		.padding(.vertical, 10)
		.background(
			RoundedRectangle(cornerRadius: 14, style: .continuous)
				.fill(.ultraThinMaterial)
		)
		.padding(.horizontal, 12)
		.offset(y: isVisible ? 0 : 80)
		.opacity(isVisible ? 1 : 0)
	}

	private func addTab() {
		let new = TabData(title: "New tab", url: "https://ya.ru")
		tabs.append(new)
		currentIndex = tabs.count - 1
    }
}

#Preview {
    ContentView()
}

// Minimal AppKit controller that attaches an NSToolbar and hides/shows it and the traffic lights on hover
private struct ToolbarHoverController: NSViewRepresentable {
	func makeNSView(context: Context) -> NSView {
		let view = HoverView()
		view.wantsLayer = true
		view.layer?.backgroundColor = NSColor.clear.cgColor
		return view
	}

	func updateNSView(_ nsView: NSView, context: Context) {}

	private final class HoverView: NSView {
		private var tracking: NSTrackingArea?
		private var titlebarTracking: NSTrackingArea?
		private var didAttachToolbar = false
		private var rightClickMonitors: [Any] = []
		private var hideWork: DispatchWorkItem?

		override func viewDidMoveToWindow() {
			super.viewDidMoveToWindow()
			attachToolbarIfNeeded()
		}

		private func attachToolbarIfNeeded() {
			guard let window = self.window, didAttachToolbar == false else { return }
			didAttachToolbar = true

			if window.toolbar == nil {
				let tb = NSToolbar(identifier: "SystemToolbar")
				tb.allowsUserCustomization = false
				tb.autosavesConfiguration = false
				tb.displayMode = .iconOnly
				tb.sizeMode = .regular
				window.toolbarStyle = .unified
				window.toolbar = tb
			}
			window.titleVisibility = .hidden
			window.titlebarAppearsTransparent = true
			window.titlebarSeparatorStyle = .none
			window.toolbar?.isVisible = true

			// Intercept right-clicks only in the titlebar/toolbar region to suppress customization menu
			let monitor1 = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .rightMouseUp, .rightMouseDragged]) { [weak self, weak window] event in
				guard let self = self, let win = window else { return event }
				let loc = event.locationInWindow
				if self.point(loc, isInTitlebarOf: win) {
					return nil // swallow context menu in titlebar
				}
				return event
			}
			if let m = monitor1 { rightClickMonitors.append(m) }
		}

		override func updateTrackingAreas() {
			super.updateTrackingAreas()
			if let t = tracking { removeTrackingArea(t) }
			let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
			let t = NSTrackingArea(rect: self.bounds, options: options, owner: self, userInfo: nil)
			self.addTrackingArea(t)
			self.tracking = t

			// Also track the real titlebar/toolbar view so hovering over it keeps chrome visible
			if let tb = titlebarTracking, let titlebar = titlebarView(in: self.window) {
				titlebar.removeTrackingArea(tb)
				titlebarTracking = nil
			}
			if let titlebar = titlebarView(in: self.window) {
				let tr = NSTrackingArea(rect: titlebar.bounds, options: options, owner: self, userInfo: nil)
				titlebar.addTrackingArea(tr)
				titlebarTracking = tr
			}
		}

		override func mouseEntered(with event: NSEvent) {
			super.mouseEntered(with: event)
			hideWork?.cancel()
			setChromeVisible(true)
		}

		override func mouseExited(with event: NSEvent) {
			super.mouseExited(with: event)
			hideWork?.cancel()
			let w = DispatchWorkItem { [weak self] in
				guard let self = self, let win = self.window else { return }
				let loc = win.mouseLocationOutsideOfEventStream
				if self.point(loc, isInTitlebarOf: win) == false, self.point(loc, isInSelf: self) == false {
					self.setChromeVisible(false)
				}
			}
			hideWork = w
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: w)
		}

		private func titlebarView(in window: NSWindow?) -> NSView? {
			guard let window = window else { return nil }
			return window.standardWindowButton(.closeButton)?.superview
		}

		private func point(_ pointInWindow: NSPoint, isInTitlebarOf window: NSWindow) -> Bool {
			guard let titlebar = titlebarView(in: window) else { return false }
			let p = titlebar.convert(pointInWindow, from: nil)
			return titlebar.bounds.contains(p)
		}

		private func point(_ pointInWindow: NSPoint, isInSelf view: NSView) -> Bool {
			let p = view.convert(pointInWindow, from: nil)
			return view.bounds.contains(p)
		}

		deinit {
			for m in rightClickMonitors { NSEvent.removeMonitor(m) }
		}

		private func setChromeVisible(_ visible: Bool) {
			guard let window = self.window else { return }
			NSAnimationContext.runAnimationGroup({ ctx in
				ctx.duration = 0.22
				// Fade the entire titlebar (toolbar background) in/out
				if let titlebar = titlebarView(in: window) {
					titlebar.animator().alphaValue = visible ? 1 : 0
				}
				if let close = window.standardWindowButton(.closeButton) {
					close.animator().alphaValue = visible ? 1 : 0
				}
				if let mini = window.standardWindowButton(.miniaturizeButton) {
					mini.animator().alphaValue = visible ? 1 : 0
				}
				if let zoom = window.standardWindowButton(.zoomButton) {
					zoom.animator().alphaValue = visible ? 1 : 0
				}
			}, completionHandler: {
				if let close = window.standardWindowButton(.closeButton) {
					close.isHidden = !visible
				}
				if let mini = window.standardWindowButton(.miniaturizeButton) {
					mini.isHidden = !visible
				}
				if let zoom = window.standardWindowButton(.zoomButton) {
					zoom.isHidden = !visible
				}
			})
		}
	}
}
