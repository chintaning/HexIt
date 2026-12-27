#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${BUILD_DIR}/HexIt.app"

echo "Building HexIt (release)..."
swift build -c release --package-path "${ROOT_DIR}" "$@"

BIN_DIR="$(swift build -c release --package-path "${ROOT_DIR}" "$@" --show-bin-path)"
EXECUTABLE="${BIN_DIR}/HexIt"

if [[ ! -f "${EXECUTABLE}" ]]; then
    echo "Error: Built executable not found at ${EXECUTABLE}" >&2
    exit 1
fi

rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${EXECUTABLE}" "${APP_BUNDLE}/Contents/MacOS/HexIt"
chmod +x "${APP_BUNDLE}/Contents/MacOS/HexIt"
cp "${ROOT_DIR}/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
if [[ -n "${HEXIT_VERSION:-}" ]] && [[ -x /usr/libexec/PlistBuddy ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${HEXIT_VERSION}" "${APP_BUNDLE}/Contents/Info.plist"
fi
if [[ -d "${ROOT_DIR}/Resources/Assets.xcassets" ]] && command -v actool >/dev/null 2>&1; then
    actool "${ROOT_DIR}/Resources/Assets.xcassets" \
        --compile "${APP_BUNDLE}/Contents/Resources" \
        --platform macosx \
        --minimum-deployment-target 14.0 \
        --app-icon AppIcon \
        --output-partial-info-plist /tmp/hexit-actool-partial.plist >/dev/null
    rm -f /tmp/hexit-actool-partial.plist
elif [[ -f "${ROOT_DIR}/Resources/AppIcon.icns" ]]; then
    cp "${ROOT_DIR}/Resources/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
fi
printf 'APPL????' > "${APP_BUNDLE}/Contents/PkgInfo"

if command -v codesign >/dev/null 2>&1; then
    codesign --force --deep --sign - "${APP_BUNDLE}"
fi

echo "Built ${APP_BUNDLE}"
