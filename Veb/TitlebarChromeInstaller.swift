import SwiftUI
import AppKit
import QuartzCore
import ObjectiveC

private var kChromeAnimatorKey: UInt8 = 0

// Installs titlebar chrome: unified toolbar, hover overlay, container animation, accessory with SwiftUI tab strip, and native + button
struct TitlebarChromeInstaller<Content: View>: NSViewRepresentable {
	let tabStrip: Content
	
	func makeNSView(context: Context) -> NSView { NSView() }
	
	func updateNSView(_ nsView: NSView, context: Context) {
		DispatchQueue.main.async {
			guard let window = nsView.window else { return }
			configureWindow(window)
			installToolbarIfNeeded(window)
			installAccessoryIfNeeded(window, content: AnyView(tabStrip))
			installHoverOverlayIfNeeded(window)
		}
	}
	
	private func configureWindow(_ window: NSWindow) {
		window.titleVisibility = .hidden
		window.titlebarAppearsTransparent = true
		window.titlebarSeparatorStyle = .none
		window.toolbarStyle = .unified
		window.styleMask.insert(.fullSizeContentView)
		window.isMovableByWindowBackground = true
		window.backgroundColor = .clear
	}
	
	private func installToolbarIfNeeded(_ window: NSWindow) {
		if window.toolbar == nil {
			let tb = NSToolbar(identifier: NSToolbar.Identifier("Veb.Toolbar"))
			tb.displayMode = .iconOnly
			tb.sizeMode = .regular
			tb.allowsUserCustomization = false
			tb.autosavesConfiguration = false
			tb.delegate = ToolbarPlusDelegate.shared
			window.toolbar = tb
		}
		window.toolbar?.isVisible = true
	}
	
	private func installAccessoryIfNeeded(_ window: NSWindow, content: AnyView) {
		// Avoid duplicates by tagging via associated object on window
		let key = UnsafeRawPointer(bitPattern: 0xC00A)
		if objc_getAssociatedObject(window, key!) != nil { return }
		let hosting = NSHostingView(rootView: content)
		hosting.translatesAutoresizingMaskIntoConstraints = false
		let accessory = NSTitlebarAccessoryViewController()
		accessory.view = hosting
		accessory.layoutAttribute = .top
		window.addTitlebarAccessoryViewController(accessory)
		if let sv = hosting.superview {
			hosting.leadingAnchor.constraint(equalTo: sv.leadingAnchor).isActive = true
			hosting.trailingAnchor.constraint(equalTo: sv.trailingAnchor).isActive = true
			hosting.topAnchor.constraint(equalTo: sv.topAnchor).isActive = true
			hosting.bottomAnchor.constraint(equalTo: sv.bottomAnchor).isActive = true
		}
		objc_setAssociatedObject(window, key!, accessory, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
	}
	
	private func installHoverOverlayIfNeeded(_ window: NSWindow) {
		guard let titlebarContainer = window.standardWindowButton(.closeButton)?.superview?.superview else { return }
		let key = UnsafeRawPointer(&kChromeAnimatorKey)
		if objc_getAssociatedObject(window, key) == nil {
			let overlay = HoverPassthroughView()
			overlay.translatesAutoresizingMaskIntoConstraints = false
			titlebarContainer.addSubview(overlay, positioned: .below, relativeTo: nil)
			NSLayoutConstraint.activate([
				overlay.leadingAnchor.constraint(equalTo: titlebarContainer.leadingAnchor),
				overlay.trailingAnchor.constraint(equalTo: titlebarContainer.trailingAnchor),
				overlay.topAnchor.constraint(equalTo: titlebarContainer.topAnchor),
				overlay.bottomAnchor.constraint(equalTo: titlebarContainer.bottomAnchor)
			])
			let animator = TitlebarAnimator(container: titlebarContainer)
			overlay.onHoverChanged = { hovering in animator.setVisible(hovering, animated: true) }
			// Start hidden
			animator.setVisible(false, animated: false)
			objc_setAssociatedObject(window, key, animator, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
		}
	}
}

// Native NSToolbar + button
private final class ToolbarPlusDelegate: NSObject, NSToolbarDelegate {
	static let shared = ToolbarPlusDelegate()
	
	func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		[.flexibleSpace, NSToolbarItem.Identifier("PlusButton")] 
	}
	func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		[.flexibleSpace, NSToolbarItem.Identifier("PlusButton")] 
	}
	func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
		guard itemIdentifier.rawValue == "PlusButton" else { return nil }
		let item = NSToolbarItem(itemIdentifier: itemIdentifier)
		let button = NSButton()
		button.bezelStyle = .texturedRounded
		button.isBordered = false
		button.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Add")
		button.contentTintColor = .labelColor
		button.translatesAutoresizingMaskIntoConstraints = false
		button.target = self
		button.action = #selector(addTab)
		// Circle background (visual effect) behind button
		let container = NSView()
		container.wantsLayer = true
		container.translatesAutoresizingMaskIntoConstraints = false
		let effect = NSVisualEffectView()
		effect.material = .hudWindow
		effect.blendingMode = .withinWindow
		effect.state = .active
		effect.translatesAutoresizingMaskIntoConstraints = false
		container.addSubview(effect)
		container.addSubview(button)
		NSLayoutConstraint.activate([
			effect.leadingAnchor.constraint(equalTo: container.leadingAnchor),
			effect.trailingAnchor.constraint(equalTo: container.trailingAnchor),
			effect.topAnchor.constraint(equalTo: container.topAnchor),
			effect.bottomAnchor.constraint(equalTo: container.bottomAnchor),
			button.centerXAnchor.constraint(equalTo: container.centerXAnchor),
			button.centerYAnchor.constraint(equalTo: container.centerYAnchor),
			container.widthAnchor.constraint(equalToConstant: 40),
			container.heightAnchor.constraint(equalToConstant: 40)
		])
		container.layer?.cornerRadius = 20
		container.layer?.masksToBounds = true
		item.view = container
		item.label = "Add"
		item.toolTip = "Add new tab"
		return item
	}
	
	@objc private func addTab() {
		NotificationCenter.default.post(name: NSNotification.Name("VebAddTab"), object: nil)
	}
}

