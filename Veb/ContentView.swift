//
//  ContentView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import Combine

private func hideWindowTitle(_ window: NSWindow?) {
	guard let window = window else { return }
	window.titleVisibility = .hidden
	window.title = ""
}

private enum ChromeMetrics {
	static let elementSize: CGFloat = 40 // Размер всех элементов (вкладки, кнопки, капсула)
	static let padding: CGFloat = 8 // Универсальный padding (сверху/снизу/слева/справа)
	static let interItemSpacing: CGFloat = 16 // Расстояние между элементами
	static let trafficLightsPadding: CGFloat = 80 // Дополнительный отступ для traffic lights
	static let edgeAppearOffset: CGFloat = 20 // Смещение при анимации появления
	static var springAnimation: Animation { .spring(response: 0.36, dampingFraction: 0.6) }
	// Очень крутая пружина для агрессивного снапа к ближайшей вкладке
	static var snapSpring: Animation { .spring(response: 0.12, dampingFraction: 0.98) }
	static var expandSpring: Animation { .spring(response: 0.25, dampingFraction: 0.85) } // Более медленная анимация для расширения
	// Настройки карусели
	static let carouselSnapThreshold: CGFloat = 0.3
	// Высота ховер-бара
	static let hoverBarHeight: CGFloat = 52
	// Зона появления hover bar
	static let appearZoneHeight: CGFloat = 15
	// Размытие при анимациях
	static let blurRadius: CGFloat = 20
	// Типографика вкладок
	static let tabFontSize: CGFloat = 17
	static let tabPadding: CGFloat = 16
	// Размеры вкладок
	static let tabMinWidth: CGFloat = 88
	static let tabMaxWidth: CGFloat = 220
	static let tabIconSize: CGFloat = 14
	static let tabIconSpacing: CGFloat = 6
	// Тени элементов
	static let shadowOpacity: Double = 0.1
	static let shadowBlur: CGFloat = 20
	static let shadowOffset: CGFloat = 1.0
}

struct TabData: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var url: String
    // Loading state for the tab (set by webview integration)
    var isLoading: Bool = false
    var progress: Double = 0.0
    var pageTitle: String = "" // Actual title from the webpage
}

// MARK: - View model with @Published states
final class TabsViewModel: ObservableObject {
	@Published var tabs: [TabData]
	@Published var currentIndex: Int
	@Published var topHoverActive: Bool
	@Published var bottomHoverActive: Bool
	@Published var pageProgress: Double
	@Published var pageIsLoading: Bool
	@Published var isEditingURL: Bool = false

	private let persistTabsKey = "veb.persist.tabs.v1"
	private let persistIndexKey = "veb.persist.index.v1"

	struct PersistedTab: Codable { let title: String; let url: String; let pageTitle: String }

	init() {
		self.tabs = [TabData(title: "Veb", url: "https://ya.ru", pageTitle: "Veb")]
		self.currentIndex = 0
		self.topHoverActive = false
		self.bottomHoverActive = false
		self.pageProgress = 0.0
		self.pageIsLoading = false
		restorePersistentState()
	}

	func addNewTab(urlString: String? = nil, activate: Bool = true) {
		let url = urlString ?? "https://ya.ru"
		let title = readableTitle(for: url)
		let new = TabData(title: title, url: url, isLoading: true, progress: 0.0, pageTitle: title)
		let insertIndex = min(currentIndex + 1, tabs.count)
		tabs.insert(new, at: insertIndex)
		if activate {
			currentIndex = insertIndex
		}
		isEditingURL = false // Выход из режима редактирования
		savePersistentState()
	}

	func navigateToURL(_ urlString: String, tabIndex: Int? = nil) {
		let index = tabIndex ?? currentIndex
		guard tabs.indices.contains(index) else { return }

		let normalizedURL = normalizeURL(urlString)
		tabs[index].url = normalizedURL
		tabs[index].title = readableTitle(for: normalizedURL)
		tabs[index].isLoading = true
		tabs[index].progress = 0.0
		isEditingURL = false // Выход из режима редактирования
		savePersistentState()
	}

	private func normalizeURL(_ urlString: String) -> String {
		if urlString.contains("://") {
			return urlString
		} else {
			return "https://" + urlString
		}
	}

	func closeTab(at index: Int) {
		guard tabs.indices.contains(index) else { return }
		tabs.remove(at: index)
		if tabs.isEmpty {
			addNewTab()
			return
		}
		if currentIndex >= tabs.count {
			currentIndex = max(0, tabs.count - 1)
		}
		savePersistentState()
	}

	func readableTitle(for urlString: String) -> String {
		guard let url = URL(string: urlString) else { return urlString }
		if let titleHost = url.host, !titleHost.isEmpty { return titleHost }
		return urlString
	}

	func savePersistentState() {
		let encoder = JSONEncoder()
		let payload = tabs.map { PersistedTab(title: $0.title, url: $0.url, pageTitle: $0.pageTitle) }
		if let data = try? encoder.encode(payload) {
			UserDefaults.standard.set(data, forKey: persistTabsKey)
		}
		UserDefaults.standard.set(currentIndex, forKey: persistIndexKey)
	}

	private func restorePersistentState() {
		let defaults = UserDefaults.standard
		if let data = defaults.data(forKey: persistTabsKey) {
			let decoder = JSONDecoder()
			if let restored = try? decoder.decode([PersistedTab].self, from: data), !restored.isEmpty {
				self.tabs = restored.map { TabData(title: $0.title, url: $0.url, pageTitle: $0.pageTitle) }
				let idx = defaults.integer(forKey: persistIndexKey)
				if self.tabs.indices.contains(idx) { self.currentIndex = idx } else { self.currentIndex = 0 }
			}
		}
	}
}

