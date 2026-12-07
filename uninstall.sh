#!/bin/bash
# Removes ClaudePet.
launchctl bootout "gui/$(id -u)/ru.claudepet" 2>/dev/null || true
pkill -x ClaudePet 2>/dev/null || true
rm -rf "$HOME/Applications/ClaudePet.app" "$HOME/Library/LaunchAgents/ru.claudepet.plist"
defaults delete ru.claudepet 2>/dev/null || true
echo "ClaudePet удалён."
