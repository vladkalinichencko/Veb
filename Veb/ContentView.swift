//
//  ContentView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI

struct TabData: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var url: String
    var isActive: Bool = false

    static func == (lhs: TabData, rhs: TabData) -> Bool {
        lhs.id == rhs.id
    }
}

struct ContentView: View {
    // Minimal state: list of tabs and current index
    @State private var tabs: [TabData] = [
        TabData(title: "Yandex", url: "https://ya.ru", isActive: true)
    ]
    @State private var currentTabIndex: Int = 0
    @State private var editingTabId: UUID? = nil
    @State private var editingText: String = ""

    var body: some View {
        ZStack {
            ZStack {
                ForEach(0..<tabs.count, id: \.self) { index in
                    let tab = tabs[index]
                    CEFWebView(urlString: tab.url)
                        .id(tab.id)
                        .opacity(index == currentTabIndex ? 1 : 0)
                        .allowsHitTesting(index == currentTabIndex)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
        }
        .background(
            TitlebarAccessory {
                TabStripView(
                    tabs: tabs,
                    currentIndex: currentTabIndex,
                    editingTabId: editingTabId,
                    editingText: editingText,
                    onSelect: { index in switchToTab(index) },
                    onAdd: { addNewTab() },
                    onClose: { index in closeTab(index) },
                    onBeginEdit: { index in beginEdit(for: index) },
                    onCommitEdit: { index, text in commitEdit(for: index, text: text) },
                    onCancelEdit: { cancelEdit() }
                )
            }
        )
        .background(WindowConfigurator())
    }

    private var activeTitle: String {
        tabs.indices.contains(currentTabIndex) ? tabs[currentTabIndex].title : ""
    }

    private func addNewTab() {
        let new = TabData(title: "Yandex", url: "https://ya.ru", isActive: true)
        tabs.append(new)
        currentTabIndex = tabs.count - 1
    }
    
    private func switchToTab(_ index: Int) {
        guard tabs.indices.contains(index) else { return }
        currentTabIndex = index
    }

    private func closeTab(_ index: Int) {
        guard tabs.indices.contains(index) else { return }
        tabs.remove(at: index)
        if tabs.isEmpty {
            tabs = [TabData(title: "New Tab", url: "https://ya.ru", isActive: true)]
            currentTabIndex = 0
        } else if index <= currentTabIndex {
            currentTabIndex = max(0, currentTabIndex - 1)
        }
        if let eid = editingTabId, !tabs.contains(where: { $0.id == eid }) {
            editingTabId = nil
            editingText = ""
        }
    }

    private func beginEdit(for index: Int) {
        guard tabs.indices.contains(index) else { return }
        editingTabId = tabs[index].id
        editingText = tabs[index].url
    }

    private func commitEdit(for index: Int, text: String) {
        guard tabs.indices.contains(index) else { return }
        let normalized = normalizeInputToURL(text)
        tabs[index].url = normalized
        tabs[index].title = titleFromURLString(normalized)
        editingTabId = nil
        editingText = ""
        currentTabIndex = index
    }

    private func cancelEdit() {
        editingTabId = nil
        editingText = ""
    }

    private func normalizeInputToURL(_ input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "https://ya.ru" }
        if let url = URL(string: s), url.scheme != nil {
            return s
        }
        if let _ = URLComponents(string: s) {
            return "https://" + s
        }
        return "https://" + s
    }

    private func titleFromURLString(_ s: String) -> String {
        guard let url = URL(string: s) else { return s }
        return url.host ?? s
    }
}

// MARK: - Titlebar Accessory (custom content without SwiftUI toolbar)
private struct TitlebarAccessory<Content: View>: NSViewRepresentable {
    let content: () -> Content

    final class Coordinator {
        var accessory: NSTitlebarAccessoryViewController?
        var hosting: NSHostingView<AnyView>?
        let toolbarDelegate = MinimalToolbarDelegate()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }

            // Ensure window is classified as a toolbar window to get larger corner radius
            if window.toolbar == nil {
                let tb = NSToolbar(identifier: NSToolbar.Identifier("Veb.MinimalToolbar"))
                tb.delegate = context.coordinator.toolbarDelegate
                tb.displayMode = .iconOnly
                tb.sizeMode = .regular
                tb.allowsUserCustomization = false
                tb.autosavesConfiguration = false
                window.toolbar = tb
                window.toolbarStyle = .unifiedCompact
                window.toolbar?.isVisible = true
                if let tb = window.toolbar {
                    tb.allowsUserCustomization = false
                    tb.autosavesConfiguration = false
                    tb.delegate = context.coordinator.toolbarDelegate
                }
                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.styleMask.insert(.fullSizeContentView)
                window.isMovableByWindowBackground = true
            }