// Simple SwiftUI tab item used in the unified bar
fileprivate struct FaviconViewSmall: View {
    let urlString: String

    @State private var resolvedFaviconURL: URL?
    @State private var isResolving: Bool = false

    var body: some View {
        Group {
            if let url = resolvedFaviconURL {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
                    case .failure(_):
                        Image(systemName: "globe").font(.system(size: ChromeMetrics.tabIconSize))
                    default:
                        ProgressView().scaleEffect(0.5)
                            .frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
                    }
                }
            } else if isResolving {
                ProgressView().scaleEffect(0.5)
                    .frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
            } else {
                Image(systemName: "globe").font(.system(size: ChromeMetrics.tabIconSize))
                    .task { await resolveFaviconIfNeeded() }
            }
        }
        .onChange(of: urlString) { _, _ in
            // Reset and re-resolve when the tab URL changes
            resolvedFaviconURL = nil
            isResolving = false
            Task { await resolveFaviconIfNeeded() }
        }
        .task {
            await resolveFaviconIfNeeded()
        }
    }

    private func resolveFaviconIfNeeded() async {
        guard resolvedFaviconURL == nil else { return }
        guard let baseURL = URL(string: urlString), let scheme = baseURL.scheme, let host = baseURL.host else {
            resolvedFaviconURL = nil
            return
        }
        isResolving = true
        defer { isResolving = false }

        // 1) Try HTML <link rel="...icon..."> discovery
        if let discovered = await discoverFaviconFromHTML(baseURL: baseURL) {
            resolvedFaviconURL = discovered
            return
        }

        // 2) Fallback to /favicon.ico
        if let fallback = URL(string: "\(scheme)://\(host)/favicon.ico") {
            resolvedFaviconURL = fallback
        } else {
            resolvedFaviconURL = nil
        }
    }

    private func discoverFaviconFromHTML(baseURL: URL) async -> URL? {
        do {
            var request = URLRequest(url: baseURL)
            request.httpMethod = "GET"
            request.timeoutInterval = 6
            request.setValue("text/html,*/*;q=0.8", forHTTPHeaderField: "Accept")

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else {
                return nil
            }
            guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                return nil
            }

            // Basic scan for <link rel="...icon..."> and extract href
            // Covers: icon, shortcut icon, apple-touch-icon, mask-icon, etc.
            let candidates = extractIconHrefs(from: html)

            // Prefer largest sizes or SVG/PNG if available
            let prioritized = prioritizeIconCandidates(candidates)

            for href in prioritized {
                if let absolute = URL(string: href, relativeTo: baseURL)?.absoluteURL {
                    return absolute
                }
            }
            return nil
        } catch {
            return nil
        }
    }

    // Extract hrefs from <link ... rel="...icon..." ... href="...">
    private func extractIconHrefs(from html: String) -> [String] {
        let pattern = #"<link[^>]*?rel\s*=\s*["']?[^"'>]*icon[^"'>]*["']?[^>]*?href\s*=\s*["']([^"']+)["'][^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var hrefs: [String] = []
       	regex.enumerateMatches(in: html, options: [], range: range) { match, _, _ in
            guard let m = match, m.numberOfRanges > 1,
                  let r = Range(m.range(at: 1), in: html) else { return }
            let href = String(html[r])
            hrefs.append(href)
        }
        return hrefs
    }

    private func prioritizeIconCandidates(_ hrefs: [String]) -> [String] {
        let apple = hrefs.filter { $0.localizedCaseInsensitiveContains("apple-touch-icon") }
        let svgPng = hrefs.filter { $0.lowercased().hasSuffix(".svg") || $0.lowercased().hasSuffix(".png") }
        let ico = hrefs.filter { $0.lowercased().hasSuffix(".ico") }
        var ordered: [String] = []
        ordered.append(contentsOf: apple)
        ordered.append(contentsOf: svgPng)
        ordered.append(contentsOf: ico)
        for h in hrefs where !ordered.contains(h) { ordered.append(h) }
        return ordered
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

// PreferenceKey для сбора X-координат центров вкладок в координатном пространстве карусели
private struct TabCentersKey: PreferenceKey {
    static let defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue()) { $1 }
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
    var isLoading: Bool = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            // Сначала пробуем разместить текст без обрезки
            HStack(spacing: ChromeMetrics.tabIconSpacing) {
                Group {
                    if isHovering {
                        FaviconOrClose(urlString: urlString, showClose: true, action: onClose)
                            .transition(.opacity.combined(with: .scale))
                    } else {
                        if isLoading {
                            ProgressView()
                                .scaleEffect(0.5)
                                .frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
                        } else {
                            FaviconViewSmall(urlString: urlString)
                        }
                    }
                }
                .frame(width: ChromeMetrics.tabIconSize)

                Text(text)
                    .font(.system(size: ChromeMetrics.tabFontSize, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .padding(.horizontal, ChromeMetrics.tabPadding)
            .frame(maxWidth: ChromeMetrics.tabMaxWidth)

            // Если текст слишком длинный, используем обрезку
            HStack(spacing: ChromeMetrics.tabIconSpacing) {
                Group {
                    if isHovering {
                        FaviconOrClose(urlString: urlString, showClose: true, action: onClose)
                            .transition(.opacity.combined(with: .scale))
                    } else {
                        if isLoading {
                            ProgressView()
                                .scaleEffect(0.5)
                                .frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
                        } else {
                            FaviconViewSmall(urlString: urlString)
                        }
                    }
                }
                .frame(width: ChromeMetrics.tabIconSize)

                Text(text)
                    .font(.system(size: ChromeMetrics.tabFontSize, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, ChromeMetrics.tabPadding)
            .frame(width: ChromeMetrics.tabMaxWidth)
        }
        .frame(minWidth: ChromeMetrics.tabMinWidth, maxWidth: ChromeMetrics.tabMaxWidth, alignment: .leading)
        .frame(height: height)
        .foregroundStyle(isSelected ? .primary : .secondary)
        .background(Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { isHovering = h } }
    }
}

struct ContentView: View {
	@StateObject private var vm = TabsViewModel()
	@AppStorage("barPosition") private var barPosition: String = "bottom" // top or bottom

	@Environment(\.colorScheme) private var colorScheme

	@State private var controllers: [UUID: BrowserControlling] = [:]
	// Triggers an instant, non-animated scroll to the active tab
	@State private var instantScrollTrigger: Int = 0
	// Target index used for programmatic selection (clicks/new tabs)
	@State private var targetIndex: Int = 0

	private func updateWindowBackground() {
		guard let window = NSApplication.shared.windows.first else { return }
		if colorScheme == .dark {
			window.backgroundColor = NSColor.black
			window.isOpaque = false
		} else {
			window.backgroundColor = NSColor.white
			window.isOpaque = true
		}
		window.contentView?.wantsLayer = true
		window.contentView?.layer?.backgroundColor = window.backgroundColor?.cgColor
	}

    var body: some View {
		ZStack(alignment: .bottom) {
			webContent()
		}
		.onChange(of: vm.currentIndex) { _, new in
			// no-op; handled later for progress/isLoading mirroring
		}
        .overlay(alignment: .top) { progressOverlay() }
        .overlay(alignment: .top) { topOverlay() }
        .overlay(alignment: .bottom) { bottomOverlay() }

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
		.onChange(of: vm.currentIndex) { _, newIndex in
			if vm.tabs.indices.contains(newIndex) {
				vm.pageProgress = vm.tabs[newIndex].progress
				vm.pageIsLoading = vm.tabs[newIndex].isLoading
			}
			vm.savePersistentState()
		}
		// unified selection handled via vm.currentIndex changes
        .onChange(of: vm.tabs) { _, _ in
            vm.savePersistentState()
            // Remove controllers for tabs that no longer exist
            let alive = Set(vm.tabs.map { $0.id })
            controllers.keys.filter { !alive.contains($0) }.forEach { controllers.removeValue(forKey: $0) }
        }
		.onReceive(NotificationCenter.default.publisher(for: Notification.Name("CEFNewTabRequested"))) { note in
			if let userInfo = note.userInfo as? [String: Any] {
				let url = (userInfo["url"] as? String) ?? "https://ya.ru"
				let activate = (userInfo["activate"] as? NSNumber)?.boolValue ?? true
				vm.addNewTab(urlString: url, activate: activate)
			}
		}
    }

    @ViewBuilder
    private func webContent() -> some View {
        // Keep all tab views alive; only hide non-active ones.
        ZStack(alignment: .center) {
            ForEach(vm.tabs, id: \.id) { tab in
                // Bindings resolved by tab.id to stay valid after reorders/insertions.
                let progressBinding = Binding<Double>(
                    get: {
                        guard let i = vm.tabs.firstIndex(where: { $0.id == tab.id }) else { return 0.0 }
                        return vm.tabs[i].progress
                    },
                    set: { v in
                        guard let i = vm.tabs.firstIndex(where: { $0.id == tab.id }) else { return }
                        vm.tabs[i].progress = v
                        if i == vm.currentIndex { vm.pageProgress = v }
                    }
                )
                let isLoadingBinding = Binding<Bool>(
                    get: {
                        guard let i = vm.tabs.firstIndex(where: { $0.id == tab.id }) else { return false }
                        return vm.tabs[i].isLoading
                    },
                    set: { v in
                        guard let i = vm.tabs.firstIndex(where: { $0.id == tab.id }) else { return }
                        vm.tabs[i].isLoading = v
                        if i == vm.currentIndex { vm.pageIsLoading = v }
                    }
                )
                let titleBinding = Binding<String>(
                    get: {
                        guard let i = vm.tabs.firstIndex(where: { $0.id == tab.id }) else { return "" }
                        return vm.tabs[i].pageTitle
                    },
                    set: { v in
                        guard let i = vm.tabs.firstIndex(where: { $0.id == tab.id }) else { return }
                        vm.tabs[i].pageTitle = v
                        if !v.isEmpty { vm.tabs[i].title = v }
                    }
                )
                let controllerBinding = Binding<BrowserControlling?>(
                    get: { controllers[tab.id] },
                    set: { newVal in
                        if let v = newVal { controllers[tab.id] = v } else { controllers.removeValue(forKey: tab.id) }
                    }
                )

                CEFWebView(
                    urlString: tab.url,
                    externalProgress: progressBinding,
                    externalIsLoading: isLoadingBinding,
                    externalTitle: titleBinding,
                    externalController: controllerBinding
                )
                .ignoresSafeArea()
                .id("cef-view-\(tab.id)")
                .opacity(tab.id == (vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : tab.id) ? 1 : 0)
                .allowsHitTesting(tab.id == (vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : tab.id))
                .zIndex(tab.id == (vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : tab.id) ? 1 : 0)
            }
        }
    }

    @ViewBuilder
    private func progressOverlay() -> some View {
        let visible = vm.pageIsLoading || vm.pageProgress < 1.0
        GeometryReader { windowGeometry in
            let progressHeight = windowGeometry.size.height / 2
            VStack(spacing: 0) {
                if barPosition == "top" {
                    LoadingProgressLine(
                        progress: vm.pageProgress,
                        windowHeight: progressHeight,
                        position: .top
                    )
                    Spacer()
                } else {
                    Spacer()
                    LoadingProgressLine(
                        progress: vm.pageProgress,
                        windowHeight: progressHeight,
                        position: .bottom
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .ignoresSafeArea(.all, edges: .top)
            .allowsHitTesting(false)
            .opacity(visible ? 1 : 0)
            .animation(.easeInOut(duration: 0.22), value: visible)
        }
    }

    @ViewBuilder
    private func topOverlay() -> some View {
        ZStack(alignment: .top) {
            HoverTracker(
                position: .top,
                barHeight: ChromeMetrics.hoverBarHeight,
                isVisible: Binding(get: { vm.topHoverActive }, set: { newValue in
                    if !vm.isEditingURL { vm.topHoverActive = newValue }
                })
            )
            .frame(height: ChromeMetrics.hoverBarHeight)
            .allowsHitTesting(false)

            if barPosition == "top" {
                HoverBarContainer(
                    position: .top,
                    barHeight: ChromeMetrics.hoverBarHeight,
                    isVisible: Binding(get: { vm.topHoverActive }, set: { vm.topHoverActive = $0 }),
                    tabs: vm.tabs,
                    currentIndex: vm.currentIndex,
                    onSelect: { idx in
                        // programmatic selection path: set targetIndex and let centralized logic scroll
                        targetIndex = idx
                        vm.currentIndex = idx // keep VM in sync for persisted state/other logic
                    },
                    onClose: { idx in
                        if vm.tabs.indices.contains(idx) {
                            let id = vm.tabs[idx].id
                            controllers.removeValue(forKey: id)
                        }
                        vm.closeTab(at: idx)
                    },
                    onPlus: {
                        vm.addNewTab()
                    },
                    onNavigateToURL: { url in vm.navigateToURL(url) },
                    isEditingURL: Binding(get: { vm.isEditingURL }, set: { vm.isEditingURL = $0 }),
                    pageProgress: Binding(get: { vm.pageProgress }, set: { vm.pageProgress = $0 }),
                    pageIsLoading: Binding(get: { vm.pageIsLoading }, set: { vm.pageIsLoading = $0 }),
                    onReload: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { c.reload() }
                    },
                    onStop: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { c.stop() }
                    },
                    onZoomIn: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { c.zoomIn() }
                    },
                    onZoomOut: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { c.zoomOut() }
                    },
                    getZoomLevel: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { return c.zoomLevel() }
                        return 0.0
                    },
                    instantScrollTrigger: instantScrollTrigger
                )
                .ignoresSafeArea(.all, edges: .top)
            }
        }
    }

    @ViewBuilder
    private func bottomOverlay() -> some View {
        ZStack(alignment: .bottom) {
            if barPosition == "bottom" {
                HoverTracker(
                    position: .bottom,
                    barHeight: ChromeMetrics.hoverBarHeight,
                    isVisible: Binding(get: { vm.bottomHoverActive }, set: { newValue in
                        if !vm.isEditingURL { vm.bottomHoverActive = newValue }
                    })
                )
                .frame(height: ChromeMetrics.hoverBarHeight)
                .allowsHitTesting(false)

                HoverBarContainer(
                    position: .bottom,
                    barHeight: ChromeMetrics.hoverBarHeight,
                    isVisible: Binding(get: { vm.bottomHoverActive }, set: { vm.bottomHoverActive = $0 }),
                    tabs: vm.tabs,
                    currentIndex: vm.currentIndex,
                    onSelect: { idx in
                        // programmatic selection path: set targetIndex and keep vm in sync
                        targetIndex = idx
                        vm.currentIndex = idx
                    },
                    onClose: { idx in
                        if vm.tabs.indices.contains(idx) {
                            let id = vm.tabs[idx].id
                            controllers.removeValue(forKey: id)
                        }
                        vm.closeTab(at: idx)
                    },
                    onPlus: {
                        vm.addNewTab()
                    },
                    onNavigateToURL: { url in vm.navigateToURL(url) },
                    isEditingURL: Binding(get: { vm.isEditingURL }, set: { vm.isEditingURL = $0 }),
                    pageProgress: Binding(get: { vm.pageProgress }, set: { vm.pageProgress = $0 }),
                    pageIsLoading: Binding(get: { vm.pageIsLoading }, set: { vm.pageIsLoading = $0 }),
                    onReload: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { c.reload() }
                    },
                    onStop: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { c.stop() }
                    },
                    onZoomIn: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { c.zoomIn() }
                    },
                    onZoomOut: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { c.zoomOut() }
                    },
                    getZoomLevel: {
                        if let id = vm.tabs.indices.contains(vm.currentIndex) ? vm.tabs[vm.currentIndex].id : nil,
                           let c = controllers[id] { return c.zoomLevel() }
                        return 0.0
                    },
                    instantScrollTrigger: instantScrollTrigger
                )
                .ignoresSafeArea(.all, edges: .bottom)
            }
        }
        .offset(y: barPosition == "bottom" ? -2 : 0)
    }

	private func updateTrafficLightsVisibilityForCurrentMode() {
		guard let window = NSApplication.shared.windows.first else { return }
		let trafficLightButtons = [
			window.standardWindowButton(.closeButton),
			window.standardWindowButton(.miniaturizeButton),
			window.standardWindowButton(.zoomButton)
		].compactMap { $0 }
		let shouldBeVisible = false
		trafficLightButtons.forEach { btn in
			btn.alphaValue = shouldBeVisible ? 1.0 : 0.0
			btn.isHidden = false
			btn.isEnabled = true
		}
	}

	private func ensureHiddenTitle() {
		if let window = NSApplication.shared.windows.first {
			window.titleVisibility = .hidden
			window.title = ""
		}
	}
}

