#!/bin/bash
set -e
D='/tmp/dell-cursor-test.CSH7xx'
ORIGINAL="${HOME}/Applications/DellSmooth.app"
EXPECTED="$D/DellCursorTest.app/Contents/MacOS/DellCursorTest"
TEST_PID=''
ORIGINAL_TOUCHED=0
RESTORED=0
mark() { printf '%s ' "$1"; /bin/date -u '+%Y-%m-%dT%H:%M:%SZ'; }
cleanup() {
  if [ -n "$TEST_PID" ]; then
    if [ "$(/bin/ps -p "$TEST_PID" -o comm=)" = "$EXPECTED" ]; then
      /bin/kill -TERM "$TEST_PID" 2>/dev/null || true
      /bin/sleep 0.3
      if [ "$(/bin/ps -p "$TEST_PID" -o comm=)" = "$EXPECTED" ]; then /bin/kill -KILL "$TEST_PID" 2>/dev/null || true; fi
    fi
    wait "$TEST_PID" 2>/dev/null || true
  fi
  if [ "$ORIGINAL_TOUCHED" = 1 ] && [ "$RESTORED" = 0 ]; then
    /usr/bin/open "$ORIGINAL"
    mark ORIGINAL_REOPENED_BY_CLEANUP
  fi
}
trap cleanup EXIT
trap 'exit 143' TERM HUP
trap 'exit 130' INT
/usr/bin/osascript <<'APPLESCRIPT'
tell application "System Events"
 activate
 set answer to display dialog "Ready for a 60-second Dell cursor test? The installed workaround will be temporarily replaced by the same Dell capture with cursor inclusion enabled. Move the pointer around Dell, especially after 30 seconds. The original cursor-excluded version returns automatically afterward. No video or trace is saved." with title "Dell cursor comparison" buttons {"Cancel", "Start"} default button "Start" cancel button "Cancel" giving up after 120
 if gave up of answer then error "Start dialog expired; test not started" number -128
end tell
APPLESCRIPT
ORIGINAL_TOUCHED=1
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
  if exists application process "DellSmooth" then error "Installed helper did not close"
 end if
end tell
APPLESCRIPT
"$EXPECTED" &
TEST_PID=$!
/usr/bin/osascript - "$TEST_PID" <<'APPLESCRIPT'
on run argv
 with timeout of 25 seconds
  set ownedPID to item 1 of argv as integer
  tell application "System Events"
   repeat 100 times
    if exists (first application process whose unix id is ownedPID) then exit repeat
    delay 0.1
   end repeat
   set p to first application process whose unix id is ownedPID
   tell p
    repeat 150 times
     if exists menu bar item 1 of menu bar 1 then
      set badge to name of menu bar item 1 of menu bar 1 as text
      if badge is "Dell✓" then return "CURSOR_INCLUDED_FIRST_COMPLETE_FRAME_VERIFIED"
      if badge is "Dell–" then error "Temporary capture did not activate; permission or capture failure"
     end if
     delay 0.1
    end repeat
    error "Temporary capture did not deliver a complete frame"
   end tell
  end tell
 end timeout
end run
APPLESCRIPT
mark CURSOR_INCLUDED_ACTIVE
/usr/bin/notifyutil -p com.jieniu.dell.cursor.20261211.1.active
/bin/sleep 60
mark CURSOR_INCLUDED_TEST_END
/usr/bin/osascript - "$TEST_PID" <<'APPLESCRIPT'
on run argv
 tell application "System Events"
  set p to first application process whose unix id is (item 1 of argv as integer)
  tell p
   click menu bar item 1 of menu bar 1
   click menu item "Quit DellSmooth" of menu 1 of menu bar item 1 of menu bar 1
  end tell
 end tell
end run
APPLESCRIPT
wait "$TEST_PID"
TEST_PID=''
/usr/bin/open "$ORIGINAL"
RESTORED=1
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
     if (name of menu bar item 1 of menu bar 1 as text) is "Dell✓" then return "ORIGINAL_CURSOR_EXCLUDED_FIRST_COMPLETE_FRAME_VERIFIED"
    end if
    delay 0.1
   end repeat
   error "Installed helper did not resume complete frame delivery"
  end tell
 end tell
end timeout
APPLESCRIPT
mark ORIGINAL_CURSOR_EXCLUDED_RESTORED
/usr/bin/notifyutil -p com.jieniu.dell.cursor.20261211.1.restored
/bin/sleep 20
mark CURSOR_COMPARISON_FINISHED
