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
pointer() { "$PWD/pointer" "$1" "$2"; }
native() { # MENU_BAR
  local a
  for a in Finder Notes Safari; do
    if [ "$a" = Finder ]; then open "$HOME"; else open -a "$a"; fi
    for _ in $(seq 20); do osascript -e "tell application \"System Events\" to exists window 1 of process \"$a\"" 2>/dev/null | grep -q true && break; sleep 0.5; done
    osascript -e "tell application \"System Events\" to tell process \"$a\"" -e "set frontmost to true" -e "set value of attribute \"AXFullScreen\" of window 1 to true" -e "end tell" 2>&1 | sed "s/^/$a: /"
    sleep 2.5; pointer 400 400; sleep 0.5
    screencapture -x -R0,0,1024,200 "out/native-$1-$a.png"
    pointer 400 2; sleep 0.1; pointer 402 0; sleep 1.2
    screencapture -x -R0,0,1024,200 "out/native-$1-$a-pointer-at-top.png"
    pointer 400 400; sleep 0.6
    osascript -e "tell application \"System Events\" to tell process \"$a\" to set value of attribute \"AXFullScreen\" of window 1 to false" 2>&1 | sed "s/^/$a: /"
    sleep 1.8
    osascript -e "tell application \"$a\" to quit" 2>/dev/null; sleep 0.5
  done
}
cat > pointer.swift <<'S'
import CoreGraphics
let a = CommandLine.arguments
CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: Double(a[1])!, y: Double(a[2])!), mouseButton: .left)!.post(tap: .cghidEventTap)
S
swiftc -O -suppress-warnings pointer.swift -o pointer || exit 1
defaults read -g AppleMenuBarVisibleInFullscreen 2>&1 | tail -1; defaults read com.apple.controlcenter AutoHideMenuBarOption 2>&1 | tail -1
ours hiding sizes,hiding
native hiding
defaults write -g AppleMenuBarVisibleInFullscreen -bool true
defaults write -g _HIHideMenuBar -bool false
defaults write com.apple.controlcenter AutoHideMenuBarOption -int 3
killall cfprefsd ControlCenter Dock 2>/dev/null; sleep 4
ours staying staying
native staying
