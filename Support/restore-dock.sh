#!/bin/zsh
# Gives you back the Mac's own Dock by hand, should you ever need to.
note="$HOME/Library/Application Support/Brim/dock-before.plist"
app=/Applications/Brim.app/Contents/MacOS/Brim
# Brim wrote down every setting it changed, and can put them all back.
if [[ -f $note && -x $app ]]; then exec $app --restore-dock; fi
defaults write com.apple.dock autohide -bool false
# Only what hardly anyone sets by hand: the size and the rest may be your own.
for k in autohide-delay launchanim no-bouncing static-only; do defaults delete com.apple.dock $k 2>/dev/null; done
rm -f "$note"
killall Dock
