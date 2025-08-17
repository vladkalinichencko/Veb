//
//  ContentView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import Combine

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
    @State private var tabs: [TabData] = [
        TabData(title: "Yandex", url: "https://ya.ru", isActive: true)
    ]
    @State private var currentTabIndex = 0
    @State private var navigationText = "Yandex"
    @State private var isEditingNavigation = false
    @FocusState private var isNavigationFocused: Bool
    @State private var circularOffset: Double = 0 // For circular tab rotation
    @StateObject private var colorExtractor = PixelColorExtractor()
    @State private var colorSampleTimer = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()
    @AppStorage("tabAnimationSpeed") private var animationSpeed = 0.3
    @AppStorage("glassEffectIntensity") private var glassIntensity = 0.8
    
    // Tab display constants
    private let maxTabWidth: CGFloat = 120
    private let tabSpacing: CGFloat = 8
    
    // Calculate circular projection parameters
    private func circularProjection(containerWidth: CGFloat) -> (radius: CGFloat, angleStep: CGFloat) {
        let radius = containerWidth / 2
        let totalTabs = tabs.count
        let angleStep = totalTabs > 1 ? (CGFloat.pi / max(Double(totalTabs - 1), 1.0)) : 0
        return (radius, angleStep)
    }
    
    // Check if circular mode should be enabled
    private func shouldUseCircularMode(containerWidth: CGFloat) -> Bool {
        let estimatedLinearWidth = CGFloat(tabs.count) * (maxTabWidth + tabSpacing)
        return estimatedLinearWidth > containerWidth && tabs.count > 2
    }
    
    // Calculate tab position and visibility
    private func tabProperties(for index: Int, containerWidth: CGFloat) -> (x: CGFloat, scale: CGFloat, opacity: CGFloat, isVisible: Bool) {
        guard shouldUseCircularMode(containerWidth: containerWidth) else {
            // Linear mode - simple centered layout
            let totalWidth = CGFloat(tabs.count) * (maxTabWidth + tabSpacing) - tabSpacing
            let startX = (containerWidth - totalWidth) / 2
            let x = startX + CGFloat(index) * (maxTabWidth + tabSpacing)
            return (x, 1.0, 1.0, true)
        }
        
        // Circular mode
        let projection = circularProjection(containerWidth: containerWidth)
        let relativeIndex = Double(index - currentTabIndex) + circularOffset
        let angle = relativeIndex * projection.angleStep
        
        // Only render visible half of circle (-π/2 to π/2)
        let isVisible = abs(angle) <= CGFloat.pi / 2
        
        guard isVisible else {
            return (0, 0, 0, false)
        }
        
        let cosAngle = cos(angle)
        let scale = max(0, cosAngle)
        let opacity = max(0, cosAngle)
        
        // Project to horizontal position across full available width
        // Keep a small inset equal to half maxTabWidth to avoid clipping at edges
        let usableRadius = max(0, projection.radius - maxTabWidth / 2)
        let x = (containerWidth / 2) + sin(angle) * usableRadius
        
        return (x, scale, opacity, true)
    }
    
    private var trackpadScrollGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                // Convert drag to circular rotation
                let sensitivity: CGFloat = 0.01
                let translation = value.translation
                let deltaOffset = -Double(translation.width * sensitivity)
                    
                withAnimation(.interactiveSpring(response: 0.3, dampingFraction: 0.7)) {
                    circularOffset = deltaOffset
                    
                    // Snap to nearest tab when close enough
                    let snapThreshold = 0.3
                    let nearestTabOffset = round(circularOffset)
                    if abs(circularOffset - nearestTabOffset) < snapThreshold {
                        let newIndex = currentTabIndex + Int(nearestTabOffset)
                        if newIndex >= 0 && newIndex < tabs.count {
                            switchToTab(newIndex)
                            circularOffset = 0
                        }
                    }
                }
            }
            .onEnded { _ in
                // Snap to nearest tab
                withAnimation(.spring(response: animationSpeed, dampingFraction: 0.8)) {
                    let nearestTabOffset = round(circularOffset)
                    let newIndex = currentTabIndex + Int(nearestTabOffset)
                    
                    if newIndex >= 0 && newIndex < tabs.count {
                        switchToTab(newIndex)
                    }
                    circularOffset = 0
                }
            }
    }
    
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // Custom toolbar with circular tabs
                circularTabToolbar(geometry: geometry)
                    .frame(height: 60)
                
                // Web content: show only the active tab's web view to avoid system TabView UI
                if tabs.indices.contains(currentTabIndex) {
                    CEFWebView(urlString: tabs[currentTabIndex].url)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                } else {
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.clear)
            // Continuously sample dominant color from the current page
            .onReceive(colorSampleTimer) { _ in
                extractColorFromCurrentView()
            }
            // Keep active tab flags in sync (two-parameter closure form for macOS 14+)
            .onChange(of: currentTabIndex) { _, newIndex in
                updateActiveTab(newIndex)
            }
        }
    }
    
    private func circularTabToolbar(geometry: GeometryProxy) -> some View {
        let trafficLightSpace: CGFloat = 80 // Space for traffic light controls
        let plusButtonSpace: CGFloat = 50   // Space for plus button
        let containerWidth = geometry.size.width - trafficLightSpace - plusButtonSpace
        
        return HStack(spacing: 0) {
            // Traffic light space
            Spacer()
                .frame(width: trafficLightSpace)
            
            // Main tab container
            ZStack {
                // Background: Circular projected tabs (only visible half)
                circularTabsBackground(containerWidth: containerWidth)
                
                // Foreground: Liquid glass capsule with active tab name
                liquidGlassCapsule()
                    .frame(maxWidth: min(maxTabWidth, containerWidth * 0.6))
            }
            .frame(width: containerWidth)
            .gesture(trackpadScrollGesture)
            
            // Plus button
            addTabButton()
                .frame(width: plusButtonSpace)
        }
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(colorExtractor.dominantColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.white.opacity(0.2), lineWidth: 0.5)
                )
        )
    }
    
    private func circularTabsBackground(containerWidth: CGFloat) -> some View {
        ZStack {
            ForEach(tabs.indices, id: \.self) { index in
                let properties = tabProperties(for: index, containerWidth: containerWidth)
                
                if properties.isVisible {
                    Text(tabs[index].title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.primary.opacity(properties.opacity))
                        .frame(maxWidth: maxTabWidth)
                        .position(x: properties.x, y: 30) // vertically centered in 60pt toolbar
                        .scaleEffect(x: properties.scale, y: 1.0)
                        .opacity(properties.opacity)
                        .onTapGesture {
                            withAnimation(.spring(response: animationSpeed, dampingFraction: 0.8)) {
                                switchToTab(index)
                                circularOffset = 0
                            }
                        }
                }
            }
        }
    }
    
    private func liquidGlassCapsule() -> some View {
        let activeTabTitle = tabs.indices.contains(currentTabIndex) ? tabs[currentTabIndex].title : ""
        
        return HStack {
            if isEditingNavigation {
                TextField("Enter URL or search query", text: $navigationText)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        handleNavigation()
                        isEditingNavigation = false
                    }
                    .focused($isNavigationFocused)
            } else {
                Button(action: {
                    isEditingNavigation = true
                    isNavigationFocused = true
                }) {
                    HStack {
                        Image(systemName: "globe")
                            .foregroundColor(.secondary)
                        Text(activeTabTitle)
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "pencil")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .animation(.spring(response: animationSpeed, dampingFraction: 0.7), value: activeTabTitle)
    }
    
    private func addTabButton() -> some View {
        Button(action: addNewTab) {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.primary)
                .frame(width: 30, height: 30)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private func switchToTab(_ index: Int) {
        guard index != currentTabIndex && index < tabs.count else { return }
        
        withAnimation(.spring(response: animationSpeed, dampingFraction: 0.8)) {
            tabs[currentTabIndex].isActive = false
            currentTabIndex = index
            tabs[index].isActive = true
            navigationText = tabs[index].title
        }
        // color sampling continues via timer
    }
    
    private func addNewTab() {
        let newTab = TabData(title: "Yandex", url: "https://ya.ru")
        
        withAnimation(.spring(response: animationSpeed, dampingFraction: 0.7)) {
            tabs[currentTabIndex].isActive = false
            tabs.append(newTab)
            currentTabIndex = tabs.count - 1
            tabs[currentTabIndex].isActive = true
            navigationText = "Yandex"
            circularOffset = 0
            isEditingNavigation = true
            isNavigationFocused = true
        }
    }
    
    private func updateActiveTab(_ index: Int) {
        for i in tabs.indices {
            tabs[i].isActive = (i == index)
        }
        navigationText = tabs[index].title
    }
    
    private func handleNavigation() {
        let input = navigationText.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Smart navigation logic
        var finalURL: String
        if input.contains(".") && !input.contains(" ") {
            // Looks like a URL
            finalURL = input.hasPrefix("http") ? input : "https://\(input)"
        } else {
            // Treat as search query for Yandex
            let encodedQuery = input.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? input
            finalURL = "https://yandex.com/search/?text=\(encodedQuery)"
        }
        
        // Update current tab
        tabs[currentTabIndex].url = finalURL
        tabs[currentTabIndex].title = input
        
        // color sampling continues via timer
    }
    
    private func extractColorFromCurrentView() {
        // Find the current CEF view and extract color from it
        guard let window = NSApplication.shared.keyWindow,
              let contentView = window.contentView else { return }
        
        // Look for CEF views in the content hierarchy
        if let cefView = findCEFView(in: contentView) {
            colorExtractor.extractColorFromView(cefView)
        }
    }
    
    private func findCEFView(in view: NSView) -> NSView? {
        // Look for CEF container view
        if String(describing: type(of: view)).contains("CEF") {
            return view
        }
        
        for subview in view.subviews {
            if let found = findCEFView(in: subview) {
                return found
            }
        }
        
        return nil
    }
}

#Preview {
    ContentView()
}
