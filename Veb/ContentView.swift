//
//  ContentView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import AppKit

private func hideWindowTitle(_ window: NSWindow?) {
	guard let window = window else { return }
	window.titleVisibility = .hidden
	window.title = ""
}

private enum ChromeMetrics {
	static let verticalContentInset: CGFloat = 12
	static let elementShrink: CGFloat = 4
	static let interItemSpacing: CGFloat = 12
	static let toolbarRightInset: CGFloat = 8
	static let toolbarLeftInsetAfterTraffic: CGFloat = 8
	static let tabCapsuleBaseWidth: CGFloat = 60
	static let centerOverlayBaseWidth: CGFloat = 240
	static let hoverHideDelay: TimeInterval = 0.18
	static let animationDuration: TimeInterval = 0.22
	static let hideOffsetExtra: CGFloat = 16
	static let edgeAppearOffset: CGFloat = 10
	static var springAnimation: Animation { .spring(response: 0.36, dampingFraction: 0.6) }
	// Hard-coded hover bar height to match unified NSToolbar appearance
	static let hoverBarHeight: CGFloat = 52
	// Extra left padding for top overlay to clear traffic lights
	static let topLeftTrafficPadding: CGFloat = 96
	// Gradient extension above/below the bar for prominent overlay
	static let gradientExtraHeight: CGFloat = 28
	// Blur radius to animate on the hoverbar itself
	static let hoverBlurRadius: CGFloat = 8
	// Tab typography and padding
	static let tabFontSize: CGFloat = 16
	static let tabInnerHorizontalPadding: CGFloat = 10
}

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
	@AppStorage("barPosition") private var barPosition: String = "bottom" // "top" or "bottom"

	@Environment(\.colorScheme) private var colorScheme

	private func updateWindowBackground() {
		guard let window = NSApplication.shared.windows.first else { return }
		// Use a simple explicit background so the initial empty webview doesn't show white on dark mode
		if colorScheme == .dark {
			window.backgroundColor = NSColor.black
			window.isOpaque = false
		} else {
			window.backgroundColor = NSColor.white
			window.isOpaque = true
		}
		// Also ensure contentView has matching clear background so overlays draw correctly
		window.contentView?.wantsLayer = true
		window.contentView?.layer?.backgroundColor = window.backgroundColor?.cgColor
	}

    var body: some View {
		ZStack(alignment: .bottom) {
			// Web content
			CEFWebView(urlString: tabs[currentIndex].url)
                .ignoresSafeArea()
		}
		.overlay(alignment: .top) {
			ZStack(alignment: .top) {
				ToolbarHoverController()
					.frame(height: ChromeMetrics.hoverBarHeight)
			if barPosition == "top" {
					HoverBarOverlay(position: .top, barHeight: ChromeMetrics.hoverBarHeight, isVisible: $isBarVisible, onPlus: addNewTab)
						.ignoresSafeArea(.all, edges: .top)
				}
			}
		}
		.toolbarBackground(.hidden, for: .windowToolbar)
		.onReceive(NotificationCenter.default.publisher(for: .TopBarPlusTapped)) { _ in
			addNewTab()
			ensureHiddenTitle()
		}
		.onAppear {
			ensureHiddenTitle()
			updateWindowBackground()
		}
		.onChange(of: barPosition) { _, _ in ensureHiddenTitle() }
		.onChange(of: colorScheme) { _, _ in updateWindowBackground() }
		.overlay(alignment: .bottom) {
			if barPosition == "bottom" {
				HoverBarOverlay(position: .bottom, barHeight: ChromeMetrics.hoverBarHeight, isVisible: $isBarVisible, onPlus: addNewTab)
					.ignoresSafeArea(.all, edges: .bottom)
			}
		}
    }

    private func addNewTab() {
		let new = TabData(title: "New tab", url: "https://ya.ru")
        tabs.append(new)
		currentIndex = tabs.count - 1
		ensureHiddenTitle()
	}

	private func ensureHiddenTitle() {
		if let window = NSApplication.shared.windows.first {
			window.titleVisibility = .hidden
			window.title = ""
		}
	}
}

