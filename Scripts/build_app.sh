#!/usr/bin/env bash
#
# build_app.sh — Builds SereinBar and packages it as a menu bar .app bundle.
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="SereinBar"
BUNDLE_ID="com.serein.bar"
VERSION="${SEREIN_VERSION:-}"
OPEN=false
while (( $# )); do
    case "$1" in
        --open|-o) OPEN=true ;;
        --version)
            [[ -n "${2:-}" ]] || { echo "Missing version" >&2; exit 1; }
            VERSION="$2"
            shift ;;
        *) echo "Unknown argument: $1" >&2; exit 1 ;;
    esac
    shift
done

version_pattern='^([0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*)?)(\(([A-Za-z0-9._-]+)\))?$'
BUILD_NUMBER="${SEREIN_BUILD_NUMBER:-}"
if [[ -z "$VERSION" ]]; then
    RAW_TAG="$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)"
    if [[ "$RAW_TAG" =~ $version_pattern ]]; then
        VERSION="${BASH_REMATCH[1]}"
        [[ -n "$BUILD_NUMBER" ]] || BUILD_NUMBER="${BASH_REMATCH[5]:-$VERSION}"
    else
        VERSION="0.1.0"
        [[ -n "$BUILD_NUMBER" ]] || BUILD_NUMBER="$VERSION"
    fi
else
    VERSION="${VERSION#v}"
    if [[ "$VERSION" =~ $version_pattern ]]; then
        VERSION="${BASH_REMATCH[1]}"
        [[ -n "$BUILD_NUMBER" ]] || BUILD_NUMBER="${BASH_REMATCH[5]:-$VERSION}"
    else
        echo "Invalid version: $VERSION" >&2
        exit 1
    fi
fi
BUILD_DIR="$ROOT/build"
# File providers can restore FinderInfo in Documents while codesign is running.
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/SereinBar.XXXXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
APP_DIR="$STAGING_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Building ${APP_NAME} (release)…"
swift build -c release --product "$APP_NAME"

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="${BIN_DIR}/${APP_NAME}"
if [[ ! -x "$BIN_PATH" ]]; then
    echo "error: release binary not found at ${BIN_PATH}" >&2
    exit 1
fi

echo "==> Assembling ${APP_DIR}…"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi

# Bundle the runtime serein-bar plugin files so the app can auto-import them
# from Settings without relying on the source checkout.
PLUGIN_SRC="$ROOT/Plugins/serein-bar"
PLUGIN_RES="${RESOURCES_DIR}/serein-bar"
if [[ ! -f "$PLUGIN_SRC/plugin.json" || ! -f "$PLUGIN_SRC/hooks.json" || \
      ! -f "$PLUGIN_SRC/assets/logo.svg" || ! -f "$PLUGIN_SRC/scripts/report_status.py" ]]; then
    echo "error: runtime plugin files missing under ${PLUGIN_SRC}" >&2
    exit 1
fi
mkdir -p "${PLUGIN_RES}/assets" "${PLUGIN_RES}/scripts"
cp "$PLUGIN_SRC/plugin.json" "${PLUGIN_RES}/plugin.json"
cp "$PLUGIN_SRC/hooks.json" "${PLUGIN_RES}/hooks.json"
cp "$PLUGIN_SRC/assets/logo.svg" "${PLUGIN_RES}/assets/logo.svg"
cp "$PLUGIN_SRC/scripts/report_status.py" "${PLUGIN_RES}/scripts/report_status.py"
chmod +x "${PLUGIN_RES}/scripts/report_status.py"

cat > "${CONTENTS_DIR}/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>SereinBar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

printf 'APPL????' > "${CONTENTS_DIR}/PkgInfo"

echo "==> Code signing (ad-hoc)…"
xattr -cr "$APP_DIR"
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

mkdir -p "$BUILD_DIR"
DEST="$BUILD_DIR/${APP_NAME}.app"
rm -rf "$DEST"
ditto --noextattr "$APP_DIR" "$DEST"
xattr -d com.apple.FinderInfo "$DEST" 2>/dev/null || true
codesign --verify --deep --strict "$DEST"

echo ""
echo "✅ Built ${DEST}"
echo ""
echo "Launch with:"
echo "  open build/${APP_NAME}.app"
echo ""

if [[ "$OPEN" == true ]]; then
    open "$DEST"
fi
