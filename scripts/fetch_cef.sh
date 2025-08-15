#!/bin/bash
set -euo pipefail
# Fetch the latest stable CEF binary for macOS arm64
WORKDIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$WORKDIR/.." && pwd)"
DEST="$ROOT/ThirdParty/cef"
TMP="$(mktemp -d)"
BASE_URL="https://cef-builds.spotifycdn.com"
mkdir -p "$DEST"
trap "rm -rf '$TMP'" EXIT
# Require Python 3 for parsing CEF index
if ! command -v python3 >/dev/null 2>&1; then
  echo "ERROR: python3 is required. Install with: brew install python3" >&2
  exit 1
fi
# Get the latest stable macOS arm64 CEF build
ARCHIVE_NAME=$(python3 - << 'PY'
import json, sys, urllib.request
u = 'https://cef-builds.spotifycdn.com/index.json'
with urllib.request.urlopen(u) as r:
    j = json.load(r)
# Target macOS arm64 specifically  
plat = j.get('macosarm64')
if not plat:
    sys.exit('macosarm64 platform not found in CEF index')
for v in plat['versions']:
    if v.get('channel') != 'stable':
        continue
    for f in v['files']:
        n = f.get('name','')
        if n.endswith('macosarm64.tar.bz2') and 'minimal' not in n and 'symbols' not in n and 'client' not in n:
            print(n)
            sys.exit(0)
sys.exit('No suitable macOS arm64 build found')
PY
)
ARCHIVE_URL="$BASE_URL/$ARCHIVE_NAME"
ARCHIVE_PATH="$TMP/$ARCHIVE_NAME"
NAME_NO_EXT="${ARCHIVE_NAME%.tar.bz2}"
# Download and extract CEF
curl -fL "$ARCHIVE_URL" -o "$ARCHIVE_PATH"
tar -C "$TMP" -xjf "$ARCHIVE_PATH"
rsync -a --delete "$TMP/$NAME_NO_EXT/" "$DEST/"
# Note: libcef_dll_wrapper.a will be built by build_cef_wrapper.sh