// Transparent hover view that expands the interactive region and triggers animation; passes clicks through
private final class HoverPassthroughView: NSView {
	var onHoverChanged: ((Bool) -> Void)?
	private var tracking: NSTrackingArea?
	private var hideWork: DispatchWorkItem?
	
	override func updateTrackingAreas() {
		super.updateTrackingAreas()
		if let t = tracking { removeTrackingArea(t) }
		let opts: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
		let t = NSTrackingArea(rect: bounds, options: opts, owner: self, userInfo: nil)
		addTrackingArea(t)
		tracking = t
	}
	
	override func hitTest(_ point: NSPoint) -> NSView? { nil }
	
	override func mouseEntered(with event: NSEvent) {
		hideWork?.cancel()
		onHoverChanged?(true)
	}
	
	override func mouseExited(with event: NSEvent) {
		hideWork?.cancel()
		let w = DispatchWorkItem { [weak self] in self?.onHoverChanged?(false) }
		hideWork = w
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: w)
	}
	
	override func menu(for event: NSEvent) -> NSMenu? { nil }
	override func rightMouseDown(with event: NSEvent) { /* swallow */ }
}

// Animates the entire titlebar container (traffic lights + accessory clip + toolbar area)
private final class TitlebarAnimator {
	private weak var container: NSView?
	
	init(container: NSView) { self.container = container; container.wantsLayer = true }
	
	func setVisible(_ visible: Bool, animated: Bool) {
		guard let layer = container?.layer, let view = container else { return }
		let height = view.bounds.height
		let targetY: CGFloat = visible ? 0 : -height
		let targetAlpha: Float = visible ? 1.0 : 0.0
		let duration: CFTimeInterval = animated ? 0.24 : 0.0
		let timing = CAMediaTimingFunction(name: .easeInEaseOut)
		
		CATransaction.begin()
		CATransaction.setAnimationDuration(duration)
		let trans = CABasicAnimation(keyPath: "transform.translation.y")
		trans.toValue = targetY
		trans.duration = duration
		trans.timingFunction = timing
		let alpha = CABasicAnimation(keyPath: "opacity")
		alpha.toValue = targetAlpha
		alpha.duration = duration
		alpha.timingFunction = timing
		layer.add(trans, forKey: "tbY")
		layer.add(alpha, forKey: "tbA")
		layer.setAffineTransform(CGAffineTransform(translationX: 0, y: targetY))
		layer.opacity = targetAlpha
		CATransaction.commit()
	}
}
