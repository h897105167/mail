#!/bin/bash
# Builds the probe once and runs it as if built against two SDKs.
set -u
mkdir -p out
sw_vers; xcodebuild -version | head -1
for key in reduceTransparency reduceMotion; do defaults write com.apple.universalaccess $key -bool false; done
killall universalaccessd cfprefsd 2>/dev/null; sleep 1
H="$(xcrun --sdk macosx --show-sdk-path)/System/Library/Frameworks/AppKit.framework/Headers"
sed -n '/interface NSTitlebarAccessoryViewController/,/@end/p' "$H/NSTitlebarAccessoryViewController.h" > out/accessory.h
swiftc -O -swift-version 5 -suppress-warnings -target arm64-apple-macos14.0 main.swift -o probe || exit 1
one() { # SDK PARTS
  local app="$PWD/sdk$1/Probe.app"; mkdir -p "$app/Contents/MacOS"
  vtool -set-build-version macos 14.0 "$1" -replace -output "$app/Contents/MacOS/Probe" probe
  printf '<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleExecutable</key><string>Probe</string><key>CFBundleIdentifier</key><string>test.titlebar.sdk%s</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleName</key><string>Probe</string></dict></plist>' "$1" > "$app/Contents/Info.plist"
  codesign -f -s - "$app" 2>/dev/null
  "$app/Contents/MacOS/Probe" out "sdk$1" "$2" > "out/log-sdk$1.txt" 2>&1 & local pid=$!
  for _ in $(seq 170); do kill -0 $pid 2>/dev/null || break; sleep 1; done
  kill $pid 2>/dev/null; cat "out/log-sdk$1.txt"
}
one 26.2 hand,watch,hover,accessory,toolbar
one 15.5 hand,hover
