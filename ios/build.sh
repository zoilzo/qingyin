#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
minimum="${1:-15.0}"
case "$minimum" in
  15.0) label=QingYin ;;
  14.0) label=QingYin-iOS14 ;;
  *) exit 2 ;;
esac
root="$(mktemp -d "$PWD/.build-ios.XXXXXXXX")"
mkdir -p "$root/Payload" .build
xcodebuild -project ios/QingYin.xcodeproj -target QingYin -configuration Release \
  -sdk iphoneos ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
  IPHONEOS_DEPLOYMENT_TARGET="$minimum" CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  SYMROOT="$root/products" OBJROOT="$root/intermediates" \
  CONFIGURATION_BUILD_DIR="$root/app" build
app="$root/Payload/QingYin.app"
ditto "$root/app/QingYin.app" "$app"
plutil -lint "$app/Info.plist"
xcrun lipo "$app/QingYin" -verify_arch arm64
if codesign -d "$app/QingYin" 2>/dev/null; then
  codesign --remove-signature "$app/QingYin"
fi
if codesign -d "$app/QingYin" 2>/dev/null; then exit 1; fi
python3 ios/package.py "$app" ".build/$label-2.47.4-unsigned.ipa" "$minimum"