// MARK: - SwiftUI Tab Bar Content
private struct TabBar: View {
    let tabs: [TabData]
    let currentIndex: Int
    let onSelect: (Int) -> Void
    let onClose: (Int) -> Void
    let barHeight: CGFloat
    let onPlus: () -> Void
    let onNavigateToURL: (String) -> Void
    @Binding var isEditingURL: Bool
    // New: actions for side buttons and state
    @Binding var pageIsLoading: Bool
    let onReload: () -> Void
    let onStop: () -> Void
    let onZoomIn: () -> Void
    let onZoomOut: () -> Void
    let getZoomLevel: () -> Double
    // New: trigger to instantly snap to current tab (no animation)
    let instantScrollTrigger: Int

	@State private var firstTabWidthMeasured: CGFloat = ChromeMetrics.tabMinWidth
	@State private var lastTabWidthMeasured: CGFloat = ChromeMetrics.tabMinWidth
	@State private var tabWidthById: [UUID: CGFloat] = [:]
    @State private var tabCentersById: [UUID: CGFloat] = [:]
    @State private var pendingNearest: DispatchWorkItem? = nil
    @State private var pendingSnap: DispatchWorkItem? = nil
    @State private var pendingVerifySnap: DispatchWorkItem? = nil
    // Track id of a tab we scrolled to programmatically so onPreferenceChange can verify
    @State private var programmaticSelectionId: UUID? = nil
	@State private var editingURL: String = ""
	@FocusState private var isURLEditorFocused: Bool
	@State private var isUserDragging: Bool = false

