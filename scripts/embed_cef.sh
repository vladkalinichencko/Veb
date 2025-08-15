#!/bin/bash
set -euo pipefail

# This script embeds the Chromium Embedded Framework (CEF) into the built app bundle.

APP_BUILT_PATH="$1"
CONFIGURATION="$2"

if [ -z "${APP_BUILT_PATH:-}" ] || [ -z "${CONFIGURATION:-}" ]; then
  echo "Usage: $0 <app_bundle_path> <configuration>" >&2
  exit 1
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CEF_ROOT="$ROOT/ThirdParty/cef"
CEF_SRC_DIR="$CEF_ROOT/Release"

# Require Release CEF to be present
if [ ! -d "$CEF_SRC_DIR/Chromium Embedded Framework.framework" ]; then
  echo "ERROR: CEF Release framework not found at $CEF_SRC_DIR" >&2
  echo "Run scripts/fetch_cef.sh first to download CEF binaries" >&2
  exit 1
fi

FRAMEWORK_SRC_PATH="$CEF_SRC_DIR/Chromium Embedded Framework.framework"
FRAMEWORK_DST_PATH="$APP_BUILT_PATH/Contents/Frameworks/Chromium Embedded Framework.framework"

# Clean and Copy Framework
rm -rf "$FRAMEWORK_DST_PATH"
mkdir -p "$(dirname "$FRAMEWORK_DST_PATH")"
rsync -a --delete "$FRAMEWORK_SRC_PATH/" "$FRAMEWORK_DST_PATH/"

# --- 2. Deepen the Framework Structure ---
BIN_NAME="Chromium Embedded Framework"
if [ -f "$FRAMEWORK_DST_PATH/$BIN_NAME" ]; then
    mkdir -p "$FRAMEWORK_DST_PATH/Versions/A"
    mv "$FRAMEWORK_DST_PATH/$BIN_NAME" "$FRAMEWORK_DST_PATH/Versions/A/"
    # The Info.plist is already inside the Resources directory.
    # We just need to move the entire Resources directory into place.
    if [ -d "$FRAMEWORK_DST_PATH/Resources" ]; then
        mv "$FRAMEWORK_DST_PATH/Resources" "$FRAMEWORK_DST_PATH/Versions/A/"
    fi
    # Move the Libraries directory into the versioned folder as well.
    if [ -d "$FRAMEWORK_DST_PATH/Libraries" ]; then
        mv "$FRAMEWORK_DST_PATH/Libraries" "$FRAMEWORK_DST_PATH/Versions/A/"
    fi
    (cd "$FRAMEWORK_DST_PATH" && ln -sfn "A" "Versions/Current")
    (cd "$FRAMEWORK_DST_PATH/Versions/A" && ln -sfn "Resources" "PrivateHeaders")
    (cd "$FRAMEWORK_DST_PATH/Versions/A" && ln -sfn "Resources" "Headers")
    (cd "$FRAMEWORK_DST_PATH" && ln -sfn "Versions/Current/Chromium Embedded Framework" "Chromium Embedded Framework")
    (cd "$FRAMEWORK_DST_PATH" && ln -sfn "Versions/Current/Libraries" "Libraries")
    (cd "$FRAMEWORK_DST_PATH" && ln -sfn "Versions/Current/Resources" "Resources")
    echo "   Framework deepened successfully."
else
    echo "   WARNING: Main binary '$BIN_NAME' not found, skipping deepening. Codesigning may fail." >&2
fi

# Remove the extraneous CEF symlink from the root of the framework
rm -f "$FRAMEWORK_DST_PATH/CEF"

