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
	static let tabPadding: CGFloat = 12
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
	@AppStorage("barPosition") private var barPosition: String = "top" // top or bottom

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
				GeometryReader { windowGeometry in
					let progressHeight = windowGeometry.size.height / 2

					// Используем VStack для правильного позиционирования
					VStack(spacing: 0) {
						if barPosition == "top" {
							// Верхняя позиция
							LoadingProgressLine(
								progress: vm.pageProgress,
								windowHeight: progressHeight,
								position: .top
							)
							Spacer() // Заполняет нижнюю половину
						} else {
							// Нижняя позиция
							Spacer() // Заполняет верхнюю половину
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
				}
			}
		}
		.overlay(alignment: .top) {
			ZStack(alignment: .top) {
				HoverTracker(
					position: .top,
					barHeight: ChromeMetrics.hoverBarHeight,
					isVisible: Binding(get: { vm.topHoverActive }, set: { newValue in
						// Блокируем изменения visibility в режиме редактирования URL
						if !vm.isEditingURL {
							vm.topHoverActive = newValue
						}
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
			// topOffset был равен 0, поэтому смещение убрано
		}
		.overlay(alignment: .bottom) {
			ZStack(alignment: .bottom) {
				if barPosition == "bottom" {
									HoverTracker(
					position: .bottom,
					barHeight: ChromeMetrics.hoverBarHeight,
					isVisible: Binding(get: { vm.bottomHoverActive }, set: { newValue in
						// Блокируем изменения visibility в режиме редактирования URL
						if !vm.isEditingURL {
							vm.bottomHoverActive = newValue
						}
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
			.offset(y: barPosition == "bottom" ? -2 : 0) // bottomOffset был равен -2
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

	@State private var firstTabWidthMeasured: CGFloat = ChromeMetrics.tabMinWidth
	@State private var lastTabWidthMeasured: CGFloat = ChromeMetrics.tabMinWidth
	@State private var tabWidthById: [UUID: CGFloat] = [:]
	@State private var tabCenterXById: [UUID: CGFloat] = [:] // Отслеживаем позицию центра каждой вкладки
	@State private var scrollViewCenterX: CGFloat = 0 // Позиция центра scroll view
	@State private var scrollViewProxy: ScrollViewProxy? = nil // Прокси для программного скроллинга
	@State private var isCenteringTab: Bool = false // Флаг предотвращения бесконечного цикла центрирования
	@State private var lastScrollMidX: CGFloat = 0
	@State private var lastScrollTime: TimeInterval = 0
	@State private var idleDebounceWorkItem: DispatchWorkItem? = nil // debounce when no scroll changes
	@State private var editingURL: String = ""
	@FocusState private var isURLEditorFocused: Bool

	var elementHeight: CGFloat { ChromeMetrics.elementSize }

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
						// Просто обновляем currentIndex
						onSelect(idx)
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
							// лог: изменение центра вкладки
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
		if tabs.isEmpty { return }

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

		// Немедленно обновляем активную вкладку для подсветки во время скролла
		if nearestIndex != currentIndex {
			onSelect(nearestIndex)
		}

		// Триггерим unified snap решение (минимальная логика)
		// Если уже идёт центрирование, не запускаем новый
		if !isCenteringTab {
			snapIfNeeded(nearestIndex: nearestIndex, nearestDistance: minDistance)
		}
	}

	// Unified snap decision: always snap to nearestIndex
	private func snapIfNeeded(nearestIndex: Int, nearestDistance: CGFloat) {
		guard scrollViewProxy != nil else { return }
		// Always perform snap to nearestIndex (covers case nearest==current as well)
		snapToTab(nearestIndex)
	}

	// remove centerCurrentTabIfNeeded (its logic moved into snapIfNeeded)
	// (we'll keep the function name but make it call snapIfNeeded for backward compatibility)
	private func centerCurrentTabIfNeeded() {
		// backward compatibility: compute current nearest and call unified snap
		var nearestIndex = 0
		var minDistance = CGFloat.greatestFiniteMagnitude
		for (index, tab) in tabs.enumerated() {
			let c = tabCenterXById[tab.id] ?? 0
			let d = abs(c - scrollViewCenterX)
			if d < minDistance { minDistance = d; nearestIndex = index }
		}
		snapIfNeeded(nearestIndex: nearestIndex, nearestDistance: minDistance)
	}

	// Разбиваем сложную иерархию на отдельный билдер, чтобы ускорить типизацию
	@ViewBuilder
	private func carouselContent(width: CGFloat) -> some View {
		let currentTabId = tabs.indices.contains(currentIndex) ? tabs[currentIndex].id : nil
		let effectiveTabId = currentTabId

		// В режиме редактирования капсула расширяется до полной ширины
		let capsuleWidth = isEditingURL ? width : (effectiveTabId.flatMap { tabWidthById[$0] }) ?? ChromeMetrics.tabMinWidth

		ZStack {
			// Капсула как background (расширяется до полной ширины в режиме редактирования)
			Color.clear
				.frame(width: capsuleWidth, height: elementHeight)
				.background(Color.clear, in: Capsule())
				.glassEffect(.clear.interactive(), in: Capsule())
				.shadow(color: .black.opacity(ChromeMetrics.shadowOpacity), radius: ChromeMetrics.shadowBlur, x: 0, y: ChromeMetrics.shadowOffset)
				.allowsHitTesting(false)
				.animation(ChromeMetrics.expandSpring, value: capsuleWidth)

			// Переключаемся между режимами: вкладки или редактирование URL
			if isEditingURL {
				urlEditingContent(width: width)
			} else {
				tabsContent(width: width)
			}
		}
		.frame(height: elementHeight)
	}

	@ViewBuilder
	private func tabsContent(width: CGFloat) -> some View {
		let currentTabId = tabs.indices.contains(currentIndex) ? tabs[currentIndex].id : nil
		let effectiveTabId = currentTabId
		let effectiveTabWidth = (effectiveTabId.flatMap { tabWidthById[$0] }) ?? ChromeMetrics.tabMinWidth

		GeometryReader { geometry in
			let scrollViewWidth = geometry.size.width
			let tabInset = max(0, scrollViewWidth / 2 - effectiveTabWidth / 2)

			ScrollViewReader { proxy in
				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: ChromeMetrics.interItemSpacing) {
						tabItems()
					}
					.padding(.horizontal, tabInset)
				}
				.onAppear {
					scrollViewProxy = proxy
				}
			}
			.frame(height: elementHeight) // Важно: устанавливаем высоту ScrollView
			.scrollBounceBehavior(.basedOnSize, axes: .horizontal)
			.scrollIndicators(.hidden, axes: .vertical)
			.defaultScrollAnchor(.center)
			.overlay(
				GeometryReader { scrollGeometry in
					Color.clear
						.onChange(of: scrollGeometry.frame(in: .global).midX) { oldCenter, newCenter in
							let dx = newCenter - lastScrollMidX
							// print("[Tabs][scrollGeometry] onChange: dx=\(Int(dx)), oldCenter=\(Int(oldCenter)), newCenter=\(Int(newCenter)), isCenteringTab=\(isCenteringTab)")

							if abs(dx) > 5.0 { // Если движение больше 5px, считаем что drag started
								// print("[Tabs][drag] started: dx=\(Int(dx)) from=\(Int(oldCenter)) to=\(Int(newCenter))")
							}

							// Если есть заметное движение пользователя во время programmatic centering — считаем, что он прервал центрирование
							if isCenteringTab && abs(dx) > 1.0 {
								isCenteringTab = false
							}

							lastScrollMidX = newCenter

							// отменяем предыдущий debounce, если есть
							if let w = idleDebounceWorkItem {
								w.cancel()
								idleDebounceWorkItem = nil
							}

							// планируем новый debounce: если нет изменений 0.05s — считаем, что скролл остановился
							let work = DispatchWorkItem {
								// центрируем активную вкладку по id
								guard self.tabs.indices.contains(self.currentIndex) else { return }
								let activeId = self.tabs[self.currentIndex].id
								let activeCenter = self.tabCenterXById[activeId] ?? 0
								let dist = abs(activeCenter - self.scrollViewCenterX)
								if dist > 5.0 && !self.isCenteringTab {
									self.snapToTab(self.currentIndex)
								}
							}
							idleDebounceWorkItem = work
							DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work)

							// обновляем центр для определения nearest
							scrollViewCenterX = newCenter
							updateActiveTabFromPositions()
						}
				}
			)
			.opacity(isEditingURL ? 0 : 1)
			.animation(.spring(response: 0.35, dampingFraction: 0.75), value: isEditingURL)
		}
		.frame(height: elementHeight) // GeometryReader тоже должен иметь правильную высоту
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
					.glassEffect(.clear.interactive(), in: Circle())
					.shadow(color: .black.opacity(ChromeMetrics.shadowOpacity), radius: ChromeMetrics.shadowBlur, x: 0, y: ChromeMetrics.shadowOffset)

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
		.onChange(of: currentIndex) { _, new in

			// cancel any pending idle debounce to avoid a stale snap reverting selection
			if let w = idleDebounceWorkItem {
				w.cancel()
				idleDebounceWorkItem = nil
			}

			if !isCenteringTab {
				snapToTab(new)
			}
		}
		.onChange(of: tabs) { _, _ in
			// Когда вкладки изменяются, обновляем определение активной вкладки
			if !isCenteringTab {
				// updateActiveTabFromPositions()
			}
		}
		.onAppear {
			// Определяем активную вкладку при первом появлении
			updateActiveTabFromPositions()
		}
	}

	// Центрирует вкладку по индексу с анимацией
	private func snapToTab(_ index: Int) {
		// print("[Tabs][snapToTab] ENTRY: called for index=\(index), isCenteringTab=\(isCenteringTab)")

		guard let proxy = scrollViewProxy else { // print("[Tabs][snapToTab] no proxy"); return }
			return
		}
		guard tabs.indices.contains(index) else { // print("[Tabs][snapToTab] index out of range"); return }
			return
		}

		let tabId = tabs[index].id
		let beforeCenter = tabCenterXById[tabId] ?? 0
		// print("[Tabs][snapToTab] called for index=\(index) tabId=\(tabId) beforeCenter=\(beforeCenter) scrollViewCenter=\(scrollViewCenterX)")

		isCenteringTab = true
		// print("[Tabs][snapToTab] executing scrollTo for tabId=\(tabId) with anchor=.center")
		// Более медленная retro анимация
		withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) {
			proxy.scrollTo(tabId, anchor: .center)
		}
		// print("[Tabs][snapToTab] scrollTo completed for tabId=\(tabId)")
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.8 + 0.1) {
			let afterCenter = self.tabCenterXById[tabId] ?? 0
			let finalDist = abs(afterCenter - self.scrollViewCenterX)
			// print("[Tabs][snapToTab] after animation: tabId=\(tabId) afterCenter=\(afterCenter) scrollViewCenter=\(self.scrollViewCenterX) finalDist=\(finalDist)")

			self.updateActiveTabFromPositions()
			// если после скролла таб действительно оказался в центре (или очень близко) — сбрасываем флаг

			if finalDist <= 5.0 {
				self.isCenteringTab = false
				// print("[Tabs][snapToTab] SUCCESS: tab centered within 5px")

			} else {
				// print("[Tabs][snapToTab] FAILURE: tab not centered, distance=\(finalDist)")
				// Попробуем еще раз через 0.1 сек с более сильной анимацией
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
					// print("[Tabs][snapToTab] RETRY: attempting second scrollTo for tabId=\(tabId)")
					withAnimation(.spring(response: 0.6, dampingFraction: 0.9)) {
						self.scrollViewProxy?.scrollTo(tabId, anchor: .center)
					}
					// Проверяем результат второй попытки
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + 0.1) {
						let retryAfterCenter = self.tabCenterXById[tabId] ?? 0
						let retryFinalDist = abs(retryAfterCenter - self.scrollViewCenterX)
						// print("[Tabs][snapToTab] RETRY result: afterCenter=\(retryAfterCenter) finalDist=\(retryFinalDist)")
						if retryFinalDist <= 10.0 {
							// print("[Tabs][snapToTab] RETRY SUCCESS: tab centered within 10px")
						} else {
							// print("[Tabs][snapToTab] RETRY FAILURE: giving up")
						}
						self.isCenteringTab = false
					}
				}
			}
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
			if window.styleMask.contains(.fullScreen) {
				visibilityHandler?(true)
				return
			}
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
							isEditingURL: $isEditingURL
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
					.glassEffect(.clear.interactive(), in: Circle())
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