    var elementHeight: CGFloat { ChromeMetrics.elementSize }
    var sideGutter: CGFloat { ChromeMetrics.elementSize - ChromeMetrics.tabIconSpacing * 2 - ChromeMetrics.padding}

	// Изолируем сложный ForEach в @ViewBuilder, чтобы помочь компилятору
    // Cosine-based scale from center (1) to edges (0)
    private func cosineScale(x: CGFloat, viewportWidth: CGFloat) -> CGFloat {
        guard viewportWidth > 0 else { return 1 }
        let center = viewportWidth / 2
        let norm: CGFloat = (x - center) / (viewportWidth / 2)
        let clamped: CGFloat = max(CGFloat(-1.0), min(CGFloat(1.0), norm))
        let s = CGFloat(cos(Double(clamped) * Double.pi / 2.0))
        return max(0, s)
    }

    @ViewBuilder
    private func tabItems(reader: ScrollViewProxy, viewportWidth: CGFloat) -> some View {
        ForEach(Array(tabs.enumerated()), id: \.element.id) { idx, tab in
            TabBarItemView(
				text: tab.pageTitle.isEmpty ? (tab.title.isEmpty ? tab.url : tab.title) : tab.pageTitle,
				urlString: tab.url,
				isSelected: idx == currentIndex,
				height: elementHeight,
                onSelect: {
                    if idx == currentIndex && !isEditingURL {
                        // Вход в режим редактирования URL
                        editingURL = tab.url
                        withAnimation(ChromeMetrics.springAnimation) {
                            isEditingURL = true
                            isURLEditorFocused = true
                        }
                    } else {
                        // Выход из режима редактирования при выборе другой вкладки
                        if isEditingURL {
                            withAnimation(ChromeMetrics.springAnimation) {
                                isEditingURL = false
                                isURLEditorFocused = false
                            }
                        }
                        // Просто обновляем currentIndex; центрация обрабатывается централизованно
                        onSelect(idx)
                    }
                },
                onClose: { onClose(idx) },
                isLoading: tab.isLoading
			)
			// .padding(.leading, leadingPad)
			// .padding(.trailing, trailingPad)
			// .scaleEffect(x: tabScale, y: 1.0, anchor: .center)
			.id(tab.id)
			.background(
				GeometryReader { g in
					let midX = g.frame(in: .named("tabs-scroll")).midX
					Color.clear
						.preference(key: TabCentersKey.self, value: [tab.id: midX])
						.onAppear {
							let w = g.size.width
							tabWidthById[tab.id] = w
							if idx == 0 { firstTabWidthMeasured = w }
							if idx == tabs.count - 1 { lastTabWidthMeasured = w }
						}
						.onChange(of: g.size.width) { _, newW in
							tabWidthById[tab.id] = newW
							if idx == 0 { firstTabWidthMeasured = newW }
							if idx == tabs.count - 1 { lastTabWidthMeasured = newW }
						}
				}
			)
        }
    }