# --- 3. Fixup Locale Files ---
LOCALE_SRC_PATH="$FRAMEWORK_DST_PATH/Versions/A/Resources/en.lproj/locale.pak"
LOCALE_DST_DIR="$FRAMEWORK_DST_PATH/Versions/A/Resources/locales"
LOCALE_DST_PATH="$LOCALE_DST_DIR/en-US.pak"
if [ -f "$LOCALE_SRC_PATH" ]; then
    mkdir -p "$LOCALE_DST_DIR"
    cp "$LOCALE_SRC_PATH" "$LOCALE_DST_PATH"
    echo "   Copied en.lproj/locale.pak to locales/en-US.pak"
else
    echo "   WARNING: Could not find locale.pak at $LOCALE_SRC_PATH"
fi

# --- 4. Synthesize a valid Info.plist for the framework ---
cat > "$FRAMEWORK_DST_PATH/Versions/A/Resources/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleIdentifier</key>
    <string>org.chromium.ContentShell.framework</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
    <string>Chromium Embedded Framework</string>
  <key>CFBundlePackageType</key>
    <string>FMWK</string>
  <key>CFBundleShortVersionString</key>
    <string>1.0</string>
  <key>CFBundleVersion</key>
    <string>1</string>
</dict>
</plist>
EOF


# --- 5. Synthesize and sign helper apps ---
APP_NAME="$(basename "$APP_BUILT_PATH" .app)"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_BUILT_PATH/Contents/Info.plist")"
APP_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_BUILT_PATH/Contents/Info.plist")"
APP_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_BUILT_PATH/Contents/Info.plist")"
MAIN_EXE_PATH="$APP_BUILT_PATH/Contents/MacOS/$APP_NAME"

if [ ! -x "$MAIN_EXE_PATH" ]; then
  echo "   ERROR: Main executable not found at '$MAIN_EXE_PATH'. Cannot create helpers." >&2
  exit 1
fi

SIGNING_IDENTITY="-" # Ad-hoc signing for local builds

make_helper() {
    local variant_name="$1"
    local id_suffix="$2"
    local helper_name="$APP_NAME Helper$variant_name"
    local helper_app_path="$APP_BUILT_PATH/Contents/Frameworks/$helper_name.app"
    local helper_macos_dir="$helper_app_path/Contents/MacOS"
    local helper_exe_path="$helper_macos_dir/$helper_name"

    rm -rf "$helper_app_path"
    mkdir -p "$helper_macos_dir"
    # Create the helper executable by copying the main app executable.
    # This is the standard, most reliable way to create CEF helpers.
    cp -f "$MAIN_EXE_PATH" "$helper_exe_path"

    # Ensure helpers have a Frameworks symlink so dyld can resolve
    # @executable_path/../Frameworks/... to the host app's Frameworks directory.
    # Path: helper.app/Contents/Frameworks -> ../../../Frameworks (main app's Frameworks)
    mkdir -p "$helper_app_path/Contents"
    (cd "$helper_app_path/Contents" && ln -sfn "../../../Frameworks" "Frameworks")

    cat >"$helper_app_path/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>$helper_name</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID.$id_suffix</string>
  <key>CFBundleName</key><string>$helper_name</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$APP_VER</string>
  <key>CFBundleVersion</key><string>$APP_BUILD</string>
  <key>LSUIElement</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
EOF

    echo "   Signing helper: $helper_name"
    codesign --force --sign "$SIGNING_IDENTITY" --timestamp=none --deep "$helper_app_path"
  }

  make_helper "" "helper"
  make_helper " (GPU)" "helper.gpu"
  make_helper " (Renderer)" "helper.renderer"
  make_helper " (Network)" "helper.network"
  make_helper " (Utility)" "helper.utility"


# --- 6. Final Codesign of Main Framework ---
# This must be done *after* helpers are created and signed.
install_name_tool -id "@rpath/Chromium Embedded Framework.framework/Chromium Embedded Framework" "$FRAMEWORK_DST_PATH/Versions/A/Chromium Embedded Framework"
codesign --force --sign "$SIGNING_IDENTITY" --timestamp=none --deep "$FRAMEWORK_DST_PATH"



