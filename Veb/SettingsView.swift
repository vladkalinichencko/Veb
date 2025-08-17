//
//  SettingsView.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI

struct SettingsView: View {
    @AppStorage("enableAdBlocker") private var enableAdBlocker = true
    @AppStorage("enableDarkMode") private var enableDarkMode = false
    @AppStorage("tabAnimationSpeed") private var tabAnimationSpeed = 0.3
    
    var body: some View {
        Form {
            Section("Browsing") {
                Toggle("Ad Blocker", isOn: $enableAdBlocker)
                Toggle("Automatic Dark Mode", isOn: $enableDarkMode)
            }
            
            Section("Interface") {
                HStack {
                    Text("Animation Speed")
                    Spacer()
                    Slider(value: $tabAnimationSpeed, in: 0.1...1.0, step: 0.1)
                        .frame(width: 100)
                    Text("\(String(format: "%.1f", tabAnimationSpeed))s")
                        .foregroundColor(.secondary)
                        .frame(width: 35)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 350, height: 200)
    }
}

#Preview {
    SettingsView()
}