	// Разбиваем сложную иерархию на отдельный билдер, чтобы ускорить типизацию
	@ViewBuilder
    private func carouselContent(width: CGFloat) -> some View {
        let currentTabId = tabs.indices.contains(currentIndex) ? tabs[currentIndex].id : nil
        let effectiveTabId = currentTabId

        // Рассчитываем ширину капсулы: активная вкладка + боковые карманы под кнопки
        let baseWidth = (effectiveTabId.flatMap { tabWidthById[$0] }) ?? ChromeMetrics.tabMinWidth
        let capsuleWidth = (isEditingURL ? width : min(width, baseWidth + 2 * sideGutter))

        ZStack {
            // Капсула как background (расширяется до полной ширины в режиме редактирования)
            Color.clear
                .frame(width: capsuleWidth, height: elementHeight)
                .background(Color.clear, in: Capsule())
                .glassEffect(.clear.interactive())
                .shadow(color: .black.opacity(ChromeMetrics.shadowOpacity), radius: ChromeMetrics.shadowBlur, x: 0, y: ChromeMetrics.shadowOffset)
                .allowsHitTesting(false)
                .animation(ChromeMetrics.expandSpring, value: capsuleWidth)

            // Переключаемся между режимами: вкладки или редактирование URL
            if isEditingURL {
                urlEditingContent(width: width)
            } else {
                tabsContent(width: width)
            }

            // Левая кнопка: перезагрузка
            HStack {
                Button(action: {
                    if pageIsLoading { onStop() } else { onReload() }
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.clear)
                            .frame(width: elementHeight, height: elementHeight)
                            .shadow(color: .black.opacity(ChromeMetrics.shadowOpacity), radius: ChromeMetrics.shadowBlur, x: 0, y: ChromeMetrics.shadowOffset)
                        Image(systemName: pageIsLoading ? "xmark" : "arrow.clockwise")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                    }
                }
                .buttonStyle(.plain)
                .frame(width: elementHeight, height: elementHeight)
                Spacer()
            }
            .frame(width: capsuleWidth, height: elementHeight)

            // Правая кнопка: настройки сайта
            HStack {
                Spacer()
                SiteSettingsButton(onZoomOut: onZoomOut, onZoomIn: onZoomIn, getZoomLevel: getZoomLevel)
            }
            .frame(width: capsuleWidth, height: elementHeight)
        }
        .frame(height: elementHeight)
    }

	@ViewBuilder
    private func tabsContent(width: CGFloat) -> some View {
        let leadingInset = max(0, width / 2 - firstTabWidthMeasured / 2)
        let trailingInset = max(0, width / 2 - lastTabWidthMeasured / 2)

        // Более плавная анимация прикрепления к центру
        let snapAnimation = Animation.easeOut(duration: 0.5)

        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ChromeMetrics.interItemSpacing) {
                    tabItems(reader: reader, viewportWidth: width)
                }
                .padding(.leading, leadingInset)
                .padding(.trailing, trailingInset)
            }
            .coordinateSpace(name: "tabs-scroll")
            .onPreferenceChange(TabCentersKey.self) { values in
                // 1) Обновляем центры вкладок
                tabCentersById = values
                guard !values.isEmpty else { return }

                let viewportCenter = width / 2
                // 2) Smarter handling: если мы только что программно смещались к выбранной вкладке,
                // ждём верификации её позиции в preferences; только после подтверждения допускаем
                // автоматический выбор ближайшей вкладки.
                let verifyThreshold: CGFloat = 2.0
                if let progId = programmaticSelectionId {
                    // If we have geometry for the programmatic target, verify and clear or re-scroll
                    if let progCenter = values[progId] {
                        let progError = abs(progCenter - viewportCenter)
                        if progError <= verifyThreshold {
                            // programmatic scroll succeeded — clear marker and do not run nearest-selection
                            programmaticSelectionId = nil
                        } else {
                            // programmatic target still off-center — re-issue scroll to that id
                            DispatchQueue.main.async {
                                withAnimation(.easeOut(duration: 0.25)) { reader.scrollTo(progId, anchor: .center) }
                            }
                        }
                    }
                    // In any case, while programmaticSelectionId is set we skip nearest-selection.
                    return
                }

                // If user is actively dragging, update live currentIndex immediately
                if isUserDragging {
                    let nearestId = values.min(by: { abs($0.value - viewportCenter) < abs($1.value - viewportCenter) })?.key
                    if let nid = nearestId, let idx = tabs.firstIndex(where: { $0.id == nid }), idx != currentIndex {
                        // live update only
                        // Note: do not clear targetIndex here; user-driven position is authoritative
                        onSelect(idx)
                    }
                    return
                }

                // Otherwise schedule a debounced nearest-selection (user not dragging)
                pendingNearest?.cancel()
                let nearestWork = DispatchWorkItem {
                    guard !values.isEmpty else { return }
                    let nearestId = values.min(by: { abs($0.value - viewportCenter) < abs($1.value - viewportCenter) })?.key
                    if let nid = nearestId, let idx = tabs.firstIndex(where: { $0.id == nid }), idx != currentIndex {
                        onSelect(idx)
                    }
                }
                pendingNearest = nearestWork
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: nearestWork)

                // If the user just changed currentIndex programmatically (e.g., new tab added),
                // and we have a center for the selected tab, ensure the ScrollView recenters to it
                if tabs.indices.contains(currentIndex) {
                    let selId = tabs[currentIndex].id
                    if let selCenter = tabCentersById[selId] {
                        let error = abs(selCenter - viewportCenter)
                        // If selected tab isn't centered beyond threshold, request a snap
                        if error > 3.0 {
                            // Use the same animation as on-tap behavior
                            DispatchQueue.main.async {
                                withAnimation(.easeOut(duration: 0.3)) {
                                    reader.scrollTo(selId, anchor: .center)
                                }
                            }
                        }
                    }
                }

                // 3) Доводочный снэп: после паузы центрируем выбранную вкладку, если она заметно смещена
                let idleDelay: TimeInterval = 0.05
                let centerThreshold: CGFloat = 3.0
                pendingSnap?.cancel()
                let work = DispatchWorkItem {
                    guard tabs.indices.contains(currentIndex) else { return }
                    let selId = tabs[currentIndex].id
                    guard let selCenter = tabCentersById[selId] else { return }
                    let error = abs(selCenter - viewportCenter)
                    if error > centerThreshold {
                        withAnimation(snapAnimation) {
                            reader.scrollTo(selId, anchor: .center)
                        }
                        // Пост-верификация один раз после завершения анимации
                        let verifyDelay: TimeInterval = 0.3
                        let verifyThreshold: CGFloat = 2.0
                        pendingVerifySnap?.cancel()
                        let verify = DispatchWorkItem {
                            guard tabs.indices.contains(currentIndex) else { return }
                            let verifyId = tabs[currentIndex].id
                            guard let vCenter = tabCentersById[verifyId] else { return }
                            let vError = abs(vCenter - viewportCenter)
                            if vError > verifyThreshold {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    reader.scrollTo(verifyId, anchor: .center)
                                }
                            } else {
                            }
                        }
                        pendingVerifySnap = verify
                        DispatchQueue.main.asyncAfter(deadline: .now() + verifyDelay, execute: verify)
                    } else {
                    }
                }
                pendingSnap = work
                DispatchQueue.main.asyncAfter(deadline: .now() + idleDelay, execute: work)
            }
            .onAppear {
                // Центрируем активную вкладку при первом появлении
                if tabs.indices.contains(currentIndex) {
                    let id = tabs[currentIndex].id
                    DispatchQueue.main.async {
                        reader.scrollTo(id, anchor: .center)
                    }
                }
            }
            .onChange(of: currentIndex) { _, _ in
                guard tabs.indices.contains(currentIndex) else { return }
                let id = tabs[currentIndex].id
                // programmatic selection path: set programmatic marker and scroll to the selected id
                programmaticSelectionId = id
                withAnimation(.easeOut(duration: 0.28)) {
                    reader.scrollTo(id, anchor: .center)
                }
            }
            // Instantly snap to the current tab when requested (no animation)
            .onChange(of: instantScrollTrigger) { _, _ in
                if tabs.indices.contains(currentIndex) {
                    let id = tabs[currentIndex].id
                    reader.scrollTo(id, anchor: .center)
                }
            }

            // unified behavior: respond to vm.currentIndex changes (tap/new tab)
            
            .simultaneousGesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { _ in
                        if !isUserDragging { isUserDragging = true }
                    }
                    .onEnded { _ in
                        isUserDragging = false
                    }
            )
        }
		.frame(height: elementHeight)
		.scrollBounceBehavior(.basedOnSize, axes: .horizontal)
		.scrollIndicators(.hidden, axes: .vertical)
		.opacity(isEditingURL ? 0 : 1)
		.animation(.spring(response: 0.35, dampingFraction: 0.75), value: isEditingURL)
	}

    

	@ViewBuilder
    private func urlEditingContent(width: CGFloat) -> some View {
		// ScrollView с TextField для редактирования URL
        ScrollView(.horizontal, showsIndicators: false) {
            TextField("", text: $editingURL)
				.font(.system(size: ChromeMetrics.tabFontSize, weight: .regular))
				.textFieldStyle(.plain)
				.padding(.horizontal, 8) // Небольшой padding слева
				.frame(height: elementHeight)
				.frame(minWidth: width - 4 * ChromeMetrics.tabPadding) // Минимальная ширина для прокрутки
				.focused($isURLEditorFocused)
				.onSubmit {
					// Навигация к новому URL при нажатии Enter
					if !editingURL.isEmpty {
						onNavigateToURL(editingURL)
					}
					withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
						isEditingURL = false
						isURLEditorFocused = false
					}
				}
				.onChange(of: isURLEditorFocused) { _, focused in
					if !focused && isEditingURL {
						// Выход из режима редактирования при потере фокуса
						withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
							isEditingURL = false
						}
					}
				}
        }
        .frame(width: width - 4 * ChromeMetrics.tabPadding)
        .frame(height: elementHeight)
    }

    var body: some View {
        return GeometryReader { proxy in
            carouselContent(width: proxy.size.width)
        }
        .frame(height: barHeight)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: isEditingURL)
    }

}

