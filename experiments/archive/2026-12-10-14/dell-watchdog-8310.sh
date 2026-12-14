#!/bin/bash
set -u
TARGET=8310
EXPECTED='/Applications/Xcode-27.2.0.app/Contents/Applications/Instruments.app/Contents/MacOS/Instruments'
CACHE="${INSTRUMENTS_CACHE_DIRECTORY:?Set the Instruments cache directory explicitly}"
shopt -s nullglob
stop_profiler() {
  if [ "$(/bin/ps -p "$TARGET" -o comm=)" = "$EXPECTED" ]; then
    /bin/kill -TERM "$TARGET" 2>/dev/null || true
    /bin/sleep 0.2
    if [ "$(/bin/ps -p "$TARGET" -o comm=)" = "$EXPECTED" ]; then
      /bin/kill -KILL "$TARGET" 2>/dev/null || true
    fi
  fi
}
echo 'Capture watchdog armed: 512 MiB storage threshold, 10-second active-session timeout'
SECONDS=0
started=-1
while [ "$SECONDS" -lt 45 ]; do
  if [ "$(/bin/ps -p "$TARGET" -o comm=)" != "$EXPECTED" ]; then
    echo 'Profiler exited; watchdog finished'
    exit 0
  fi
  if [ "$started" -lt 0 ]; then
    if /usr/bin/pmset -g assertions | LC_ALL=C /usr/bin/grep -Eq 'pid 8310\(Instruments\).*Instruments is recording'; then
      started=$SECONDS
    fi
  fi
  dirs=("$CACHE"/xrtmp__8310.*)
  size_kb=0
  if [ "${#dirs[@]}" -gt 0 ]; then
    size_kb=$(/usr/bin/du -sk "${dirs[@]}" 2>/dev/null | /usr/bin/awk '{total+=$1} END {print total+0}')
  fi
  if [ "$size_kb" -ge 524288 ]; then
    echo "Stopping profiler: capture storage reached ${size_kb} KiB"
    stop_profiler
    exit 0
  fi
  if [ "$started" -ge 0 ] && [ "$((SECONDS-started))" -ge 10 ]; then
    echo 'Stopping profiler: active-session time limit reached'
    stop_profiler
    exit 0
  fi
  /bin/sleep 0.2
done
echo 'Stopping profiler: overall watchdog deadline reached'
stop_profiler
