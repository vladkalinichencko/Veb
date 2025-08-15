# Veb - macOS CEF Browser

A SwiftUI application that embeds the Chromium Embedded Framework (CEF) to create a modern web browser on macOS.

## Features

- **Modern SwiftUI Interface**: Clean, native macOS interface built with SwiftUI
- **Full Chromium Engine**: Complete web browsing capabilities using CEF
- **Multi-Process Architecture**: Secure and stable with CEF's process isolation
- **macOS Integration**: Proper macOS app bundle structure with code signing
- **Arm64 Optimized**: Built specifically for Apple Silicon Macs

## Requirements

- macOS 15.0+ (Sequoia)
- Xcode 16.0+ (Beta)
- Apple Silicon Mac (arm64)
- Internet connection (for downloading CEF binaries)

## Quick Start

1. **Clone the repository:**
   ```bash
   git clone <repository-url>
   cd Veb
   ```

2. **Download and build CEF:**
   ```bash
   ./scripts/fetch_cef.sh
   ./scripts/build_cef_wrapper.sh
   ```

3. **Open in Xcode and build:**
   ```bash
   open Veb.xcodeproj
   ```
   
   Or build from command line:
   ```bash
   xcodebuild -project Veb.xcodeproj -scheme Veb -configuration Debug build
   ```

## Architecture

### Core Components

- **VebApp.swift**: SwiftUI app entry point with AppDelegate
- **AppDelegate.swift**: Manages CEF lifecycle and message loop
- **ContentView.swift**: Main SwiftUI interface
- **CEFView.swift**: SwiftUI wrapper for CEF browser view
- **CEFHostView.mm**: Objective-C++ bridge to CEF framework

### Build Scripts

- **`scripts/fetch_cef.sh`**: Downloads the latest stable CEF build for macOS arm64
- **`scripts/build_cef_wrapper.sh`**: Compiles the CEF C++ wrapper library
- **`scripts/embed_cef.sh`**: Embeds CEF framework and creates helper apps

### CEF Integration

The app uses CEF's multi-process architecture:

- **Main Process**: SwiftUI app with embedded browser view
- **Helper Processes**: Separate processes for rendering, GPU, network, and utility tasks
- **External Message Pump**: Integrates CEF's event loop with macOS/SwiftUI

## Development

### Project Structure

```
Veb/
├── Veb/                    # Source code
│   ├── CEF/               # CEF integration layer
│   ├── VebApp.swift       # App entry point
│   ├── AppDelegate.swift  # CEF lifecycle management
│   └── ContentView.swift  # Main UI
├── scripts/               # Build automation
├── Veb.xcodeproj/        # Xcode project
└── README.md             # This file
```

### Build Process

1. **Fetch CEF**: Downloads CEF binaries from official CDN
2. **Build Wrapper**: Compiles CEF C++ wrapper library
3. **Xcode Build**: 
   - Compiles Swift/Objective-C++ code
   - Embeds CEF framework into app bundle
   - Creates and signs helper applications
   - Sets up proper bundle structure

### Key Implementation Details

- **Subprocess Detection**: Uses `__attribute__((constructor))` to detect CEF helper processes
- **Framework Loading**: Uses `CefScopedLibraryLoader` for dynamic loading
- **Message Loop**: External message pump with `NSTimer` for CEF event processing
- **Bundle Structure**: Proper macOS framework layout with versioning and symlinks

## Troubleshooting

### Common Issues

1. **Build Errors**: Ensure you've run the setup scripts first
2. **Blank Window**: Check that CEF resources are properly embedded
3. **Helper Crashes**: Verify code signing and framework paths
4. **SSL Errors**: Normal for development builds without proper certificates

### Debug Logs

The app outputs detailed CEF logs to help diagnose issues:
- Network errors (SSL handshakes) are normal
- Process entitlement warnings are expected in development
- Helper process creation/termination is logged

### Clean Build

To start fresh:
```bash
# Clean Xcode build
xcodebuild clean

# Remove downloaded CEF
rm -rf ThirdParty/cef/

# Re-run setup
./scripts/fetch_cef.sh
./scripts/build_cef_wrapper.sh
```

## Technical Notes

### CEF Version
- Uses latest stable macOS arm64 builds from [cef-builds.spotifycdn.com](https://cef-builds.spotifycdn.com)
- Automatically selects compatible version for macOS arm64

### Code Signing
- Uses ad-hoc signing (`-`) for development
- All helper apps are properly signed and structured
- Framework includes proper `Info.plist` and bundle structure

### Performance
- External message pump prevents UI blocking
- Multi-process architecture ensures stability
- Optimized for Apple Silicon performance

## License

[Add your license here]

## Contributing

[Add contribution guidelines here]
