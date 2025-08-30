//
//  VebApp.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import WebKit
import CoreFoundation

@main
struct VebApp: App {
    // Inject the App Delegate into the SwiftUI App lifecycle
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        // Suppress native title completely and use full-size content view
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultAppStorage(UserDefaults.standard)
        .commandsRemoved()
        
        WindowGroup("Settings") {
            SettingsView()
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 500, height: 400)
        
        .commands {
            CommandMenu("Tools") {
                Button("Reset chatgpt.com data") {
                    let store = WKWebsiteDataStore.default()
                    let types = WKWebsiteDataStore.allWebsiteDataTypes()
                    store.fetchDataRecords(ofTypes: types) { records in
                        let targets = records.filter { $0.displayName.contains("chatgpt.com") }
                        guard !targets.isEmpty else { return }
                        store.removeData(ofTypes: types, for: targets) {
                            print("Removed data for chatgpt.com")
                        }
                    }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift, .option])
            }
            
            CommandMenu("View") {
                SettingsLink()
            }
        }
    }
}
