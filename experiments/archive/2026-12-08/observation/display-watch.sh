#!/bin/bash
# Live-tail WindowServer/BetterDisplay display events to a log file.
LOG=/tmp/display-watch.log
PRED='(process == "WindowServer" AND (eventMessage CONTAINS "set_cursor_surface" OR eventMessage CONTAINS "failed to act on a ping" OR eventMessage CONTAINS "modeset" OR eventMessage CONTAINS "desired mode change")) OR (process == "BetterDisplay" AND eventMessage CONTAINS "SLSComplete")'
echo "started $(date '+%F %T')" >> "$LOG"
exec log stream --style compact --predicate "$PRED" >> "$LOG" 2>&1
