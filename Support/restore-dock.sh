#!/bin/zsh
# Gives you back the Mac's own Dock by hand, should you ever need to.
defaults write com.apple.dock autohide -bool false
defaults delete com.apple.dock autohide-delay 2>/dev/null
rm -f "$HOME/Library/Application Support/Brim/dock-before.plist"
killall Dock
