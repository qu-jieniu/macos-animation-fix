#!/bin/bash
set -u
TARGET=$1
EXPECTED='/Applications/Xcode-27.2.0.app/Contents/Applications/Instruments.app/Contents/MacOS/Instruments'
CACHE="${INSTRUMENTS_CACHE_DIRECTORY:?Set the Instruments cache directory explicitly}"
cache_kb() { /usr/bin/du -sk "$CACHE" | /usr/bin/awk '{print $1}'; }
free_kb() { /bin/df -k /System/Volumes/Data | /usr/bin/awk 'NR==2 {print $4}'; }
mark() { printf '%s ' "$1"; /bin/date -u '+%Y-%m-%dT%H:%M:%SZ'; }
stop_owned() {
  if [ "$(/bin/ps -p "$TARGET" -o comm=)" = "$EXPECTED" ]; then
    /bin/kill -TERM "$TARGET" 2>/dev/null || true
    /bin/sleep 0.2
    if [ "$(/bin/ps -p "$TARGET" -o comm=)" = "$EXPECTED" ]; then /bin/kill -KILL "$TARGET" 2>/dev/null || true; fi
  fi
}
BASE_CACHE=$(cache_kb)
BASE_FREE=$(free_kb)
printf 'Transition watchdog armed: PID=%s baseline_cache_KiB=%s baseline_free_KiB=%s\n' "$TARGET" "$BASE_CACHE" "$BASE_FREE"
mark GUARD_START
SECONDS=0
started=-1
while [ "$SECONDS" -lt 340 ]; do
  if [ "$(/bin/ps -p "$TARGET" -o comm=)" != "$EXPECTED" ]; then mark OWNED_GUI_EXITED; exit 0; fi
  if [ "$started" -lt 0 ] && /usr/bin/pmset -g assertions | LC_ALL=C /usr/bin/grep -Eq "pid $TARGET\\(Instruments\\).*Instruments is recording"; then
    started=$SECONDS
    mark RECORDING_ASSERTION_OBSERVED
  fi
  CACHE_NOW=$(cache_kb)
  FREE_NOW=$(free_kb)
  CACHE_GROWTH=$((CACHE_NOW-BASE_CACHE))
  FREE_LOSS=$((BASE_FREE-FREE_NOW))
  if [ "$CACHE_GROWTH" -ge 2097152 ] || [ "$FREE_LOSS" -ge 2097152 ]; then
    mark STORAGE_GUARD_ABORT
    printf 'cache_growth_KiB=%s free_space_loss_KiB=%s\n' "$CACHE_GROWTH" "$FREE_LOSS"
    stop_owned
    exit 0
  fi
  if [ "$started" -ge 0 ] && [ "$((SECONDS-started))" -ge 90 ]; then mark ACTIVE_TIME_ABORT; stop_owned; exit 0; fi
  if [ "$started" -lt 0 ] && [ "$SECONDS" -ge 240 ]; then mark STAGING_TIME_ABORT; stop_owned; exit 0; fi
  /bin/sleep 0.5
done
mark OVERALL_TIME_ABORT
stop_owned
