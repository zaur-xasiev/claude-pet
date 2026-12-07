#!/bin/bash
# Installs ClaudePet: the Claude mascot walking on your screen while Claude Code works.
#   curl -fsSL https://raw.githubusercontent.com/zaur-xasiev/claude-pet/main/install.sh | bash
set -e
REPO="zaur-xasiev/claude-pet"
APPS="$HOME/Applications"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$APPS"

if [ -n "$CLAUDE_PET_ZIP" ]; then                       # local build, for testing
  cp "$CLAUDE_PET_ZIP" "$TMP/ClaudePet.zip"
elif ! curl -fsSL "https://github.com/$REPO/releases/latest/download/ClaudePet.zip" -o "$TMP/ClaudePet.zip"; then
  echo "Готовой сборки нет, собираю из исходников (нужны Command Line Tools: xcode-select --install)…"
  curl -fsSL "https://github.com/$REPO/archive/refs/heads/main.tar.gz" | tar -xz -C "$TMP"
  bash "$TMP"/claude-pet-main/build.sh >/dev/null
  cp "$TMP"/claude-pet-main/build/ClaudePet.zip "$TMP/ClaudePet.zip"
fi

pkill -x ClaudePet 2>/dev/null || true
rm -rf "$APPS/ClaudePet.app"
ditto -x -k "$TMP/ClaudePet.zip" "$APPS"
xattr -dr com.apple.quarantine "$APPS/ClaudePet.app" 2>/dev/null || true

# Start now and at every login
PLIST="$HOME/Library/LaunchAgents/ru.claudepet.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>ru.claudepet</string>
<key>ProgramArguments</key><array><string>$APPS/ClaudePet.app/Contents/MacOS/ClaudePet</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
<key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
PL
launchctl bootout "gui/$(id -u)/ru.claudepet" 2>/dev/null || true
# macOS may need a moment to let go of the old copy: retry for a few seconds
for i in 1 2 3 4 5 6 7 8 9 10; do
  launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null && break
  sleep 1
done
launchctl print "gui/$(id -u)/ru.claudepet" >/dev/null 2>&1 || open "$APPS/ClaudePet.app"
echo "Готово: человечек внизу экрана. Перетащи его мышкой куда хочешь."
echo "Удалить: curl -fsSL https://raw.githubusercontent.com/$REPO/main/uninstall.sh | bash"
