#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Board"
BUNDLE_ID="com.board.quota"
APP_VERSION="${BOARD_VERSION:-0.3.3}"
BUILD_NUMBER="${BOARD_BUILD_NUMBER:-$(date -u +%Y%m%d%H%M%S)}"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"

DO_INSTALL=0
DO_RELEASE=0
SIGN_IDENTITY="${BOARD_SIGN_IDENTITY:-}"

usage() {
  cat <<EOF
Usage: ./scripts/build-app.sh [options]

Options:
  --install          Build and install to /Applications/$APP_NAME.app, then launch
  --release, --zip   Also package dist/$APP_NAME-v<version>-<arch>.zip for GitHub Releases
  --version <ver>    Override app version (default: $APP_VERSION)
  --sign <identity>  Code signing identity (or set BOARD_SIGN_IDENTITY; '-' for ad-hoc)
  -h, --help         Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install)
      DO_INSTALL=1
      shift
      ;;
    --release|--zip)
      DO_RELEASE=1
      shift
      ;;
    --version)
      if [[ $# -lt 2 ]]; then
        echo "Error: --version requires a value" >&2
        exit 1
      fi
      APP_VERSION="$2"
      shift 2
      ;;
    --sign)
      if [[ $# -lt 2 ]]; then
        echo "Error: --sign requires a value" >&2
        exit 1
      fi
      SIGN_IDENTITY="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

echo "==> Building $APP_NAME v$APP_VERSION (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: compiled binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

echo "==> Copying bundled resources..."
cp -R "$ROOT_DIR/Sources/Board/Resources/." "$APP_BUNDLE/Contents/Resources/"

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$APP_VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "==> Compiling the macOS AppIcon asset catalog..."
ICON_PLIST="$DIST_DIR/AppIcon-Info.plist"
xcrun actool "$ROOT_DIR/Assets.xcassets" \
  --compile "$APP_BUNDLE/Contents/Resources" \
  --platform macosx --target-device mac --minimum-deployment-target 15.0 \
  --app-icon AppIcon --output-partial-info-plist "$ICON_PLIST" \
  --warnings --errors
/usr/libexec/PlistBuddy -c "Merge '$ICON_PLIST'" "$APP_BUNDLE/Contents/Info.plist"

resolve_sign_identity() {
  if [[ -n "$SIGN_IDENTITY" ]]; then
    echo "$SIGN_IDENTITY"
    return
  fi

  local identities
  identities="$(security find-identity -v -p codesigning 2>/dev/null || true)"

  local dev_id
  dev_id="$(printf '%s\n' "$identities" | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -n 1)"
  if [[ -n "$dev_id" ]]; then
    echo "$dev_id"
    return
  fi

  if [[ "$DO_RELEASE" -eq 0 ]]; then
    local apple_dev
    apple_dev="$(printf '%s\n' "$identities" | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1)"
    if [[ -n "$apple_dev" ]]; then
      echo "$apple_dev"
      return
    fi
  fi

  echo "-"
}

RESOLVED_SIGN_IDENTITY="$(resolve_sign_identity)"
if [[ "$RESOLVED_SIGN_IDENTITY" == "-" ]]; then
  echo "==> Ad-hoc signing $APP_BUNDLE..."
  codesign --force --deep --sign - "$APP_BUNDLE"
else
  echo "==> Signing $APP_BUNDLE with: $RESOLVED_SIGN_IDENTITY"
  codesign --force --deep --options runtime --sign "$RESOLVED_SIGN_IDENTITY" "$APP_BUNDLE"
fi
codesign --verify --deep --strict "$APP_BUNDLE"

if [[ "$DO_RELEASE" -eq 1 ]]; then
  ARCH="$(uname -m)"
  ZIP_PATH="$DIST_DIR/$APP_NAME-v$APP_VERSION-$ARCH.zip"
  echo "==> Creating release archive $ZIP_PATH..."
  rm -f "$ZIP_PATH"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
  echo "==> Release archive ready: $ZIP_PATH"
  shasum -a 256 "$ZIP_PATH"
fi

if [[ "$DO_INSTALL" -eq 1 ]]; then
  echo "==> Installing to /Applications/$APP_NAME.app..."
  DEST="/Applications/$APP_NAME.app"
  STAGE="$(mktemp -d "/Applications/.$APP_NAME.XXXXXXXX")"
  NEW="$STAGE/new.app"
  OLD="$STAGE/previous.app"
  trap 'rm -rf "$NEW"; rmdir "$STAGE" 2>/dev/null || true' EXIT
  ditto "$APP_BUNDLE" "$NEW"
  codesign --verify --deep --strict "$NEW"
  if [[ -e "$DEST" ]]; then
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$DEST/Contents/Info.plist")" == "$BUNDLE_ID" ]] || {
      echo "Another application occupies $DEST" >&2
      exit 1
    }
    pkill -TERM -f "^$DEST/Contents/MacOS/$APP_NAME( |$)" || true
    for _ in {1..25}; do
      pgrep -f "^$DEST/Contents/MacOS/$APP_NAME( |$)" >/dev/null || break
      sleep 0.2
    done
    if pgrep -f "^$DEST/Contents/MacOS/$APP_NAME( |$)" >/dev/null; then
      echo "Board is still running. Installation cancelled." >&2
      exit 1
    fi
    mv "$DEST" "$OLD"
  fi
  if ! mv "$NEW" "$DEST" || ! open "$DEST"; then
    if [[ -d "$OLD" ]]; then
      [[ ! -e "$DEST" ]] || mv "$DEST" "$NEW"
      mv "$OLD" "$DEST"
      open "$DEST"
    fi
    echo "Installation failed" >&2
    exit 1
  fi
  rm -rf "$OLD"
  echo "==> Installed and launched /Applications/$APP_NAME.app"
elif [[ "$DO_RELEASE" -eq 0 ]]; then
  echo "==> Done: $APP_BUNDLE"
  echo "Run with: open \"$APP_BUNDLE\""
  echo "Install directly: ./scripts/build-app.sh --install"
  echo "Build release zip: ./scripts/build-app.sh --release"
fi
