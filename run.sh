#!/bin/bash
# Our kind of window and Apple's own apps in full screen, with the menu bar hiding and staying.
set -u
mkdir -p out
sw_vers; xcodebuild -version | head -1
for key in reduceTransparency reduceMotion; do defaults write com.apple.universalaccess $key -bool false; done
killall universalaccessd cfprefsd 2>/dev/null; sleep 1
swiftc -O -swift-version 5 -suppress-warnings -target arm64-apple-macos14.0 main.swift -o probe || exit 1
app="$PWD/sdk26.2/Probe.app"; mkdir -p "$app/Contents/MacOS"
vtool -set-build-version macos 14.0 26.2 -replace -output "$app/Contents/MacOS/Probe" probe
printf '<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleExecutable</key><string>Probe</string><key>CFBundleIdentifier</key><string>test.toolbar.reveal</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleName</key><string>Probe</string></dict></plist>' > "$app/Contents/Info.plist"
codesign -f -s - "$app" 2>/dev/null
ours() { # MENU_BAR PARTS
  "$app/Contents/MacOS/Probe" out "$1" "$2" > "out/log-$1.txt" 2>&1 & local pid=$!
  for _ in $(seq 70); do kill -0 $pid 2>/dev/null || break; sleep 1; done
  kill $pid 2>/dev/null; cat "out/log-$1.txt"
}
defaults read -g AppleMenuBarVisibleInFullscreen 2>&1 | tail -1; defaults read com.apple.controlcenter AutoHideMenuBarOption 2>&1 | tail -1
ours ground opaque