// MARK: - Settings Button + Popover
fileprivate struct SiteSettingsButton: View {
    let onZoomOut: () -> Void
    let onZoomIn: () -> Void
    let getZoomLevel: () -> Double

    @State private var showPopover = false

    var body: some View {
        Button(action: { showPopover.toggle() }) {
            ZStack {
                Circle()
                    .fill(Color.clear)
                    .frame(width: ChromeMetrics.elementSize, height: ChromeMetrics.elementSize)
                    .shadow(color: .black.opacity(ChromeMetrics.shadowOpacity), radius: ChromeMetrics.shadowBlur, x: 0, y: ChromeMetrics.shadowOffset)
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
            }
        }
        .buttonStyle(.plain)
        .frame(width: ChromeMetrics.elementSize, height: ChromeMetrics.elementSize)
        .popover(isPresented: $showPopover, arrowEdge: .top) {
            SiteSettingsPopover(
                onZoomOut: onZoomOut,
                onZoomIn: onZoomIn,
                getZoomLevel: getZoomLevel
            )
        }
    }
}

// Loading progress line definition (works on top or bottom)
fileprivate struct LoadingProgressLine: View {
    let progress: Double
    let windowHeight: CGFloat
    let position: HoverPosition

    var body: some View {
        GeometryReader { geometry in
            let fullWidth = geometry.size.width
            let clamped = max(0, min(1, progress))

            ZStack(alignment: .leading) {
                // Нелинейный градиент с резким переходом
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: Color.blue.opacity(1.0), location: 0.0),      // Насыщенный синий
                        .init(color: Color.blue.opacity(0.5), location: 0.01),
                        .init(color: Color.blue.opacity(0.1), location: 0.2),      // Плавный переход
                        .init(color: Color.blue.opacity(0.0), location: 1.0)        // Полностью прозрачный
                    ]),
                    startPoint: position == .top ? .top : .bottom,  // Меняем направление градиента
                    endPoint: position == .top ? .bottom : .top
                )
                .frame(width: fullWidth * clamped, height: windowHeight)
                // Горизонтальная маска для размытия конца
                .mask(
                    LinearGradient(
                        gradient: Gradient(stops: [
                            .init(color: Color.white.opacity(1.0), location: 0.0),    // Непрозрачный слева
                            .init(color: Color.white.opacity(0.9), location: 0.6),    // Начинаем слегка размывать
                            .init(color: Color.white.opacity(0.6), location: 0.8),    // Среднее размытие
                            .init(color: Color.white.opacity(0.2), location: 0.95),   // Сильно размытый конец
                            .init(color: Color.white.opacity(0.0), location: 1.0)     // Полностью прозрачный на самом конце
                        ]),
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )

                // Маска для анимированной части
                Rectangle()
                    .fill(Color.white.opacity(0.01)) // Почти прозрачная маска
                    .frame(width: fullWidth * clamped, height: windowHeight)
                    .blendMode(.destinationOut)
            }
            .compositingGroup()
            .animation(.easeOut(duration: 0.15), value: clamped)
        }
        .frame(height: windowHeight) // Высота равна половине окна
    }
}

