#!/bin/bash
# Đóng gói bản phát hành: ./scripts/release.sh 0.1.0
# Tạo build/Tabby-<version>.zip (universal) và in sha256 để cập nhật Homebrew cask.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?Dùng: ./scripts/release.sh <version>}"

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" Resources/Info.plist
BUILD=$(git rev-list --count HEAD)
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" Resources/Info.plist

UNIVERSAL=1 ./build.sh
ZIP="build/Tabby-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent build/Tabby.app "$ZIP"
echo "Đã tạo $ZIP"
shasum -a 256 "$ZIP"
