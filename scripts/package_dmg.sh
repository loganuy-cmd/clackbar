#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="ClackBar"
VERSION="${1:-1.0.0}"
DIST_DIR="$ROOT_DIR/dist"
STAGE_DIR="$DIST_DIR/dmg-staging"
DIST_APP="$STAGE_DIR/${APP_NAME}.app"
CONTENTS_DIR="$DIST_APP/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
DMG_PATH="$DIST_DIR/${APP_NAME}.dmg"
ZIP_PATH="$DIST_DIR/${APP_NAME}-macOS.zip"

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

echo "==> Compiling Universal macOS binary (arm64 + x86_64)..."
if swift build -c release --arch arm64 --arch x86_64 "${SWIFTPM_FLAGS[@]}"; then
    BIN_PATH="$(swift build -c release --arch arm64 --arch x86_64 "${SWIFTPM_FLAGS[@]}" --show-bin-path)/${APP_NAME}"
else
    echo "==> Falling back to arm64 release build..."
    swift build -c release "${SWIFTPM_FLAGS[@]}"
    BIN_PATH="$(swift build -c release "${SWIFTPM_FLAGS[@]}" --show-bin-path)/${APP_NAME}"
fi

echo "==> Binary architectures:"
/usr/bin/lipo -info "$BIN_PATH"

echo "==> Staging ${APP_NAME}.app in dist/..."
rm -rf "$DIST_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/${APP_NAME}"
chmod +x "$MACOS_DIR/${APP_NAME}"

cp -R "Sources/ClackBar/Resources/SoundPacks" "$RESOURCES_DIR/SoundPacks"
if [[ -f "THIRD_PARTY_NOTICES.md" ]]; then
    cp "THIRD_PARTY_NOTICES.md" "$RESOURCES_DIR/THIRD_PARTY_NOTICES.md"
fi

ICONSET_DIR="$ROOT_DIR/.cache/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"
if swift -module-cache-path "$CLANG_MODULE_CACHE_PATH" scripts/generate_icon.swift "$ICONSET_DIR"; then
    /usr/bin/iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns" 2>/dev/null || \
    /usr/bin/sips -s format icns "$ICONSET_DIR/icon_512x512@2x.png" --out "$RESOURCES_DIR/AppIcon.icns" >/dev/null 2>&1 || true
fi

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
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
    <string>${VERSION}</string>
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

echo "==> Signing staged app bundle..."
/usr/bin/codesign --force --deep --sign - "$DIST_APP"

echo "==> Running self-test on packaged binary..."
"$MACOS_DIR/${APP_NAME}" --self-test

echo "==> Creating ClackBar-macOS.zip..."
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$DIST_APP" "$ZIP_PATH"

echo "==> Adding /Applications drag-install link and building ClackBar.dmg..."
ln -s /Applications "$STAGE_DIR/Applications"
/usr/bin/hdiutil create \
    -volname "${APP_NAME}" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$STAGE_DIR"

echo "==> Release artifacts ready:"
ls -lh "$DMG_PATH" "$ZIP_PATH"