private enum HoverPosition { case top, bottom }

private struct HoverTracker: NSViewRepresentable {
	let position: HoverPosition
	let barHeight: CGFloat
	@Binding var isVisible: Bool

	func makeNSView(context: Context) -> NSView {
		let v = TrackerView(position: position, barHeight: barHeight)
		v.visibilityHandler = { hovering in
			DispatchQueue.main.async { self.isVisible = hovering }
		}
		return v
	}

	func updateNSView(_ nsView: NSView, context: Context) {
		if let tv = nsView as? TrackerView {
			tv.position = position
			tv.barHeight = barHeight
			tv.installTracking()
		}
	}

	final class TrackerView: NSView {
		var position: HoverPosition
		var barHeight: CGFloat
		var visibilityHandler: ((Bool) -> Void)?
		private var tracking: NSTrackingArea?
		private weak var trackingOwnerView: NSView?
		private var resizeObserver: NSObjectProtocol?

		init(position: HoverPosition, barHeight: CGFloat) {
			self.position = position
			self.barHeight = barHeight
			super.init(frame: .zero)
			self.wantsLayer = true
			self.layer?.backgroundColor = NSColor.clear.cgColor
		}

		required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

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

		func installTracking() {
			guard let window = self.window, let frameView = window.contentView?.superview else { return }
			if let t = tracking, let owner = trackingOwnerView { owner.removeTrackingArea(t) }
			let full = frameView.bounds

			// Рассчитываем зону отслеживания в зависимости от позиции
			let trackingRect: NSRect
			if position == .top {
				trackingRect = NSRect(x: 0, y: full.height - barHeight, width: full.width, height: barHeight)
			} else {
				trackingRect = NSRect(x: 0, y: 0, width: full.width, height: barHeight)
			}

			let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow]
			let tr = NSTrackingArea(rect: trackingRect, options: options, owner: self, userInfo: nil)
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
			let willEnter = NSWindow.willEnterFullScreenNotification
			let willExit = NSWindow.willExitFullScreenNotification
			let didEnter = NSWindow.didEnterFullScreenNotification
			let didExit = NSWindow.didExitFullScreenNotification
			[nc.addObserver(forName: willEnter, object: window, queue: .main) { [weak self] _ in self?.installTracking() },
			 nc.addObserver(forName: willExit, object: window, queue: .main) { [weak self] _ in self?.installTracking() },
			 nc.addObserver(forName: didEnter, object: window, queue: .main) { [weak self] _ in self?.installTracking() },
			 nc.addObserver(forName: didExit, object: window, queue: .main) { [weak self] _ in self?.installTracking() }]
			.forEach { _ in }
		}

		private func removeWindowResizeObserver() {
			if let obs = resizeObserver { NotificationCenter.default.removeObserver(obs) }
			resizeObserver = nil
		}

		override func mouseEntered(with event: NSEvent) {
			updateHoverStateForCurrentMouseLocation()
		}
		override func mouseExited(with event: NSEvent) {
			// При выходе из зоны barHeight пикселей скрываем вкладки
			visibilityHandler?(false)
		}
		override func mouseMoved(with event: NSEvent) { updateHoverStateForCurrentMouseLocation() }

		private func updateHoverStateForCurrentMouseLocation() {
			guard let window = self.window, let frameView = window.contentView?.superview else { return }
			let mouseInWindow = window.mouseLocationOutsideOfEventStream
			let full = frameView.bounds

			// Проверяем, находится ли курсор вообще в окне
			let windowBounds = NSRect(origin: .zero, size: full.size)
			let isMouseInWindow = windowBounds.contains(mouseInWindow)

			// Рассчитываем зоны в зависимости от позиции
			let appearZoneRect: NSRect
			let holdZoneRect: NSRect

			if position == .top {
				// Верхняя позиция: зоны от верхнего края
				appearZoneRect = NSRect(
					x: 0,
					y: full.height - ChromeMetrics.appearZoneHeight,
					width: full.width,
					height: ChromeMetrics.appearZoneHeight
				)
				holdZoneRect = NSRect(
					x: 0,
					y: full.height - barHeight,
					width: full.width,
					height: barHeight
				)
			} else {
				// Нижняя позиция: зоны от нижнего края
				appearZoneRect = NSRect(
					x: 0,
					y: 0,
					width: full.width,
					height: ChromeMetrics.appearZoneHeight
				)
				holdZoneRect = NSRect(
					x: 0,
					y: 0,
					width: full.width,
					height: barHeight
				)
			}

			let isInAppearZone = appearZoneRect.contains(mouseInWindow)
			let isInHoldZone = holdZoneRect.contains(mouseInWindow)

			// Новая логика: hover bar исчезает только когда курсор находится в окне, но вне зоны удержания
			let shouldShowHoverBar: Bool
			if isMouseInWindow {
				// Курсор в окне
				if isInAppearZone {
					// В зоне появления - показываем
					shouldShowHoverBar = true
				} else if !isInHoldZone {
					// В окне, но вне зоны удержания - скрываем
					shouldShowHoverBar = false
				} else {
					// Если в зоне удержания, но не в зоне появления - оставляем текущее состояние
					return
				}
			} else {
				// Курсор вышел за пределы окна - оставляем hover bar видимым, если он был показан
				// (не делаем ничего, чтобы не скрывать его)
				return
			}

			// Управляем traffic lights только для верхней позиции
			if position == .top {
				let trafficLightButtons = [
					window.standardWindowButton(.closeButton),
					window.standardWindowButton(.miniaturizeButton),
					window.standardWindowButton(.zoomButton)
				].compactMap { $0 }

				trafficLightButtons.forEach { btn in
					btn.alphaValue = shouldShowHoverBar ? 1.0 : 0.0
					btn.isHidden = false
					btn.isEnabled = true
				}
				hideWindowTitle(window)
			}

			visibilityHandler?(shouldShowHoverBar)
		}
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
    let onNavigateToURL: (String) -> Void
    @Binding var isEditingURL: Bool
    @Binding var pageProgress: Double
    @Binding var pageIsLoading: Bool
    // Trigger for instant, non-animated snap to current tab
    let instantScrollTrigger: Int
    // Actions forwarded from ContentView
    let onReload: () -> Void
    let onStop: () -> Void
    let onZoomIn: () -> Void
    let onZoomOut: () -> Void
    let getZoomLevel: () -> Double

