#!/usr/bin/env bash
#
# Builds an UNSIGNED .ipa for sideloading.
# Run on macOS with Xcode 15+ installed:  ./build_ipa.sh
#
set -euo pipefail

PROJECT="ios/Intercom.xcodeproj"
SCHEME="Intercom"
CONFIG="Release"
BUILD_DIR="build"
APP_NAME="Intercom"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "error: xcodebuild not found. This script must run on macOS with Xcode installed." >&2
  exit 1
fi

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> Building $SCHEME ($CONFIG, device, unsigned)"
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIG" \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  ONLY_ACTIVE_ARCH=NO \
  build

APP_PATH="$BUILD_DIR/DerivedData/Build/Products/$CONFIG-iphoneos/$APP_NAME.app"

if [ ! -d "$APP_PATH" ]; then
  echo "error: build product not found at $APP_PATH" >&2
  exit 1
fi

echo "==> Packaging Payload/"
rm -rf "$BUILD_DIR/Payload"
mkdir -p "$BUILD_DIR/Payload"
cp -R "$APP_PATH" "$BUILD_DIR/Payload/"

IPA="$BUILD_DIR/$APP_NAME-unsigned.ipa"
(cd "$BUILD_DIR" && zip -qry "$APP_NAME-unsigned.ipa" Payload)

echo ""
echo "Unsigned IPA: $IPA"
du -h "$IPA" 2>/dev/null || ls -lh "$IPA"
echo ""
echo "Sign it with your own certificate, e.g. Sideloadly / AltStore / Xcode automatic signing."
