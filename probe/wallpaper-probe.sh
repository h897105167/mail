#!/usr/bin/env bash
# wallpaper-probe.sh <apk> <tests apk> <out folder>
#
# On a running emulator: the Material look draws with the colors Android
# makes from the wallpaper, takes new ones when they change, and shows a
# press. The package holds the Material look under both libraries' names.
set -uo pipefail
out="$3"
here="$(dirname "$0")"
source "$here/android-lib.sh"
api="$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
note "API $api, $(adb shell wm size | tr -d '\r'), $(adb shell wm density | tr -d '\r')"
install_fresh "$1"
adb install -r "$2" >> "$out/install.log" 2>&1

# The value Android has for a color now.
color() {
  adb shell cmd overlay lookup --user 0 android "android:color/system_$1" 2>&1 | tr -d '\r' | tail -1
}
colors() {
  local name
  for name in primary_light on_primary_light primary_container_light secondary_container_light \
    surface_light surface_container_low_light surface_container_light surface_container_high_light \
    surface_container_highest_light on_surface_light on_surface_variant_light outline_variant_light \
    primary_dark on_primary_dark surface_dark surface_container_dark on_surface_dark \
    accent1_0 accent1_100 accent1_200 accent1_600 accent1_700 accent1_800 accent1_900 \
    accent2_100 accent2_200 accent2_600 accent2_700 accent2_800 accent2_900 \
    accent3_100 accent3_200 accent3_600 accent3_700 accent3_800 accent3_900 \
    neutral1_10 neutral1_900 neutral2_10 neutral2_100 neutral2_200 neutral2_400 neutral2_500 \
    neutral2_600 neutral2_700 neutral2_800 neutral2_900; do
    printf '%s %s\n' "$name" "$(color "$name")"
  done > "$out/colors-$1.txt"
}
instrument() {
  adb shell am instrument -w -e class com.flectar.mail.WallpaperColorsTest \
    com.flectar.mail.test/androidx.test.runner.AndroidJUnitRunner 2>&1 | tr -d '\r' > "$out/instrument-$1.log"
  check "the instrumented test, $1" grep -q '^OK (' "$out/instrument-$1.log"
}
record() {
  adb shell dumpsys activity activities | tr -d '\r' | grep -m1 -o "ActivityRecord{[0-9a-f]* [^ ]* $pkg/[^ }]*"
}
# A picture has some of a color.
draws() {
  local found
  found="$(python3 "$here/color.py" "$out/$1.png" "$2")"
  note "$1 has $found of $2"
  ((${found%% *} > ${3:-2000}))
}
accent_light() { if ((api >= 34)); then color primary_light; else color accent1_600; fi; }
accent_dark() { if ((api >= 34)); then color primary_dark; else color accent1_200; fi; }
choose() {
  adb shell "settings put secure theme_customization_overlay_packages '{\"android.theme.customization.system_palette\":\"$1\",\"android.theme.customization.color_source\":\"preset\",\"android.theme.customization.theme_style\":\"TONAL_SPOT\"}'"
}

colors default
instrument default
adb shell cmd uimode night no >> "$out/probe.log" 2>&1

note "the first start, in Flectar Mail's own choice"
launch
finished
stop
save_look material
launch
check "the Material library alone is loaded" material
check "the start finishes" finished
sleep 3
shot 1-light
before="$(accent_light)"
note "the accent is $before"
if ((api >= 31)); then
  check "the window draws the system's accent, light" draws 1-light "$before"
fi

note "a press"
read -r _ x y < <(python3 "$here/color.py" "$out/1-light.png" "${before:-#6750a4}")
if ((api < 31)); then read -r _ x y < <(python3 "$here/color.py" "$out/1-light.png" "#6750a4"); fi
note "the button is at $x $y"
if ((x > 0)); then
  # Held for 2.5 s and let go far away, so nothing is opened.
  adb shell input swipe "$x" "$y" "$x" "$((y + 1))" 2500 &
  sleep 0.6
  shot press-1
  shot press-2
  shot press-3
  wait
  sleep 2
  shot press-after
  adb shell input keyevent KEYCODE_BACK
  sleep 2
fi
stop
launch
finished
sleep 2

note "the dark theme"
adb shell cmd uimode night yes >> "$out/probe.log" 2>&1
sleep 5
shot 2-dark
if ((api >= 31)); then
  check "the window draws the system's accent, dark" draws 2-dark "$(accent_dark)"
fi
adb shell cmd uimode night no >> "$out/probe.log" 2>&1
sleep 5

if ((api >= 31)); then
  note "another color while the app is in front"
  first="$(record)"
  process="$(pid)"
  adb logcat -c
  choose B1361E
  for _ in $(seq 1 30); do
    after="$(accent_light)"
    [[ "$after" != "$before" ]] && break
    sleep 1
  done
  note "the accent went from $before to $after"
  sleep 12
  second="$(record)"
  note "activity $first, then $second"
  note "process $process, then $(pid)"
  check "Android started the activity again" test "$first" != "$second"
  check "the same process runs on" test "$process" = "$(pid)"
  check "the Material look runs on" material
  shot 3-light-changed
  check "the window draws the new accent" draws 3-light-changed "$after"
  colors red
  instrument red
  adb logcat -d > "$out/logcat-change.txt"
  finished
  adb shell cmd uimode night yes >> "$out/probe.log" 2>&1
  sleep 5
  shot 4-dark-changed
  check "the window draws the new accent, dark" draws 4-dark-changed "$(accent_dark)"
  adb shell cmd uimode night no >> "$out/probe.log" 2>&1
  sleep 3

  note "another color while the app is in the back"
  adb shell input keyevent KEYCODE_HOME
  sleep 3
  shot 5-home
  choose 1E7D34
  sleep 12
  green="$(accent_light)"
  launch
  finished
  sleep 3
  shot 6-light-green
  check "the window draws the third accent" draws 6-light-green "$green"
  colors green
  note "without a chosen color again"
  adb shell settings delete secure theme_customization_overlay_packages >> "$out/probe.log" 2>&1
fi
adb logcat -d > "$out/logcat.txt"
grep -E "flectar|FATAL|Fatal signal|AndroidRuntime" "$out/logcat.txt" | tail -120 > "$out/logcat-app.txt"
check "no crash" bash -c "! grep -E 'FATAL EXCEPTION|Fatal signal|UnsatisfiedLinkError' '$out/logcat.txt'"
note "done, failed=$failed"
exit "$failed"
