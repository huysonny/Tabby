#!/bin/bash
# Build Tabby.app vào ./build. Dùng: ./build.sh [--install]   (--install: copy vào /Applications)
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Tabby.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [ "${UNIVERSAL:-0}" = "1" ]; then
  # Bản phát hành: gộp Apple Silicon + Intel
  swift build -c release --triple arm64-apple-macosx14.0
  swift build -c release --triple x86_64-apple-macosx14.0
  lipo -create .build/arm64-apple-macosx/release/Tabby .build/x86_64-apple-macosx/release/Tabby \
       -output "$APP/Contents/MacOS/Tabby"
else
  swift build -c release
  cp .build/release/Tabby "$APP/Contents/MacOS/Tabby"
fi
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Icon: dùng Resources/custom-icon.(png|jpg) nếu có (không đưa lên git), không thì vẽ icon mặc định
CUSTOM=$(ls Resources/custom-icon.* 2>/dev/null | head -1 || true)
if [ -n "$CUSTOM" ] && [ "$CUSTOM" -nt build/AppIcon.icns ]; then rm -f build/AppIcon.icns; fi
if [ ! -f build/AppIcon.icns ]; then
  TMP=$(mktemp -d)
  if [ -n "$CUSTOM" ]; then
    swift scripts/make_icon_from_image.swift "$CUSTOM" "$TMP/icon.png" build/MenuBarIcon.png
  else
    swift scripts/make_icon.swift "$TMP/icon.png"
  fi
  ICONSET="$TMP/AppIcon.iconset"; mkdir -p "$ICONSET"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o build/AppIcon.icns
  rm -rf "$TMP"
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [ -n "$CUSTOM" ] && [ -f build/MenuBarIcon.png ]; then cp build/MenuBarIcon.png "$APP/Contents/Resources/MenuBarIcon.png"; fi
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true

# Ký bằng chứng chỉ cố định "Tabby Dev" (tạo bằng scripts/make_cert.sh; "GhostTab Dev" là tên cũ) để macOS giữ quyền qua các lần build.
# Không có chứng chỉ thì ký ad-hoc (khi đó phải cấp lại quyền Accessibility sau mỗi lần build).
IDENTITY=$(security find-identity -p codesigning 2>/dev/null | awk '/"(Tabby|GhostTab) Dev"/ {print $2; exit}')
codesign --force --deep --sign "${IDENTITY:--}" "$APP"
echo "Đã build: $APP"

if [ "${1:-}" = "--install" ]; then
  pkill -x Tabby 2>/dev/null || true
  # Bản cũ khi app còn tên GhostTab
  pkill -x GhostTab 2>/dev/null || true
  rm -rf /Applications/GhostTab.app
  rm -rf /Applications/Tabby.app
  cp -R "$APP" /Applications/
  echo "Đã cài vào /Applications/Tabby.app"
  open /Applications/Tabby.app
fi
