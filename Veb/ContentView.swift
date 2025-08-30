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
	static let interItemSpacing: CGFloat = 16
	static let toolbarRightInset: CGFloat = 8
	static let toolbarLeftInsetAfterTraffic: CGFloat = 8
	static let tabCapsuleBaseWidth: CGFloat = 60
	static let centerOverlayBaseWidth: CGFloat = 240
	static let hoverHideDelay: TimeInterval = 0.18
	static let animationDuration: TimeInterval = 0.22
	static let hideOffsetExtra: CGFloat = 16
	static let edgeAppearOffset: CGFloat = 10
	static var springAnimation: Animation { .spring(response: 0.36, dampingFraction: 0.6) }
	// Very steep spring for aggressive snapping to the nearest tab
	static var snapSpring: Animation { .spring(response: 0.15, dampingFraction: 0.95) }
	// Hard-coded hover bar height to match unified NSToolbar appearance
	static let hoverBarHeight: CGFloat = 52
	// Extra left padding for top overlay to clear traffic lights
	static let topLeftTrafficPadding: CGFloat = 80
	// Gradient extension above/below the bar for prominent overlay
	static let gradientExtraHeight: CGFloat = 0
	// Blur radius to animate on the hoverbar itself
	static let hoverBlurRadius: CGFloat = 20
	// Tab typography and padding
	static let tabFontSize: CGFloat = 17
	static let tabInnerHorizontalPadding: CGFloat = 12
	// Tab sizing & icon metrics
	static let tabMinWidth: CGFloat = 88
	static let tabMaxWidth: CGFloat = 220
	static let tabIconSize: CGFloat = 14
	static let tabIconLeadingSpacing: CGFloat = 6
	// Unified shade metrics for plus button and capsule
	static let shadeOpacity: Double = 0.1
	static let shadeBlurRadius: CGFloat = 20
	static let shadeOffset: CGFloat = 1.0
}

struct TabData: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var url: String
    // Loading state for the tab (set by webview integration)
    var isLoading: Bool = false
    var progress: Double = 0.0 // Add progress property to TabData
}

// Simple SwiftUI tab item used in the unified bar
fileprivate struct FaviconViewSmall: View {
    let urlString: String

    var body: some View {
        if let url = guessedFaviconURL(from: urlString) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let img): img
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
                case .failure(_): Image(systemName: "globe").font(.system(size: ChromeMetrics.tabIconSize))
                default: ProgressView().scaleEffect(0.6).frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
                }
            }
        } else {
            Image(systemName: "globe").font(.system(size: ChromeMetrics.tabIconSize))
        }
    }

    private func guessedFaviconURL(from urlString: String) -> URL? {
        guard let url = URL(string: urlString), let scheme = url.scheme, let host = url.host else { return nil }
        return URL(string: "\(scheme)://\(host)/favicon.ico")
    }
}

fileprivate struct FaviconOrClose: View {
    let urlString: String
    let showClose: Bool
    let action: () -> Void

    var body: some View {
        Group {
            if showClose {
                Button(action: action) { Image(systemName: "xmark.circle.fill").font(.system(size: ChromeMetrics.tabIconSize, weight: .semibold)) }
                    .buttonStyle(.plain)
            } else {
                FaviconViewSmall(urlString: urlString)
            }
        }
    }
}

