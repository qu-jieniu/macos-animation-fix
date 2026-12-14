#!/bin/bash
set -e
TARGET=$1
D='/tmp/dell-transition.n7GZv7'
EXPECTED='/Applications/Xcode-27.2.0.app/Contents/Applications/Instruments.app/Contents/MacOS/Instruments'
mark() { printf '%s ' "$1"; /bin/date -u '+%Y-%m-%dT%H:%M:%SZ'; }
close_owned() {
  if [ "$(/bin/ps -p "$TARGET" -o comm=)" = "$EXPECTED" ]; then
    /bin/kill -TERM "$TARGET" 2>/dev/null || true
    /bin/sleep 0.2
    if [ "$(/bin/ps -p "$TARGET" -o comm=)" = "$EXPECTED" ]; then /bin/kill -KILL "$TARGET" 2>/dev/null || true; /bin/sleep 0.2; fi
    mark GUI_CLOSED_BY_CONTROLLER
  else
    mark GUI_ALREADY_EXITED
  fi
}
trap close_owned EXIT
/usr/bin/osascript "$D/ready.applescript"
/usr/bin/notifyutil -1 com.jieniu.dell.transition.20261211.1.go -p com.jieniu.dell.transition.20261211.1.user-ready
mark BASELINE_BEGIN
/bin/sleep 5
mark RECORD_CLICK_REQUESTED
/usr/bin/osascript "$D/record.applescript" "$TARGET"
mark RECORD_ACTIVE
/usr/bin/notifyutil -p com.jieniu.dell.transition.20261211.1.recording
/bin/sleep 20
mark STOP_CLICK_REQUESTED
/usr/bin/osascript "$D/stop.applescript" "$TARGET"
mark STOP_REQUESTED
/bin/sleep 2
