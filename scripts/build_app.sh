#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="ClackBar"
APP_BUNDLE="$ROOT_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

mkdir -p "$ROOT_DIR/.cache/tmp" "$ROOT_DIR/.cache/clang-module-cache"
export TMPDIR="$ROOT_DIR/.cache/tmp"
export CLANG_MODULE_CACHE_PATH="$ROOT_DIR/.cache/clang-module-cache"

SWIFTPM_FLAGS=(
    --disable-sandbox
    --cache-path "$ROOT_DIR/.cache/swiftpm-cache"
    --config-path "$ROOT_DIR/.cache/swiftpm-config"
    --security-path "$ROOT_DIR/.cache/swiftpm-security"
)

if [[ ! -f "Sources/ClackBar/Resources/SoundPacks/catalog.json" ]]; then
    echo "==> Generating switch sound packs..."
    python3 scripts/fetch_soundpacks.py
fi

echo "==> Building ${APP_NAME} (Release)..."
swift build -c release "${SWIFTPM_FLAGS[@]}"

BIN_PATH="$(swift build -c release "${SWIFTPM_FLAGS[@]}" --show-bin-path)/${APP_NAME}"

echo "==> Assembling ${APP_NAME}.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/${APP_NAME}"
chmod +x "$MACOS_DIR/${APP_NAME}"

# Copy SoundPacks directly into Contents/Resources/SoundPacks for fast lookup
cp -R "Sources/ClackBar/Resources/SoundPacks" "$RESOURCES_DIR/SoundPacks"

if [[ -f "THIRD_PARTY_NOTICES.md" ]]; then
    cp "THIRD_PARTY_NOTICES.md" "$RESOURCES_DIR/THIRD_PARTY_NOTICES.md"
fi

# Generate mechanical keycap AppIcon.icns
ICONSET_DIR="$ROOT_DIR/.cache/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"
if swift -module-cache-path "$CLANG_MODULE_CACHE_PATH" scripts/generate_icon.swift "$ICONSET_DIR"; then
    if /usr/bin/iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns" 2>/dev/null || \
       /usr/bin/sips -s format icns "$ICONSET_DIR/icon_512x512@2x.png" --out "$RESOURCES_DIR/AppIcon.icns" >/dev/null 2>&1; then
        echo "==> Generated AppIcon.icns"
    fi
fi

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>ClackBar</string>
    <key>CFBundleExecutable</key>
    <string>ClackBar</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.logan.clackbar</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>ClackBar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>ClackBar uses system events to play mechanical keyboard switch sounds when you type.</string>
</dict>
</plist>
PLIST

echo "==> Applying ad-hoc code signature..."
/usr/bin/codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Running headless audio & manifest self-test..."
"$MACOS_DIR/${APP_NAME}" --self-test

echo "==> Built successfully: $APP_BUNDLE"