fileprivate struct TabBarItemView: View {
    let text: String
    let urlString: String
    let isSelected: Bool
    let height: CGFloat
    let onSelect: () -> Void
    let onClose: () -> Void
    @State private var isHovering: Bool = false
    // loading indicator shown by tab state; fallback false
    var isLoading: Bool = false

    var body: some View {
        HStack(spacing: ChromeMetrics.tabIconLeadingSpacing) {
            if isLoading {
                ProgressView().scaleEffect(0.6).frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
            } else {
                FaviconOrClose(urlString: urlString, showClose: isHovering, action: onClose)
            }

            Text(text)
                .font(.system(size: ChromeMetrics.tabFontSize, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, ChromeMetrics.tabInnerHorizontalPadding)
        .frame(minWidth: ChromeMetrics.tabMinWidth, maxWidth: ChromeMetrics.tabMaxWidth)
        .frame(height: height)
        .foregroundStyle(isSelected ? .primary : .secondary)
        .background(Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
        .onHover { h in isHovering = h }
    }
}

struct ContentView: View {
	@State private var tabs: [TabData] = [TabData(title: "Veb", url: "https://ya.ru")]
	@State private var currentIndex: Int = 0
	@AppStorage("barPosition") private var barPosition: String = "top" // "top" or "bottom"
	@State private var topHoverActive: Bool = false
	@State private var bottomHoverActive: Bool = false

	@State private var pageProgress: Double = 0 // Track overall page loading progress
	@State private var pageIsLoading: Bool = false // Track overall page loading state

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
			CEFWebView(
				urlString: tabs[currentIndex].url,
				externalProgress: $pageProgress,
				externalIsLoading: $pageIsLoading
			)
                .ignoresSafeArea()
                .id("cef-view-\(currentIndex)") // Force SwiftUI to recreate the view when currentIndex changes
		}
		// Very top loading progress line overlay; non-interactive
		.overlay(alignment: .top) {
			if pageIsLoading || pageProgress < 1.0 {
				TopLoadingProgressLine(progress: pageProgress)
					.frame(maxWidth: .infinity, alignment: .topLeading)
					.ignoresSafeArea(.all, edges: .top)
					.allowsHitTesting(false)
			}
		}
		.overlay(alignment: .top) {
			ZStack(alignment: .top) {
				TitlebarHoverTracker(isVisible: $topHoverActive)
					.frame(height: ChromeMetrics.hoverBarHeight)
					.allowsHitTesting(false)
				if barPosition == "top" {
					HoverBarContainer(
						position: .top,
						barHeight: ChromeMetrics.hoverBarHeight,
						isVisible: $topHoverActive,
						tabs: tabs,
						currentIndex: currentIndex,
						onSelect: { idx in currentIndex = idx },
						onClose: { idx in closeTab(at: idx) },
						onPlus: { addNewTab() },
						pageProgress: $pageProgress,
						pageIsLoading: $pageIsLoading
					)
					.ignoresSafeArea(.all, edges: .top)
				}
			}
		}
		.overlay(alignment: .bottom) {
			ZStack(alignment: .bottom) {
				if barPosition == "bottom" {
					BottomHoverTracker(barHeight: ChromeMetrics.hoverBarHeight, isVisible: $bottomHoverActive)
						.frame(height: ChromeMetrics.hoverBarHeight)
						.allowsHitTesting(false)
					HoverBarContainer(
						position: .bottom,
						barHeight: ChromeMetrics.hoverBarHeight,
						isVisible: $bottomHoverActive,
						tabs: tabs,
						currentIndex: currentIndex,
						onSelect: { idx in currentIndex = idx },
						onClose: { idx in closeTab(at: idx) },
						onPlus: { addNewTab() },
						pageProgress: $pageProgress,
						pageIsLoading: $pageIsLoading
					)
					.ignoresSafeArea(.all, edges: .bottom)
				}
			}
		}
		.toolbarBackground(.hidden, for: .windowToolbar)

		.onAppear {
			ensureHiddenTitle()
			updateWindowBackground()
			updateTrafficLightsVisibilityForCurrentMode()
		}
		.onChange(of: barPosition) { _, _ in
			ensureHiddenTitle()
			updateTrafficLightsVisibilityForCurrentMode()
		}
		.onChange(of: colorScheme) { _, _ in updateWindowBackground() }
		.onChange(of: pageProgress) { _, newValue in
			if tabs.indices.contains(currentIndex) {
				tabs[currentIndex].progress = newValue
			}
		}
		.onChange(of: pageIsLoading) { _, newValue in
			if tabs.indices.contains(currentIndex) {
				tabs[currentIndex].isLoading = newValue
			}
		}

    }

    private func addNewTab(urlString: String? = nil) {
		let url = urlString ?? "https://ya.ru"
		let title = readableTitle(for: url)
		let new = TabData(title: title, url: url, isLoading: true, progress: 0.0)
        let insertIndex = min(currentIndex + 1, tabs.count)
        tabs.insert(new, at: insertIndex)
		currentIndex = insertIndex
		ensureHiddenTitle()
	}

	private func updateTrafficLightsVisibilityForCurrentMode() {
		guard let window = NSApplication.shared.windows.first else { return }
		let trafficLightButtons = [
			window.standardWindowButton(.closeButton),
			window.standardWindowButton(.miniaturizeButton),
			window.standardWindowButton(.zoomButton)
		].compactMap { $0 }
		// Hide in both modes by default; top mode hover tracker shows them when hovering.
		let shouldBeVisible = false
		trafficLightButtons.forEach { btn in
			btn.alphaValue = shouldBeVisible ? 1.0 : 0.0
			btn.isHidden = false
			btn.isEnabled = true
		}
	}

	private func closeTab(at index: Int) {
		guard tabs.indices.contains(index) else { return }
		tabs.remove(at: index)
		if tabs.isEmpty {
			addNewTab()
			return
		}
		if currentIndex >= tabs.count { currentIndex = max(0, tabs.count - 1) }
	}

	private func readableTitle(for urlString: String) -> String {
		guard let url = URL(string: urlString) else { return urlString }
		if let titleHost = url.host, !titleHost.isEmpty { return titleHost }
		return urlString
	}

	private func ensureHiddenTitle() {
		if let window = NSApplication.shared.windows.first {
			window.titleVisibility = .hidden
			window.title = ""
		}
	}
}

// Synced scroll helpers removed — using a single ScrollView to avoid constraint recursion

// MARK: - SwiftUI Tab Bar Content
private struct TabBarChrome: View {
	let tabs: [TabData]
	let currentIndex: Int
	let onSelect: (Int) -> Void
	let onClose: (Int) -> Void
	let barHeight: CGFloat
	let onPlus: (() -> Void)?

	@State private var scrollSelection: UUID?

	var viewportWidth: CGFloat { ChromeMetrics.centerOverlayBaseWidth - ChromeMetrics.elementShrink }

	var contentHeight: CGFloat { max(0, barHeight - ChromeMetrics.verticalContentInset) }
	var elementHeight: CGFloat { max(0, contentHeight - ChromeMetrics.elementShrink) }

	var body: some View {
		HStack(spacing: ChromeMetrics.interItemSpacing) {
			ZStack {
				Capsule()
					.fill(.clear)
					.frame(width: viewportWidth, height: elementHeight)
					.glassEffect(.clear.interactive(), in: Capsule())
					.shadow(color: .black.opacity(ChromeMetrics.shadeOpacity), radius: ChromeMetrics.shadeBlurRadius, x: 0, y: ChromeMetrics.shadeOffset)
					.allowsHitTesting(false)

				GeometryReader { proxy in
					let viewportHalf = proxy.size.width / 2
					ScrollView(.horizontal, showsIndicators: false) {
						HStack(spacing: ChromeMetrics.interItemSpacing) {
							ForEach(Array(tabs.enumerated()), id: \.element.id) { idx, tab in
								TabBarItemView(
									text: tab.title.isEmpty ? tab.url : tab.title,
									urlString: tab.url,
									isSelected: idx == currentIndex,
									height: elementHeight,
									onSelect: {
										onSelect(idx)
										scrollSelection = tab.id
									},
									onClose: { onClose(idx) },
									isLoading: tab.isLoading
								)
								.id(tab.id)
								.scrollTransition(.animated) { content, phase in
									content
										.scaleEffect(phase.isIdentity ? 1.0 : 0.96)
										.opacity(phase.isIdentity ? 1.0 : 0.65)
								}
							}
						}
						.scrollTargetLayout()
					}
					.contentMargins(.horizontal, viewportHalf)
					.defaultScrollAnchor(.center)
					.scrollTargetBehavior(.viewAligned)
					.scrollPosition(id: $scrollSelection)
					.animation(ChromeMetrics.snapSpring, value: scrollSelection)
					.onChange(of: currentIndex) { _, new in
						if tabs.indices.contains(new) {
							scrollSelection = tabs[new].id
						}
					}
					.onChange(of: tabs) { _, _ in
						if tabs.indices.contains(currentIndex) {
							scrollSelection = tabs[currentIndex].id
						} else if let first = tabs.first {
							scrollSelection = first.id
						}
					}
					.onChange(of: scrollSelection) { _, new in
						guard let id = new, let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
						if idx != currentIndex {
							onSelect(idx)
						}
					}
					.onAppear {
						if tabs.indices.contains(currentIndex) {
							scrollSelection = tabs[currentIndex].id
						}
					}
				}
				.frame(height: contentHeight)
			}
			.frame(maxWidth: .infinity)

			Button(action: { onPlus?() }) {
				Image(systemName: "plus")
					.font(.system(size: 16, weight: .semibold))
			}
			.buttonStyle(.plain)
			.frame(width: elementHeight, height: elementHeight)
			.background(Color.clear, in: Circle())
			.glassEffect(.clear.interactive(), in: Circle())
			.shadow(color: .black.opacity(ChromeMetrics.shadeOpacity), radius: ChromeMetrics.shadeBlurRadius, x: 0, y: ChromeMetrics.shadeOffset)
			.zIndex(2)
		}
		.frame(height: barHeight)
	}

// Tab item internals moved to file scope for reuse; nested duplicates removed
}

// Top loading progress line definition
fileprivate struct TopLoadingProgressLine: View {
    let progress: Double

    var body: some View {
        GeometryReader {
            let width = $0.size.width
            let clamped = max(0, min(1, progress))
            Rectangle()
                .fill(.blue)
                .frame(width: width * clamped)
                .animation(.easeOut(duration: 0.15), value: clamped)
        }
        .frame(height: 2) // Standard height for a loading bar
    }
}

// Removed unused carousel/favicon components for simplification

// Removed entire carousel implementation for simplification

// Notifications removed – not used in simplified flow

private enum HoverPosition { case top, bottom }
// MARK: - AppKit-backed titlebar hover tracker
private struct TitlebarHoverTracker: NSViewRepresentable {
	@Binding var isVisible: Bool

	func makeNSView(context: Context) -> NSView {
		let v = TrackerView()
		v.wantsLayer = true
		v.layer?.backgroundColor = NSColor.clear.cgColor
		v.visibilityHandler = { hovering in
			DispatchQueue.main.async { self.isVisible = hovering }
		}
		return v
	}

	func updateNSView(_ nsView: NSView, context: Context) {
		// No updates needed, as TrackerView handles its own hovering state via NSTrackingArea
	}

	final class TrackerView: NSView {
		var visibilityHandler: ((Bool) -> Void)?
		private var tracking: NSTrackingArea?
		private weak var trackingOwnerView: NSView?
		private var resizeObserver: NSObjectProtocol?
		
		override func viewDidMoveToWindow() {
			super.viewDidMoveToWindow()
			installTracking()
			observeWindowResize()
			updateHoverStateForCurrentMouseLocation()
		}
		
		override func viewWillMove(toWindow newWindow: NSWindow?) {
			super.viewWillMove(toWindow: newWindow)
			removeWindowResizeObserver()
		}
	
		deinit {
			removeWindowResizeObserver()
			if let t = tracking, let owner = trackingOwnerView { owner.removeTrackingArea(t) }
		}

		private func installTracking() {
			guard let window = self.window, let frameView = window.contentView?.superview else { return }
			if let t = tracking, let owner = trackingOwnerView { owner.removeTrackingArea(t) }
			let full = frameView.bounds
			let rect = NSRect(x: 0, y: full.height - ChromeMetrics.hoverBarHeight, width: full.width, height: ChromeMetrics.hoverBarHeight)
			let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow]
			let tr = NSTrackingArea(rect: rect, options: options, owner: self, userInfo: nil)
			frameView.addTrackingArea(tr)
			tracking = tr
			trackingOwnerView = frameView
			updateHoverStateForCurrentMouseLocation()
		}
		
		private func observeWindowResize() {
			guard let window = self.window else { return }
			let nc = NotificationCenter.default
			resizeObserver = nc.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) { [weak self] _ in
				self?.installTracking()
			}
			// Also observe entering/exiting fullscreen to re-install tracking and recompute hover state
			let willEnter = NSWindow.willEnterFullScreenNotification
			let willExit = NSWindow.willExitFullScreenNotification
			let didEnter = NSWindow.didEnterFullScreenNotification
			let didExit = NSWindow.didExitFullScreenNotification
			[nc.addObserver(forName: willEnter, object: window, queue: .main) { [weak self] _ in self?.installTracking() },
			 nc.addObserver(forName: willExit, object: window, queue: .main) { [weak self] _ in self?.installTracking() },
			 nc.addObserver(forName: didEnter, object: window, queue: .main) { [weak self] _ in self?.installTracking() },
			 nc.addObserver(forName: didExit, object: window, queue: .main) { [weak self] _ in self?.installTracking() }]
			.forEach { obs in
				// Chain observers into one token if desired; for simplicity, we rely on window deallocation cleanup
				_ = obs
			}
		}
		
		private func removeWindowResizeObserver() {
			if let obs = resizeObserver { NotificationCenter.default.removeObserver(obs) }
			resizeObserver = nil
		}

		override func mouseEntered(with event: NSEvent) { setHover(true) }
		override func mouseExited(with event: NSEvent) { setHover(false) }
		override func mouseMoved(with event: NSEvent) { updateHoverStateForCurrentMouseLocation() }

		private func setHover(_ hovering: Bool) {
			guard let window = self.window else { return }
			let shouldShow = window.styleMask.contains(.fullScreen) || hovering
			let trafficLightButtons = [
				window.standardWindowButton(.closeButton),
				window.standardWindowButton(.miniaturizeButton),
				window.standardWindowButton(.zoomButton)
			].compactMap { $0 }

			trafficLightButtons.forEach { btn in
				btn.alphaValue = shouldShow ? 1.0 : 0.0
				btn.isHidden = false
				btn.isEnabled = true
			}
			hideWindowTitle(window)
			visibilityHandler?(shouldShow)
		}

		private func updateHoverStateForCurrentMouseLocation() {
			guard let window = self.window, let frameView = window.contentView?.superview else { return }
			if window.styleMask.contains(.fullScreen) {
				setHover(true)
				return
			}
			let mouseInWindow = window.mouseLocationOutsideOfEventStream
			let full = frameView.bounds
			let topRect = NSRect(x: 0, y: full.height - ChromeMetrics.hoverBarHeight, width: full.width, height: ChromeMetrics.hoverBarHeight)
			setHover(topRect.contains(mouseInWindow))
		}
	}
}

