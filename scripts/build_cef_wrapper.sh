#!/bin/bash
set -euo pipefail

# This script builds the CEF C++ wrapper library (libcef_dll_wrapper.a)

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CEF_ROOT="$ROOT/ThirdParty/cef"
BUILD_DIR="$CEF_ROOT/_wrapper_build"
INSTALL_DIR="$CEF_ROOT"

# Clean and prepare build directory
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

# Download CMake if not available
if command -v cmake >/dev/null 2>&1; then
  CMAKE_BIN="cmake"
else
  TMPDL="$(mktemp -d)"
  URL="https://github.com/Kitware/CMake/releases/download/v3.29.6/cmake-3.29.6-macos-universal.tar.gz"
  curl -fsSL "$URL" -o "$TMPDL/cmake.tar.gz"
  tar -xzf "$TMPDL/cmake.tar.gz" -C "$TMPDL"
  CMAKE_BIN="$TMPDL/cmake-3.29.6-macos-universal/CMake.app/Contents/bin/cmake"
  if [ ! -x "$CMAKE_BIN" ]; then
    echo "ERROR: Failed to find CMake executable in downloaded archive." >&2
    exit 1
  fi
fi

# Generate build files and compile
"$CMAKE_BIN" -G "Unix Makefiles" \
    -DPROJECT_ARCH=arm64 \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_BUILD_TYPE=Release \
    "$CEF_ROOT"

"$CMAKE_BIN" --build . --target libcef_dll_wrapper --config Release -j$(sysctl -n hw.ncpu)

# Find and install the library
LIB_PATH=$(find "$BUILD_DIR" -name "libcef_dll_wrapper.a" -print -quit)

if [ -n "$LIB_PATH" ] && [ -f "$LIB_PATH" ]; then
  cp -f "$LIB_PATH" "$INSTALL_DIR/libcef_dll_wrapper.a"
else
  echo "ERROR: Could not find 'libcef_dll_wrapper.a' after compilation." >&2
  exit 1
fi
