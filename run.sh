#!/bin/bash
# Builds the probe, runs its parts and photographs what it shows.
set -u
OUT="$PWD/out"; mkdir -p "$OUT/req" "$OUT/ack" "$OUT/shots"
{ sw_vers; xcodebuild -version; swiftc --version; sysctl -n machdep.cpu.brand_string hw.memsize; system_profiler SPDisplaysDataType; } > "$OUT/system.txt" 2>&1
swiftc -O -swift-version 5 mouse.swift -o "$OUT/mouse" || exit 1
swiftc -O -swift-version 5 -suppress-warnings -target arm64-apple-macos14.0 main.swift -o probe-bin || exit 1
otool -l probe-bin | grep -A6 LC_BUILD_VERSION

bundle() { # NAME SDK("" keeps the build's)
  local app="$PWD/$1/Probe.app"
  mkdir -p "$app/Contents/MacOS"
  if [ -n "$2" ]; then vtool -set-build-version macos 14.0 "$2" -replace -output "$app/Contents/MacOS/Probe" probe-bin; else cp probe-bin "$app/Contents/MacOS/Probe"; fi
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Probe</string><key>CFBundleIdentifier</key><string>test.window-probe.$1</string>
<key>CFBundleName</key><string>Probe</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string><key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string><key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
  codesign -f -s - "$app" 2>/dev/null
  echo "$1: $(otool -l "$app/Contents/MacOS/Probe" | awk '/LC_BUILD_VERSION/{f=1} f&&/sdk/{print "sdk " $2; exit}')"
}

serve() { # runs the probe's requests until it is gone
  local pid=$1 limit=$2 start=$SECONDS f id
  while kill -0 "$pid" 2>/dev/null && [ $((SECONDS - start)) -lt "$limit" ]; do
    for f in "$OUT"/req/*.sh; do
      [ -e "$f" ] || continue
      id=$(basename "$f" .sh); bash "$f" >> "$OUT/server.log" 2>&1; rm -f "$f"; touch "$OUT/ack/$id"
    done
    sleep 0.03
  done
  kill -0 "$pid" 2>/dev/null && { echo "timed out"; pkill -x Probe; sleep 1; }
}

part() { # NAME TAG PARTS [ARG]
  local t=$SECONDS
  open -n -W "$PWD/$1/Probe.app" --args "$OUT" "$2" "$3" ${4:-} &
  serve $! 420
  echo "$2 $3 ${4:-}: $((SECONDS - t)) s"
}
export -f serve part bundle; export OUT
bundle new ""
bundle old 15.5
"$@"