// MARK: - Bottom hover tracker (stable NSTrackingArea at window bottom)
private struct BottomHoverTracker: NSViewRepresentable {
	let barHeight: CGFloat
	@Binding var isVisible: Bool

	func makeNSView(context: Context) -> NSView {
		let v = TrackerView(barHeight: barHeight)
		v.visibilityHandler = { hovering in
			DispatchQueue.main.async { self.isVisible = hovering }
		}
		return v
	}

	func updateNSView(_ nsView: NSView, context: Context) {
		if let tv = nsView as? TrackerView { tv.barHeight = barHeight; tv.installTracking() }
	}

	final class TrackerView: NSView {
		var barHeight: CGFloat
		var visibilityHandler: ((Bool) -> Void)?
		private var tracking: NSTrackingArea?
		private weak var trackingOwnerView: NSView?
		private var resizeObserver: NSObjectProtocol?

		init(barHeight: CGFloat) {
			self.barHeight = barHeight
			super.init(frame: .zero)
		}

		required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

		override func viewDidMoveToWindow() {
			super.viewDidMoveToWindow()
			installTracking()
			observeWindowResize()
		}

		override func viewWillMove(toWindow newWindow: NSWindow?) {
			super.viewWillMove(toWindow: newWindow)
			removeWindowResizeObserver()
		}