// MARK: - SwiftUI Tab Bar Content
private struct TabBarChrome: View {
	let barHeight: CGFloat
	let onPlus: (() -> Void)?

	var contentHeight: CGFloat { max(0, barHeight - ChromeMetrics.verticalContentInset) }
	var elementHeight: CGFloat { max(0, contentHeight - ChromeMetrics.elementShrink) }

	var body: some View {
		HStack(spacing: ChromeMetrics.interItemSpacing) {
			// Scroll area fills all remaining width up to the plus button
			ZStack {
				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: ChromeMetrics.interItemSpacing) {
						// Ten sample text tabs
						ForEach(0..<40, id: \.self) { idx in
							ZStack {
								Text("Tab \(idx + 1)")
									.font(.system(size: ChromeMetrics.tabFontSize, weight: .semibold))
									.foregroundStyle(.primary)
							}
							.frame(height: elementHeight)
							.padding(.horizontal, ChromeMetrics.tabInnerHorizontalPadding)
							.contentShape(Rectangle())
						}
					}
				}
				.background(Color.clear)
				.frame(height: contentHeight)

				// Center capsule overlay above the scroll view
				Capsule()
					.fill(Color.clear)
					.frame(width: ChromeMetrics.centerOverlayBaseWidth - ChromeMetrics.elementShrink, height: elementHeight)
					.glassEffect(.clear.interactive(), in: Capsule())
					.zIndex(1)
					.allowsHitTesting(false)
			}
			.frame(maxWidth: .infinity)

			// Plus button (circle), slightly smaller than the full content height
			Button(action: { onPlus?() ?? NotificationCenter.default.post(name: .TopBarPlusTapped, object: nil) }) {
				Image(systemName: "plus")
					.font(.system(size: 16, weight: .semibold))
			}
			.buttonStyle(.plain)
			.frame(width: elementHeight, height: elementHeight)
			.background(Color.clear, in: Circle())
			.glassEffect(.clear.interactive(), in: Circle())
		}
		.frame(height: barHeight)
	}
}

private extension Notification.Name {
	static let TopBarPlusTapped = Notification.Name("TopBarPlusTapped")
}

private enum HoverPosition { case top, bottom }

private struct HoverBarOverlay: View {
	let position: HoverPosition
	let barHeight: CGFloat
	@Binding var isVisible: Bool
	let onPlus: () -> Void

	var edgeOffset: CGFloat { ChromeMetrics.edgeAppearOffset }
	var appearAnimation: Animation { ChromeMetrics.springAnimation }

	@Environment(\.colorScheme) private var colorScheme

	private var overlayColor: Color {
		switch colorScheme {
		case .dark: return Color.black
		default: return Color.white
		}
	}

	private var gradientHeight: CGFloat { barHeight + ChromeMetrics.gradientExtraHeight }

	var body: some View {
		ZStack(alignment: position == .top ? .top : .bottom) {
			// Hover tracker using SwiftUI onHover (covers the extended gradient area)
			Rectangle()
				.fill(Color.clear)
				.frame(height: barHeight + ChromeMetrics.gradientExtraHeight)
				.onHover { hovering in
					if hovering {
						withAnimation(appearAnimation) { isVisible = true }
					} else {
						withAnimation(appearAnimation) { isVisible = false }
					}
				}

			// Prominent gradient overlay (theme-aware) extended above/below the bar
			LinearGradient(
				colors: [overlayColor, overlayColor.opacity(0.0)],
				startPoint: position == .top ? .top : .bottom,
				endPoint: position == .top ? .bottom : .top
			)
				.frame(height: gradientHeight)
				.offset(y: position == .top ? -ChromeMetrics.gradientExtraHeight/2 : ChromeMetrics.gradientExtraHeight/2)
				.opacity(isVisible && shouldShow ? 1 : 0)
				.animation(appearAnimation, value: isVisible)
				.allowsHitTesting(false)

			// The actual chrome content
			if shouldShow {
				TabBarChrome(barHeight: barHeight, onPlus: onPlus)
					.padding(.leading, position == .top ? ChromeMetrics.topLeftTrafficPadding : 0)
					.padding(.trailing, ChromeMetrics.toolbarRightInset)
					.frame(height: barHeight)
					.blur(radius: isVisible ? 0 : ChromeMetrics.hoverBlurRadius)
					.opacity(isVisible ? 1 : 0)
					.offset(y: isVisible ? 0 : (position == .top ? -edgeOffset : edgeOffset))
					.animation(appearAnimation, value: isVisible)
			}
		}
		.frame(height: barHeight + ChromeMetrics.gradientExtraHeight)
		.allowsHitTesting(true)
	}

