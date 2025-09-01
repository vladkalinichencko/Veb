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
	static let verticalContentInset: CGFloat = 8
	static let elementShrink: CGFloat = 4
	static let interItemSpacing: CGFloat = 16
	static let toolbarRightInset: CGFloat = 8
	static let toolbarLeftInsetAfterTraffic: CGFloat = 8
	static let tabCapsuleBaseWidth: CGFloat = 60
	static let centerOverlayBaseWidth: CGFloat = 240
	static let hoverHideDelay: TimeInterval = 0.1
	static let animationDuration: TimeInterval = 0.3
	static let hideOffsetExtra: CGFloat = 16
	static let edgeAppearOffset: CGFloat = 10
	static let topOffset: CGFloat = 8 // Сдвиг вниз для верхней позиции
	static let bottomOffset: CGFloat = -2 // Сдвиг вниз для нижней позиции (опустить таб-бар на 4px)
	static var springAnimation: Animation { .spring(response: 0.36, dampingFraction: 0.6) }
	// Очень крутая пружина для агрессивного снапа к ближайшей вкладке
	static var snapSpring: Animation { .spring(response: 0.12, dampingFraction: 0.98) }
	// Настройки карусели
	static let carouselSnapThreshold: CGFloat = 0.3
	// Высота ховера-бара
	static let hoverBarHeight: CGFloat = 52
	// Отступ слева для светофоров
	static let topLeftTrafficPadding: CGFloat = 80
	// Доп. высота градиента
	static let gradientExtraHeight: CGFloat = 0
	// Размытие ховер-бара
	static let hoverBlurRadius: CGFloat = 20
	// Типографика вкладки
	static let tabFontSize: CGFloat = 17
	static let tabInnerHorizontalPadding: CGFloat = 12
	// Размеры вкладок
	static let tabMinWidth: CGFloat = 88
	static let tabMaxWidth: CGFloat = 220
	static let tabIconSize: CGFloat = 14
	static let tabIconLeadingSpacing: CGFloat = 6
	// Тени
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
		if activate { currentIndex = insertIndex }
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
                        ProgressView().scaleEffect(0.6)
                            .frame(width: ChromeMetrics.tabIconSize, height: ChromeMetrics.tabIconSize)
                    }
                }
            } else if isResolving {
                ProgressView().scaleEffect(0.6)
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
            HStack(spacing: ChromeMetrics.tabIconLeadingSpacing) {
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
            .padding(.horizontal, ChromeMetrics.tabInnerHorizontalPadding)
            .frame(maxWidth: ChromeMetrics.tabMaxWidth)

            // Если текст слишком длинный, используем обрезку
            HStack(spacing: ChromeMetrics.tabIconLeadingSpacing) {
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
            .padding(.horizontal, ChromeMetrics.tabInnerHorizontalPadding)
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
			ForEach(Array(vm.tabs.enumerated()), id: \.element.id) { idx, tab in
				CEFWebView(
					urlString: tab.url,
					externalProgress: Binding(
						get: { vm.tabs.indices.contains(idx) ? vm.tabs[idx].progress : 0.0 },
						set: { v in
							if vm.tabs.indices.contains(idx) { vm.tabs[idx].progress = v }
							if idx == vm.currentIndex { vm.pageProgress = v }
						}
					),
					externalIsLoading: Binding(
						get: { vm.tabs.indices.contains(idx) ? vm.tabs[idx].isLoading : false },
						set: { v in
							if vm.tabs.indices.contains(idx) { vm.tabs[idx].isLoading = v }
							if idx == vm.currentIndex { vm.pageIsLoading = v }
						}
					),
					externalTitle: Binding(
						get: { vm.tabs.indices.contains(idx) ? vm.tabs[idx].pageTitle : "" },
						set: { v in
							if vm.tabs.indices.contains(idx) {
								vm.tabs[idx].pageTitle = v
								// Update the display title as well
								if !v.isEmpty {
									vm.tabs[idx].title = v
								}
							}
						}
					)
				)
                    .ignoresSafeArea()
                    .id("cef-view-\(tab.id)")
					.opacity(idx == vm.currentIndex ? 1 : 0)
					.allowsHitTesting(idx == vm.currentIndex)
			}
		}
		.overlay(alignment: .top) {
			if vm.pageIsLoading || vm.pageProgress < 1.0 {
				TopLoadingProgressLine(progress: vm.pageProgress)
					.frame(maxWidth: .infinity, alignment: .topLeading)
					.ignoresSafeArea(.all, edges: .top)
					.allowsHitTesting(false)
			}
		}
		.overlay(alignment: .top) {
			ZStack(alignment: .top) {
				TopHoverTracker(isVisible: Binding(get: { vm.topHoverActive }, set: { newValue in
					// Блокируем изменения visibility в режиме редактирования URL
					if !vm.isEditingURL {
						vm.topHoverActive = newValue
					}
				}))
					.frame(height: ChromeMetrics.hoverBarHeight)
					.allowsHitTesting(false)
				if barPosition == "top" {
					HoverBarContainer(
						position: .top,
						barHeight: ChromeMetrics.hoverBarHeight,
						isVisible: Binding(get: { vm.topHoverActive }, set: { vm.topHoverActive = $0 }),
						tabs: vm.tabs,
						currentIndex: vm.currentIndex,
						onSelect: { idx in vm.currentIndex = idx },
						onClose: { idx in vm.closeTab(at: idx) },
						onPlus: {
							// Выход из режима редактирования при создании новой вкладки
							vm.addNewTab()
						},
						onNavigateToURL: { url in vm.navigateToURL(url) },
						isEditingURL: Binding(get: { vm.isEditingURL }, set: { vm.isEditingURL = $0 }),
						pageProgress: Binding(get: { vm.pageProgress }, set: { vm.pageProgress = $0 }),
						pageIsLoading: Binding(get: { vm.pageIsLoading }, set: { vm.pageIsLoading = $0 })
					)
					.ignoresSafeArea(.all, edges: .top)
				}
			}
		}
		.overlay(alignment: .bottom) {
			ZStack(alignment: .bottom) {
				if barPosition == "bottom" {
					BottomHoverTracker(barHeight: ChromeMetrics.hoverBarHeight, isVisible: Binding(get: { vm.bottomHoverActive }, set: { newValue in
						// Блокируем изменения visibility в режиме редактирования URL
						if !vm.isEditingURL {
							vm.bottomHoverActive = newValue
						}
					}))
						.frame(height: ChromeMetrics.hoverBarHeight)
						.allowsHitTesting(false)
					HoverBarContainer(
						position: .bottom,
						barHeight: ChromeMetrics.hoverBarHeight,
						isVisible: Binding(get: { vm.bottomHoverActive }, set: { vm.bottomHoverActive = $0 }),
						tabs: vm.tabs,
						currentIndex: vm.currentIndex,
						onSelect: { idx in vm.currentIndex = idx },
						onClose: { idx in vm.closeTab(at: idx) },
						onPlus: {
							// Выход из режима редактирования при создании новой вкладки
							vm.addNewTab()
						},
						onNavigateToURL: { url in vm.navigateToURL(url) },
						isEditingURL: Binding(get: { vm.isEditingURL }, set: { vm.isEditingURL = $0 }),
						pageProgress: Binding(get: { vm.pageProgress }, set: { vm.pageProgress = $0 }),
						pageIsLoading: Binding(get: { vm.pageIsLoading }, set: { vm.pageIsLoading = $0 })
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
		.onChange(of: vm.currentIndex) { _, newIndex in
			if vm.tabs.indices.contains(newIndex) {
				vm.pageProgress = vm.tabs[newIndex].progress
				vm.pageIsLoading = vm.tabs[newIndex].isLoading
			}
			vm.savePersistentState()
		}
		.onChange(of: vm.tabs) { _, _ in
			vm.savePersistentState()
		}
		.onReceive(NotificationCenter.default.publisher(for: Notification.Name("CEFNewTabRequested"))) { note in
			if let userInfo = note.userInfo as? [String: Any] {
				let url = (userInfo["url"] as? String) ?? "https://ya.ru"
				let activate = (userInfo["activate"] as? NSNumber)?.boolValue ?? true
				vm.addNewTab(urlString: url, activate: activate)
			}
		}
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

	@State private var scrollSelection: UUID?
	@State private var firstTabWidthMeasured: CGFloat = ChromeMetrics.tabMinWidth
	@State private var lastTabWidthMeasured: CGFloat = ChromeMetrics.tabMinWidth
	@State private var tabWidthById: [UUID: CGFloat] = [:]
	@State private var tabCenterXById: [UUID: CGFloat] = [:] // Отслеживаем позицию центра каждой вкладки
	@State private var scrollViewCenterX: CGFloat = 0 // Позиция центра scroll view
	@State private var editingURL: String = ""
	@FocusState private var isURLEditorFocused: Bool

	var contentHeight: CGFloat { max(0, barHeight - ChromeMetrics.verticalContentInset) }
	var elementHeight: CGFloat { max(0, contentHeight - ChromeMetrics.elementShrink) }

	// Изолируем сложный ForEach в @ViewBuilder, чтобы помочь компилятору
	@ViewBuilder
	private func tabItems() -> some View {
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
						// Don't use animation here to prevent conflicts with scroll position
						onSelect(idx)
						scrollSelection = tab.id
					}
				},
				onClose: { onClose(idx) },
				isLoading: tab.isLoading
			)
			.id(tab.id)
			.scrollTransition(.interactive, axis: .horizontal) { content, phase in
				content.scaleEffect(phase.isIdentity ? 1.0 : 0.95)
					.opacity(phase.isIdentity ? 1.0 : 0.7)
			}
			.background(
				GeometryReader { g in
					Color.clear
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
						.onChange(of: g.frame(in: .global).midX) { _, newCenter in
							// Отслеживаем глобальную позицию центра вкладки
							tabCenterXById[tab.id] = newCenter
							// Определяем активную вкладку на основе близости к центру
							updateActiveTabFromPositions()
						}
				}
			)
		}
		.scrollTargetLayout()
	}

	// Функция для определения активной вкладки по позициям
	private func updateActiveTabFromPositions() {
		guard !tabs.isEmpty else { return }

		var nearestIndex = 0
		var minDistance = CGFloat.greatestFiniteMagnitude

		// Проходим по всем вкладкам и ищем ближайшую к центру ScrollView
		for (index, tab) in tabs.enumerated() {
			let tabCenter = tabCenterXById[tab.id] ?? 0
			let distance = abs(tabCenter - scrollViewCenterX)

			if distance < minDistance {
				minDistance = distance
				nearestIndex = index
			}
		}

		// Обновляем активную вкладку только если она изменилась
		let nearestTabId = tabs[nearestIndex].id
		if scrollSelection != nearestTabId {
			// Обновляем SwiftUI состояние
			scrollSelection = nearestTabId
			onSelect(nearestIndex)
		}
	}

	// Разбиваем сложную иерархию на отдельный билдер, чтобы ускорить типизацию
	@ViewBuilder
	private func carouselContent(width: CGFloat) -> some View {
		let currentTabId = tabs.indices.contains(currentIndex) ? tabs[currentIndex].id : nil
		let effectiveTabId = scrollSelection ?? currentTabId
		let effectiveTabWidth = (effectiveTabId.flatMap { tabWidthById[$0] }) ?? ChromeMetrics.tabMinWidth
		
		// Размер ScrollView (без кнопки + и с учетом отступов)
		let scrollViewWidth = width - elementHeight - ChromeMetrics.interItemSpacing - ChromeMetrics.toolbarLeftInsetAfterTraffic

		HStack(spacing: ChromeMetrics.interItemSpacing) {
			ZStack {
				// Единая анимированная капсула, которая меняет размер
				Color.clear
					.frame(
						width: isEditingURL ? scrollViewWidth : effectiveTabWidth,
						height: elementHeight
					)
					.background(Color.clear, in: Capsule())
					.glassEffect(.clear.interactive(), in: Capsule())
					.shadow(color: .black.opacity(ChromeMetrics.shadeOpacity), radius: ChromeMetrics.shadeBlurRadius, x: 0, y: ChromeMetrics.shadeOffset)
					.allowsHitTesting(false)
					.animation(.spring(response: 0.35, dampingFraction: 0.75), value: isEditingURL)
					.animation(ChromeMetrics.snapSpring, value: effectiveTabWidth)

				if isEditingURL {
					// Содержимое режима редактирования URL
					urlEditingContent(width: scrollViewWidth)
				} else {
					// Нормальный режим с вкладками
					tabsContent(width: scrollViewWidth)
				}
			}

			plusButton()
		}
		.padding(.leading, ChromeMetrics.toolbarLeftInsetAfterTraffic) // Добавляем отступ слева
	}

	@ViewBuilder
	private func tabsContent(width: CGFloat) -> some View {
		let currentTabId = tabs.indices.contains(currentIndex) ? tabs[currentIndex].id : nil
		let effectiveTabId = scrollSelection ?? currentTabId
		let effectiveTabWidth = (effectiveTabId.flatMap { tabWidthById[$0] }) ?? ChromeMetrics.tabMinWidth

		GeometryReader { geometry in
			let scrollViewWidth = geometry.size.width
			let tabInset = max(0, scrollViewWidth / 2 - effectiveTabWidth / 2)

			ScrollView(.horizontal, showsIndicators: false) {
				VStack(spacing: 0) {
					HStack(spacing: ChromeMetrics.interItemSpacing) {
						tabItems()
					}
					.padding(.horizontal, tabInset)
				}
			}
			.padding(.top, 14) // Выравниваем ScrollView с капсулой и кнопкой плюс
			.scrollBounceBehavior(.basedOnSize, axes: .horizontal)
			.scrollIndicators(.hidden, axes: .vertical)
			.defaultScrollAnchor(.center)
			.scrollTargetBehavior(.viewAligned(limitBehavior: .always, anchor: .center))
			.scrollPosition(id: $scrollSelection, anchor: .center)
			.overlay(
				GeometryReader { scrollGeometry in
					Color.clear
						.onChange(of: scrollGeometry.frame(in: .global).midX) { _, newCenter in
							scrollViewCenterX = newCenter
							updateActiveTabFromPositions()
						}
				}
			)
			.frame(maxWidth: .infinity)
			.frame(height: elementHeight)
			.opacity(isEditingURL ? 0 : 1)
			.animation(.spring(response: 0.35, dampingFraction: 0.75), value: isEditingURL)
		}
	}

	@ViewBuilder
	private func plusButton() -> some View {
		Button(action: {
			onPlus()
			isEditingURL = false
		}) {
			ZStack {
				Circle()
					.fill(Color.clear)
					.frame(width: elementHeight, height: elementHeight)
					.glassEffect(.clear.interactive(), in: Circle())
					.shadow(color: .black.opacity(ChromeMetrics.shadeOpacity), radius: ChromeMetrics.shadeBlurRadius, x: 0, y: ChromeMetrics.shadeOffset)

				Image(systemName: "plus")
					.font(.system(size: 16, weight: .semibold))
					.foregroundColor(.primary)
			}
		}
		.buttonStyle(.plain)
		.frame(width: elementHeight, height: elementHeight)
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
				.frame(minWidth: width - 4 * ChromeMetrics.tabInnerHorizontalPadding) // Минимальная ширина для прокрутки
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
		.frame(width: width - 4 * ChromeMetrics.tabInnerHorizontalPadding)
		.frame(height: elementHeight)
	}

	var body: some View {
		return GeometryReader { proxy in
			carouselContent(width: proxy.size.width)
		}
		.frame(height: barHeight)
		.animation(.spring(response: 0.35, dampingFraction: 0.75), value: isEditingURL)
		.onChange(of: currentIndex) { _, new in
			guard tabs.indices.contains(new) else { return }
			scrollSelection = tabs[new].id
		}
		.onChange(of: tabs) { _, _ in
			if tabs.indices.contains(currentIndex) {
				scrollSelection = tabs[currentIndex].id
			} else if let first = tabs.first {
				scrollSelection = first.id
			} else {
				scrollSelection = nil
			}
		}
		.onChange(of: scrollSelection) { _, new in
			guard let id = new, let idx = tabs.firstIndex(where: { $0.id == id }) else {
				return
			}
			if idx != currentIndex {
				// Remove animation to prevent conflicts with scroll position updates
				onSelect(idx)
			}
		}
		.onAppear {
			if tabs.indices.contains(currentIndex) {
				scrollSelection = tabs[currentIndex].id
			} else if let first = tabs.first {
				scrollSelection = first.id
			} else {
				scrollSelection = nil
			}
		}
	}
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
        .frame(height: 2)
    }
}

