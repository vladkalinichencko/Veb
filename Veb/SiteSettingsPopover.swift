//
//  SiteSettingsPopover.swift
//  Veb
//
//  Created by Codex on 03.09.2025.
//

import SwiftUI

struct SiteSettingsPopover: View {
    // Wired controls
    let onZoomOut: () -> Void
    let onZoomIn: () -> Void
    let getZoomLevel: () -> Double

    // Placeholders / toggles backed by defaults where it makes sense
    @AppStorage("blockPopups") private var blockPopups: Bool = true
    @AppStorage("autoplayMedia") private var autoplayMedia: Bool = true // placeholder
    @AppStorage("forceDarkTheme") private var forceDarkTheme: Bool = false // placeholder
    @AppStorage("readerMode") private var readerMode: Bool = false // placeholder
    @AppStorage("useAdBlocker") private var useAdBlocker: Bool = false // placeholder

    @State private var zoomPercent: Int = 100

    private func updateZoomPercent() {
        let level = getZoomLevel()
        // Chromium zoomLevel is logarithmic: factor ~= 1.2^level
        let factor = pow(1.2, level)
        zoomPercent = max(25, min(500, Int(round(factor * 100))))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Zoom controls
            HStack {
                Text("Zoom").fontWeight(.semibold)
                Spacer()
                Button("-") { onZoomOut(); updateZoomPercent() }
                    .buttonStyle(.bordered)
                Text("\(zoomPercent)%").frame(minWidth: 50).foregroundStyle(.secondary)
                Button("+") { onZoomIn(); updateZoomPercent() }
                    .buttonStyle(.bordered)
            }

            Divider()

            Group {
                Toggle("Autoplay Media", isOn: $autoplayMedia)
                Toggle("Block Pop-ups", isOn: $blockPopups)
                Toggle("Use Ad Blocker", isOn: $useAdBlocker)
            }

            Divider()

            Group {
                Toggle("Microphone Access", isOn: .constant(false))
                Toggle("Camera Access", isOn: .constant(false))
                Toggle("Location Access", isOn: .constant(false))
                Toggle("Notifications", isOn: .constant(false))
            }

            Divider()

            Group {
                Toggle("Force Dark Theme", isOn: $forceDarkTheme)
                Toggle("Reader Mode", isOn: $readerMode)
            }

            Divider()

            Button("About This Site") {}
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(width: 280)
        .onAppear { updateZoomPercent() }
    }
}

#Preview {
    SiteSettingsPopover(
        onZoomOut: {},
        onZoomIn: {},
        getZoomLevel: { 0 }
    )
}