            let anyView = AnyView(content())
            if let hosting = context.coordinator.hosting {
                hosting.rootView = anyView
                hosting.needsLayout = true
            } else {
                let hosting = NoMenuHostingView(rootView: anyView)
                hosting.translatesAutoresizingMaskIntoConstraints = false
                // Interceptor accessory to swallow right-clicks across titlebar
                let interceptor = NSTitlebarAccessoryViewController()
                let interceptView = NoMenuView()
                interceptView.translatesAutoresizingMaskIntoConstraints = false
                interceptor.view = interceptView
                interceptor.layoutAttribute = .top
                window.addTitlebarAccessoryViewController(interceptor)
                if let svI = interceptView.superview {
                    interceptView.leadingAnchor.constraint(equalTo: svI.leadingAnchor).isActive = true
                    interceptView.trailingAnchor.constraint(equalTo: svI.trailingAnchor).isActive = true
                    interceptView.topAnchor.constraint(equalTo: svI.topAnchor).isActive = true
                    interceptView.bottomAnchor.constraint(equalTo: svI.bottomAnchor).isActive = true
                }

                let accessory = NSTitlebarAccessoryViewController()
                accessory.view = hosting
                accessory.layoutAttribute = .top
                context.coordinator.accessory = accessory
                context.coordinator.hosting = hosting

                // Insert as a centered accessory if possible (fallback to trailing)
                window.addTitlebarAccessoryViewController(accessory)

                // Constrain height and pin to fill the titlebar width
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

private final class MinimalToolbarDelegate: NSObject, NSToolbarDelegate {
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return [NSToolbarItem.Identifier("HiddenItem")]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return [NSToolbarItem.Identifier("HiddenItem")]
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if itemIdentifier == NSToolbarItem.Identifier("HiddenItem") {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.view = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
            return item
        }
        return nil
    }
}

// Hosting view that suppresses the toolbar contextual menu
private final class NoMenuHostingView: NSHostingView<AnyView> {
    override func menu(for event: NSEvent) -> NSMenu? { nil }
    override func rightMouseDown(with event: NSEvent) { /* swallow */ }
}

// Empty NSView that swallows right-clicks (for full-titlebar interception)
private final class NoMenuView: NSView {
    override func menu(for event: NSEvent) -> NSMenu? { nil }
    override func rightMouseDown(with event: NSEvent) { /* swallow */ }
}

private struct TabStripView: View {
    let tabs: [TabData]
    let currentIndex: Int
    let editingTabId: UUID?
    let editingText: String
    let onSelect: (Int) -> Void
    let onAdd: () -> Void
    let onClose: (Int) -> Void
    let onBeginEdit: (Int) -> Void
    let onCommitEdit: (Int, String) -> Void
    let onCancelEdit: () -> Void

    @State private var hoveredTabId: UUID? = nil
    @FocusState private var focusedTabId: UUID?
    @State private var localEditingText: String = ""

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(0..<tabs.count, id: \.self) { index in
                            let tab = tabs[index]
                            ZStack(alignment: .trailing) {
                                if index == currentIndex {
                                    Capsule().fill(.ultraThinMaterial)
                                        .frame(height: 44)
                                }
                                HStack(spacing: 8) {
                                    Image(systemName: "globe")
                                        .font(.system(size: 14))
                                    if editingTabId == tab.id {
                                        TextField("", text: Binding(
                                            get: { localEditingText },
                                            set: { localEditingText = $0 }
                                        ), onCommit: {
                                            onCommitEdit(index, localEditingText)
                                        })
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.primary)
                                        .focused($focusedTabId, equals: tab.id)
                                        .onAppear { localEditingText = editingText }
                                        .background(Color.clear)
                                    } else {
                                        Text(tab.title)
                                            .font(.system(size: 14, weight: .semibold))
                                            .lineLimit(1)
                                            .padding(.horizontal, 6)
                                            .background(Capsule().fill(.ultraThinMaterial).opacity(index == currentIndex ? 0.6 : 0))
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)

                                if hoveredTabId == tab.id || index == currentIndex {
                                    Button(action: { onClose(index) }) {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .padding(6)
                                            .background(.ultraThinMaterial)
                                            .clipShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.trailing, 6)
                                }
                            }
                            .foregroundColor(index == currentIndex ? .primary : .secondary)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if index == currentIndex {
                                    onBeginEdit(index)
                                    localEditingText = editingText
                                    focusedTabId = tab.id
                                } else {
                                    onSelect(index)
                                }
                            }
                            .onHover { isHover in
                                hoveredTabId = isHover ? tab.id : (hoveredTabId == tab.id ? nil : hoveredTabId)
                            }
                            .animation(.easeInOut(duration: 0.15), value: hoveredTabId)
                            .id(tab.id)
                            .frame(minWidth: editingTabId == tab.id ? 360 : nil)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.trailing, 56)
                }

                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .frame(minWidth: 44)
                .buttonStyle(.plain)
                .padding(.trailing, 10)
            }
            .frame(maxWidth: .infinity)
            .onChange(of: currentIndex, { _, newValue in
                if tabs.indices.contains(newValue) {
                    let id = tabs[newValue].id
                    proxy.scrollTo(id, anchor: .center)
                }
            })
            .onChange(of: editingTabId, { _, newValue in
                if let newValue, let i = tabs.firstIndex(where: { $0.id == newValue }) {
                    focusedTabId = tabs[i].id
                } else {
                    focusedTabId = nil
                }
            })
        }
    }
}

// MARK: - Window configuration (hide title, optional empty toolbar for rounded shape)
private struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                window.titleVisibility = .hidden
                window.titlebarAppearsTransparent = true
                window.title = ""
                window.titlebarSeparatorStyle = .none
            }
        }
    }
}

#Preview {
    ContentView()
}
