#!/usr/bin/env bash
set -euo pipefail

REPO="loganuy-cmd/clackbar"
ZIP_URL="https://github.com/${REPO}/releases/latest/download/ClackBar-macOS.zip"
INSTALL_DIR="/Applications"
APP_PATH="${INSTALL_DIR}/ClackBar.app"

echo ""
echo "  ⌨️  Installing ClackBar for macOS..."
echo "  Downloading latest Universal release from GitHub..."

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

curl -fL --progress-bar "$ZIP_URL" -o "$TMP_DIR/ClackBar-macOS.zip"
/usr/bin/ditto -x -k "$TMP_DIR/ClackBar-macOS.zip" "$TMP_DIR"

pkill -x ClackBar 2>/dev/null || true
sleep 0.3

if [[ -w "$INSTALL_DIR" ]]; then
    rm -rf "$APP_PATH"
    mv "$TMP_DIR/ClackBar.app" "$APP_PATH"
else
    echo "  Moving ClackBar.app to /Applications (may prompt for macOS password)..."
    sudo rm -rf "$APP_PATH"
    sudo mv "$TMP_DIR/ClackBar.app" "$APP_PATH"
fi

# Clear macOS download quarantine attribute so ClackBar opens without an unverified-developer warning
/usr/bin/xattr -cr "$APP_PATH" 2>/dev/null || true

echo "  ✅ Installed to ${APP_PATH}"
echo "  🚀 Launching ClackBar — click 'Enable System-Wide…' once to turn on Accessibility!"
echo ""

open "$APP_PATH"
