#!/bin/bash
set -e
EXPECTED='/tmp/dell-cursor-cause.YJ8B30/CursorCause.app/Contents/MacOS/CursorCause'
ORIGINAL="${HOME}/Applications/DellSmooth.app"
CHILD=''
TOUCHED=0
cleanup() {
  if [ -n "$CHILD" ]; then
    if [ "$(/bin/ps -p "$CHILD" -o comm=)" = "$EXPECTED" ]; then
      /bin/kill -TERM "$CHILD" 2>/dev/null || true
      /bin/sleep 0.3
      if [ "$(/bin/ps -p "$CHILD" -o comm=)" = "$EXPECTED" ]; then /bin/kill -KILL "$CHILD" 2>/dev/null || true; fi
    fi
    wait "$CHILD" 2>/dev/null || true
  fi
  if [ "$TOUCHED" = 1 ]; then
    /usr/bin/open "$ORIGINAL"
    /usr/bin/osascript <<'APPLESCRIPT'
with timeout of 25 seconds
 tell application "System Events"
  repeat 100 times
   if exists application process "DellSmooth" then exit repeat
   delay 0.1
  end repeat
  tell process "DellSmooth"
   repeat 150 times
    if exists menu bar item 1 of menu bar 1 then
     set badge to name of menu bar item 1 of menu bar 1 as text
     if badge is "Dell✓" or badge is "Dell–" then exit repeat
    end if
    delay 0.1
   end repeat
   click menu bar item 1 of menu bar 1
   set actualState to name of menu item 1 of menu 1 of menu bar item 1 of menu bar 1
   key code 53
   if actualState is not "Active — Dell 36×64, ≤1 FPS; cursor included, frames discarded" then error "DellSmooth restore failed: " & actualState
   return "DELLSMOOTH_RESTORED_FIRST_COMPLETE_FRAME_VERIFIED"
  end tell
 end tell
end timeout
APPLESCRIPT
  fi
}
trap cleanup EXIT
trap 'exit 143' TERM HUP
trap 'exit 130' INT
printf 'Automated global cursor-mode experiment; no pointer movement required.\n'
TOUCHED=1
/usr/bin/osascript <<'APPLESCRIPT'
tell application "System Events"
 if exists application process "DellSmooth" then
  tell process "DellSmooth"
   click menu bar item 1 of menu bar 1
   click menu item "Quit DellSmooth" of menu 1 of menu bar item 1 of menu bar 1
  end tell
  repeat 100 times
   if not (exists application process "DellSmooth") then exit repeat
   delay 0.1
  end repeat
  if exists application process "DellSmooth" then error "Installed helper did not close; test not started"
 end if
end tell
APPLESCRIPT
"$EXPECTED" &
CHILD=$!
wait "$CHILD"
CHILD=''
