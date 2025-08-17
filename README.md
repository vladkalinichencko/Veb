# Veb

Veb is a web-browser for macOS. Built on Chromium, it is performant and prioritized website's responsiveness. Built primarily with SwiftUI, it has a beautiful minimal responsive UI. Veb has the absolute minimum of settings, sidebars, split-screens, tab bars, status bars, default windows, etc. Instead, Veb has a very responsive and fluid UI, a very convenient multi-window and PiP management, and a system-wide search field.

## Architecture

```mermaid
graph TB
    subgraph UI
        UI_Entry["App Entry (Swift/SwiftUI)"]
        UI_NSView["NSView Bridge"]
        UI_Menu["Context Menu Controller"]
    end

    subgraph Interface
        IF_Protocol["Engine Interface (protocol)"]
        IF_Callbacks["Engine Events"]
    end

    subgraph Engine
        ENG_Init["Engine Init"]
        ENG_Browser["Engine Core"]
        ENG_Procs["Helper Processes"]
    end

    subgraph Pump
        PUMP_Display["Display‑synced pump"]
        PUMP_DoWork["Engine tick"]
    end

    UI_Entry --> UI_NSView --> IF_Protocol --> IF_Callbacks --> ENG_Browser
    UI_Menu --> IF_Protocol
    ENG_Init --> ENG_Browser --> ENG_Procs
    PUMP_Display --> PUMP_DoWork --> ENG_Browser
```

## Key implementation points

- Display‑synced external pump: the UI and engine advance in the same cadence (high‑refresh where available).
- Bootstrap without priority inversions: we shape main‑thread QoS during engine bring‑up, then restore.
- Early, explicit subprocess bootstrapping: helpers know exactly where their bits and resources live.
- Deterministic storage layout: one predictable cache/profile location per bundle, no surprises.
- Guarded navigation surface: only web content; internal engine schemes never surface.
- A hard UI/engine seam: the engine emits events; the UI composes experiences.
- Native context menus: AppKit menus with precise placement by bridging coordinate spaces.

## Tasks

### Foundations
- [x] Integrate basic Chromium (CEF) engine
- [x] Correct external message pump initialization (display link → CefDoMessageLoopWork)
- [x] Identify next engine performance improvements
- [x] Handle Keychain prompt for "Chromium Safe Storage"
- [x] Add app icon
- [x] Implement Inspect Element (DevTools)
- [x] Remove runtime warnings in UI layer and context menu
- [x] Resolve helper process rendezvous crash path
- [x] Implement native context menu
- [x] Separate engine vs UI codebase cleanly
- [ ] Complete architecture docs (component, sequence, state diagrams with progress coloring)
- [ ] Content-type context menus (text selection, images, videos)

### UI – Tabs & Navigation
- [ ] Safari-like top tab bar (single liquid-glass element)
- [ ] Tab overview with history traces and tab groups
- [ ] Center-active tab scrolling; two-finger gestures for back/forward/tab switching
- [ ] Distinguish unloaded/hibernated tabs (e.g., YouTube) with clear affordances
- [ ] Back/forward navigation animations synced with history transitions
- [ ] Per-tab local history model with pre-render/snapshot for seamless back/forward
- [ ] Restore scroll position across history entries; unify engine state and UI hints
- [ ] Keyboard back/forward hooks integrated with animations
- [ ] Edge-swipe navigation gesture integration
- [ ] Liquid glass design with rounded windows (macOS 26)
- [ ] Custom toolbar replacing title bar with dynamic coloring
- [ ] Smart navigation bar (Yandex search vs direct URL)
- [ ] Carousel-style tab system with center-active layout
- [ ] 3D tab animations with opacity transitions

### Multi-window & Gestures
- [ ] Unified tab view across all windows; quick search and switcher
- [ ] Multi-window system with fluid two-finger interactions
- [ ] Drag tab between windows with visual affordance (+ target)
- [ ] Quick temporary windows (small, on-top, close on ESC)

### Interop & Data
- [ ] Export tabs as list/Markdown; drag-out as text/links
- [ ] Global system-wide search field (shortcut) with favorites overlay
- [ ] Copy page info to AI provider; optional custom chat UI parsed from site
- [ ] Bookmark previews (persisted), rules for titles, nested folders

### Browsing Features
- [ ] Custom video and audio playback controls
- [ ] Settings window with configurable browsing options
- [ ] Automatic PWA creation; add-to-Dock
- [ ] Downloads manager
- [ ] Picture-in-Picture
- [ ] Reading mode
- [ ] History UI
- [ ] Minimal settings; custom cookie/permission views
- [ ] Automatic dark mode
- [ ] Ad blocker
- [ ] Safari AutoFill (Keychain)
- [ ] Printing pipeline tuned for AppKit behavior
- [ ] Remove Google-specific Chrome surfaces; custom error/settings/empty pages
- [ ] Custom loading pipeline and animation; responsiveness tracking
- [ ] Error screens with network diagnostics (speed, connectivity, reason)

### Performance Modes
- [ ] Energy Saving: throttling/lazy ops
- [ ] Power Mode: hot-cache active tabs and UI-first QoS; persist scroll positions

### Release
- [ ] Entitlements and sandboxing (network, keychain, file, printing)
- [ ] Production guardrails: activation/licensing keys, build flavors, diagnostics gating
- [ ] Distribution: codesign, notarization, update channel

### Ports (iOS/iPad)
- [ ] Introduce WebKit backend conforming to `BrowserControlling`
- [ ] UI tweaks; remove multi-window for iPhone; adapt gestures
- [ ] Feature parity plan (what's macOS-only vs shared)