private enum HoverPosition { case top, bottom }

private struct TopHoverTracker: NSViewRepresentable {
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

	func updateNSView(_ nsView: NSView, context: Context) {}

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
			let rect = NSRect(x: 0, y: ChromeMetrics.bottomOffset, width: full.width, height: max(0, barHeight))
			let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInKeyWindow]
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
		}

		private func removeWindowResizeObserver() {
			if let obs = resizeObserver { NotificationCenter.default.removeObserver(obs) }
			resizeObserver = nil
		}

		override func mouseEntered(with event: NSEvent) { visibilityHandler?(true) }
		override func mouseExited(with event: NSEvent) { visibilityHandler?(false) }
		override func mouseMoved(with event: NSEvent) { updateHoverStateForCurrentMouseLocation() }

		private func updateHoverStateForCurrentMouseLocation() {
			guard let window = self.window, let frameView = window.contentView?.superview else { return }
			if window.styleMask.contains(.fullScreen) {
				visibilityHandler?(true)
				return
			}
			let mouseInWindow = window.mouseLocationOutsideOfEventStream
			let full = frameView.bounds
			let bottomRect = NSRect(x: 0, y: ChromeMetrics.bottomOffset, width: full.width, height: max(0, barHeight))
			visibilityHandler?(bottomRect.contains(mouseInWindow))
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
			Rectangle()
				.fill(Color.clear)
				.frame(height: barHeight + ChromeMetrics.gradientExtraHeight)
				.allowsHitTesting(false)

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

			if shouldShow {
				GeometryReader { proxy in
					let leftInset: CGFloat = position == .top ? ChromeMetrics.topLeftTrafficPadding : 0
					let rightInset: CGFloat = ChromeMetrics.toolbarRightInset
					let availableWidth: CGFloat = max(0, proxy.size.width - leftInset - rightInset)
					TabBar(
						tabs: tabs,
						currentIndex: currentIndex,
						onSelect: onSelect,
						onClose: onClose,
						barHeight: barHeight,
						onPlus: onPlus,
						onNavigateToURL: onNavigateToURL,
						isEditingURL: $isEditingURL
					)
						.frame(width: availableWidth, height: barHeight)
						.position(x: leftInset + availableWidth / 2, y: barHeight / 2)
						.offset(y: position == .top ? ChromeMetrics.topOffset : ChromeMetrics.bottomOffset)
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
			pageIsLoading: $pageIsLoading
		)
	}
}