	var edgeOffset: CGFloat { ChromeMetrics.edgeAppearOffset }
	var appearAnimation: Animation { ChromeMetrics.springAnimation }
	var elementHeight: CGFloat { ChromeMetrics.elementSize }

	@Environment(\.colorScheme) private var colorScheme

	private var overlayColor: Color {
		switch colorScheme {
		case .dark: return Color.black
		default: return Color.white
		}
	}

	private var gradientHeight: CGFloat { barHeight }

	var body: some View {
		ZStack(alignment: .center) {
			// Градиентный фон 52px
			LinearGradient(
				colors: [overlayColor, overlayColor.opacity(0.0)],
				startPoint: position == .top ? .top : .bottom,
				endPoint: position == .top ? .bottom : .top
			)
				.frame(height: barHeight)
				.opacity(isVisible && shouldShow ? 1 : 0)
				.animation(appearAnimation, value: isVisible)
				.allowsHitTesting(false)

			if shouldShow {
				// H-stack с padding 8px + дополнительный 80px для traffic lights
				HStack(spacing: ChromeMetrics.interItemSpacing) {
					// ScrollView с вкладками
					GeometryReader { proxy in
						let availableWidth = proxy.size.width
                    TabBar(
                        			tabs: tabs,
                        				currentIndex: currentIndex,
                        				onSelect: onSelect,
                        				onClose: onClose,
                        				barHeight: elementHeight,
                        				onPlus: onPlus,
                        				onNavigateToURL: onNavigateToURL,
                        				isEditingURL: $isEditingURL,
                        				pageIsLoading: $pageIsLoading,
                        				onReload: onReload,
                        				onStop: onStop,
                        				onZoomIn: onZoomIn,
                        				onZoomOut: onZoomOut,
                        				getZoomLevel: getZoomLevel,
                        				instantScrollTrigger: instantScrollTrigger
                        			)
							.frame(width: availableWidth, height: elementHeight)
							.blur(radius: isVisible ? 0 : ChromeMetrics.blurRadius)
							.opacity(isVisible ? 1 : 0)
							.offset(y: isVisible ? 0 : (position == .top ? -edgeOffset : edgeOffset))
							.animation(appearAnimation, value: isVisible)
					}
					.frame(height: elementHeight)

					// Кнопка плюс
					plusButton()
						.blur(radius: isVisible ? 0 : ChromeMetrics.blurRadius)
						.opacity(isVisible ? 1 : 0)
						.offset(y: isVisible ? 0 : (position == .top ? -edgeOffset : edgeOffset))
						.animation(appearAnimation, value: isVisible)
				}
				.frame(height: elementHeight)
				.padding(.vertical, ChromeMetrics.padding) // 8px сверху и снизу
				.padding(.leading, position == .top ? ChromeMetrics.trafficLightsPadding + ChromeMetrics.padding : ChromeMetrics.padding) // 80px + 8px для traffic lights + обычный padding
				.padding(.trailing, ChromeMetrics.padding) // 8px справа
			}
		}
		.frame(height: barHeight)
	}

	@ViewBuilder
	private func plusButton() -> some View {
		Button(action: {
			onPlus()
            $isEditingURL.wrappedValue = false
		}) {
			ZStack {
				Circle()
					.fill(Color.clear)
					.frame(width: elementHeight, height: elementHeight)
					.glassEffect(.clear.interactive())
					.shadow(color: .black.opacity(ChromeMetrics.shadowOpacity), radius: ChromeMetrics.shadowBlur, x: 0, y: ChromeMetrics.shadowOffset)

				Image(systemName: "plus")
					.font(.system(size: 16, weight: .semibold))
					.foregroundColor(.primary)
			}
		}
		.buttonStyle(.plain)
		.frame(width: elementHeight, height: elementHeight)
	}

	private var shouldShow: Bool { true }
}

// MARK: - Unified hover bar container
private struct HoverBarContainer: View {
    let position: HoverPosition
    let barHeight: CGFloat
    @Binding var isVisible: Bool
    let tabs: [TabData]
    let currentIndex: Int
    let onSelect: (Int) -> Void
    let onClose: (Int) -> Void
    let onPlus: () -> Void
    let onNavigateToURL: (String) -> Void
    @Binding var isEditingURL: Bool
    @Binding var pageProgress: Double
    @Binding var pageIsLoading: Bool
    // Actions forwarded from ContentView
    let onReload: () -> Void
    let onStop: () -> Void
    let onZoomIn: () -> Void
    let onZoomOut: () -> Void
    let getZoomLevel: () -> Double
    // Trigger for instant, non-animated snap to current tab
    let instantScrollTrigger: Int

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
            onNavigateToURL: onNavigateToURL,
            isEditingURL: $isEditingURL,
            pageProgress: $pageProgress,
            pageIsLoading: $pageIsLoading,
            instantScrollTrigger: instantScrollTrigger,
            onReload: onReload,
            onStop: onStop,
            onZoomIn: onZoomIn,
            onZoomOut: onZoomOut,
            getZoomLevel: getZoomLevel
        )
    }
}
