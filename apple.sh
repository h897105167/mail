#!/bin/bash
# Photographs Apple's own apps and writes down Mail's menus.
set -u
cd "$(dirname "$0")"; OUT="$PWD/out"; mkdir -p "$OUT/shots"
shot() { screencapture -x -t png "$OUT/shots/apple-$1.png"; }
place() { osascript -e "tell application \"System Events\" to tell process \"$1\"" -e 'try' -e 'set position of window 1 to {60, 60}' -e 'set size of window 1 to {1100, 680}' -e 'end try' -e 'end tell' >/dev/null 2>&1; }
hideall() { osascript -e 'tell application "System Events" to set visible of (every process whose visible is true and name is not "Finder") to false' >/dev/null 2>&1; }
for mode in light dark; do
  dark=false; [ "$mode" = dark ] && dark=true
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $dark"; sleep 1.5
  open "$HOME"; sleep 1.5; place Finder; sleep 0.7; shot "finder-$mode"
  for app in "System Settings" Notes Mail Contacts Calendar Reminders "Font Book"; do
    open -a "$app"; sleep 4; place "$app"; sleep 0.8; shot "$(echo "$app" | tr ' ' '_')-$mode"; hideall
  done
  osascript <<'AS' >/dev/null 2>&1
tell application "Safari"
  activate
  make new document with properties {URL:"about:blank"}
  tell window 1
    make new tab with properties {URL:"about:blank"}
    make new tab with properties {URL:"about:blank"}
  end tell
end tell
AS
  sleep 2; place Safari; sleep 0.8; shot "safari-$mode"; hideall
  open -a Terminal; sleep 2
  for i in 1 2; do osascript -e 'tell application "System Events" to keystroke "t" using command down' >/dev/null 2>&1; sleep 1; done
  place Terminal; sleep 0.8; shot "terminal-$mode"
  osascript -e 'tell application "System Events" to set visible of (every process whose visible is true and name is not "Terminal") to false' >/dev/null 2>&1
  open -a Finder; sleep 0.7; shot "terminal-$mode-inactive"; hideall
done
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false'
for app in Mail Safari Notes; do
  open -a "$app"; sleep 2
  osascript - "$app" > "$OUT/menus-$app.txt" 2>&1 <<'AS'
on describe(m, indent)
  set out to ""
  tell application "System Events"
    repeat with i in menu items of m
      set n to name of i
      if n is missing value then
        set out to out & indent & "---" & linefeed
      else
        set k to ""
        try
          set c to value of attribute "AXMenuItemCmdChar" of i
          if c is not missing value then set k to c & " mods=" & (value of attribute "AXMenuItemCmdModifiers" of i)
        end try
        set g to ""
        try
          set gl to value of attribute "AXMenuItemCmdGlyph" of i
          if gl is not missing value then set g to " glyph=" & gl
        end try
        set out to out & indent & n & "  [" & k & g & "] enabled=" & (enabled of i) & linefeed
        try
          if (count of menus of i) > 0 and indent is "  " then set out to out & my describe(menu 1 of i, "      ")
        end try
      end if
    end repeat
  end tell
  return out
end describe
on run argv
  set out to ""
  tell application "System Events" to tell process (item 1 of argv)
    repeat with b in menu bar items of menu bar 1
      set out to out & "# " & (name of b) & linefeed & my describe(menu 1 of b, "  ")
    end repeat
  end tell
  return out
end run
AS
  wc -l "$OUT/menus-$app.txt"
done
