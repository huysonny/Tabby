#!/bin/bash
# Cài / cập nhật Tabby bản mới nhất từ GitHub Releases:
#   curl -fsSL https://raw.githubusercontent.com/huysonny/Tabby/main/install.sh | bash
set -euo pipefail

REPO="huysonny/Tabby"
APP_DIR="/Applications"
APP="$APP_DIR/Tabby.app"

say() { printf '\033[1;36m==>\033[0m %s\n' "$1"; }
fail() { printf '\033[1;31mLỗi:\033[0m %s\n' "$1" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "Tabby chỉ chạy trên macOS."
MAJOR=$(sw_vers -productVersion | cut -d. -f1)
[ "$MAJOR" -ge 14 ] || fail "Cần macOS 14 (Sonoma) trở lên, máy bạn đang là $(sw_vers -productVersion)."

say "Tìm bản mới nhất…"
URL=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
  | grep -o '"browser_download_url": *"[^"]*Tabby-[^"]*\.zip"' | head -1 | sed 's/.*"\(https[^"]*\)"/\1/')
[ -n "$URL" ] || fail "Không tìm thấy file cài trong Releases."
VERSION=$(basename "$URL" .zip | sed 's/^Tabby-//')

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
say "Tải Tabby ${VERSION}…"
curl -fL --progress-bar "$URL" -o "$TMP/Tabby.zip"
ditto -x -k "$TMP/Tabby.zip" "$TMP"
[ -d "$TMP/Tabby.app" ] || fail "File tải về không hợp lệ."

if pgrep -x Tabby >/dev/null; then
  say "Đóng Tabby đang chạy…"
  osascript -e 'quit app "Tabby"' >/dev/null 2>&1 || true
  sleep 1
  pkill -x Tabby 2>/dev/null || true
fi

say "Cài vào ${APP}…"
SUDO=""
[ -w "$APP_DIR" ] || SUDO="sudo"
$SUDO rm -rf "$APP"
$SUDO ditto "$TMP/Tabby.app" "$APP"
# App chưa được Apple notarize: bỏ nhãn quarantine để macOS không chặn khi mở
$SUDO xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true

say "Mở Tabby…"
open "$APP"
printf '\n\033[1;32m✓ Đã cài Tabby %s.\033[0m\n' "$VERSION"
echo "  Lần đầu: bật quyền Accessibility và Screen Recording cho Tabby trong System Settings → Privacy & Security."
echo "  Cập nhật sau này: chạy lại đúng lệnh cài."