	// Always show when mounted; parent decides which overlay to mount
	private var shouldShow: Bool { true }
}

private struct ToolbarHoverController: NSViewRepresentable {
	func makeNSView(context: Context) -> NSView {
		let view = HoverView()
		view.wantsLayer = true
		view.layer?.backgroundColor = NSColor.clear.cgColor
		return view
	}

	func updateNSView(_ nsView: NSView, context: Context) {}

	private final class HoverView: NSView {
		private var didAttachToolbar = false
		private var titlebarTracking: NSTrackingArea?
		private var rightClickMonitors: [Any] = []
		private var hideWork: DispatchWorkItem?

		override func viewDidMoveToWindow() {
			super.viewDidMoveToWindow()
			attachToolbarIfNeeded()
			installTrackingIfNeeded()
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

			window.styleMask.insert(.fullSizeContentView)
			window.isMovableByWindowBackground = true
			window.titleVisibility = .hidden
			window.title = ""
			window.titlebarAppearsTransparent = true
			window.titlebarSeparatorStyle = .none
			window.toolbar?.isVisible = true

			let monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .rightMouseUp, .rightMouseDragged]) { [weak self, weak window] event in
				guard let self = self, let win = window else { return event }
				let loc = event.locationInWindow
				if self.point(loc, isInTitlebarOf: win) { return nil }
				return event
			}
			if let m = monitor { rightClickMonitors.append(m) }
		}

		private func installTrackingIfNeeded() {
			guard let titlebar = titlebarView(in: self.window) else { return }
			if let tb = titlebarTracking { titlebar.removeTrackingArea(tb) }
			let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
			let tr = NSTrackingArea(rect: titlebar.bounds, options: options, owner: self, userInfo: nil)
			titlebar.addTrackingArea(tr)
			titlebarTracking = tr
		}

		override func updateTrackingAreas() {
			super.updateTrackingAreas()
			installTrackingIfNeeded()
		}

		override func mouseEntered(with event: NSEvent) {
			super.mouseEntered(with: event)
			hideWork?.cancel()
			setTrafficLightsVisible(true)
		}

		override func mouseExited(with event: NSEvent) {
			super.mouseExited(with: event)
			hideWork?.cancel()
			setTrafficLightsVisible(false)
		}

		private func setTrafficLightsVisible(_ visible: Bool) {
			guard let window = self.window else { return }
			// Ensure title stays hidden
			hideWindowTitle(window)
			// Apply visibility immediately without animating alpha
			if let close = window.standardWindowButton(.closeButton) {
				close.alphaValue = visible ? 1 : 0
				close.isHidden = !visible
			}
			if let mini = window.standardWindowButton(.miniaturizeButton) {
				mini.alphaValue = visible ? 1 : 0
				mini.isHidden = !visible
			}
			if let zoom = window.standardWindowButton(.zoomButton) {
				zoom.alphaValue = visible ? 1 : 0
				zoom.isHidden = !visible
			}
			// Re-assert title state defensively
			window.titleVisibility = .hidden
			window.title = ""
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

		deinit {
			for m in rightClickMonitors { NSEvent.removeMonitor(m) }
		}
	}
}