		deinit {
			removeWindowResizeObserver()
			if let t = tracking, let owner = trackingOwnerView { owner.removeTrackingArea(t) }
		}

		func installTracking() {
			guard let window = self.window, let frameView = window.contentView?.superview else { return }
			if let t = tracking, let owner = trackingOwnerView { owner.removeTrackingArea(t) }
			let full = frameView.bounds
			let rect = NSRect(x: 0, y: 0, width: full.width, height: max(0, barHeight))
			let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInKeyWindow]
			let tr = NSTrackingArea(rect: rect, options: options, owner: self, userInfo: nil)
			frameView.addTrackingArea(tr)
			tracking = tr
			trackingOwnerView = frameView
		}

		private func observeWindowResize() {
			guard let window = self.window else { return }
			let nc = NotificationCenter.default
			resizeObserver = nc.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) { [weak self] _ in
				self?.installTracking()
			}
		}

		private func removeWindowResizeObserver() {
			if let obs = resizeObserver { NotificationCenter.default.removeObserver(obs) }
			resizeObserver = nil
		}

		override func mouseEntered(with event: NSEvent) { visibilityHandler?(true) }
		override func mouseExited(with event: NSEvent) { visibilityHandler?(false) }
	}
}

private struct HoverBarOverlay: View {
	let position: HoverPosition
	let barHeight: CGFloat
	@Binding var isVisible: Bool
	let tabs: [TabData]
	let currentIndex: Int
	let onSelect: (Int) -> Void
	let onClose: (Int) -> Void
	let onPlus: () -> Void
	@Binding var pageProgress: Double // Pass progress here
	@Binding var pageIsLoading: Bool // Pass isLoading here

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
			// Passive hover area; non-interactive so events pass through
			Rectangle()
				.fill(Color.clear)
				.frame(height: barHeight + ChromeMetrics.gradientExtraHeight)
				.allowsHitTesting(false)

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
				GeometryReader { proxy in
					let leftInset: CGFloat = position == .top ? ChromeMetrics.topLeftTrafficPadding : 0
					let rightInset: CGFloat = ChromeMetrics.toolbarRightInset
					let availableWidth: CGFloat = max(0, proxy.size.width - leftInset - rightInset)
					TabBarChrome(
						tabs: tabs,
						currentIndex: currentIndex,
						onSelect: onSelect,
						onClose: onClose,
						barHeight: barHeight,
						onPlus: onPlus
					)
						.frame(width: availableWidth, height: barHeight)
						.position(x: leftInset + availableWidth / 2, y: barHeight / 2)
						.blur(radius: isVisible ? 0 : ChromeMetrics.hoverBlurRadius)
						.opacity(isVisible ? 1 : 0)
						.offset(y: isVisible ? 0 : (position == .top ? -edgeOffset : edgeOffset))
						.animation(appearAnimation, value: isVisible)
				}
				.frame(height: barHeight)
			}
		}
		.frame(height: barHeight + ChromeMetrics.gradientExtraHeight)
	}

	// Always show when mounted; parent decides which overlay to mount
	private var shouldShow: Bool { true }
}

// MARK: - Unified hover bar container (top uses AppKit tracker; bottom uses SwiftUI hover)
private struct HoverBarContainer: View {
	let position: HoverPosition
	let barHeight: CGFloat
	@Binding var isVisible: Bool
	let tabs: [TabData]
	let currentIndex: Int
	let onSelect: (Int) -> Void
	let onClose: (Int) -> Void
	let onPlus: () -> Void
	@Binding var pageProgress: Double
	@Binding var pageIsLoading: Bool

	var body: some View {
		HoverBarOverlay(
			position: position,
			barHeight: barHeight,
			isVisible: $isVisible,
			tabs: tabs,
			currentIndex: currentIndex,
			onSelect: onSelect,
			onClose: onClose,
			onPlus: onPlus,
			pageProgress: $pageProgress,
			pageIsLoading: $pageIsLoading
		)
	}
}
