#!/bin/bash
set -u
TARGET=4599
EXPECTED='/Applications/Xcode-27.2.0.app/Contents/Applications/Instruments.app/Contents/MacOS/Instruments'
CACHE="${INSTRUMENTS_CACHE_DIRECTORY:?Set the Instruments cache directory explicitly}"
cache_kb() { /usr/bin/du -sk "$CACHE" | /usr/bin/awk '{print $1}'; }
free_kb() { /bin/df -k /System/Volumes/Data | /usr/bin/awk 'NR==2 {print $4}'; }
BASE_CACHE=$(cache_kb)
BASE_FREE=$(free_kb)
stop_owned() {
  if [ "$(/bin/ps -p "$TARGET" -o comm=)" = "$EXPECTED" ]; then
    /bin/kill -TERM "$TARGET" 2>/dev/null || true
    /bin/sleep 0.5
    if [ "$(/bin/ps -p "$TARGET" -o comm=)" = "$EXPECTED" ]; then /bin/kill -KILL "$TARGET" 2>/dev/null || true; fi
  fi
}
printf 'GUI watchdog armed: PID=%s, baseline_cache_KiB=%s, baseline_free_KiB=%s\n' "$TARGET" "$BASE_CACHE" "$BASE_FREE"
SECONDS=0
started=-1
while [ "$SECONDS" -lt 365 ]; do
  if [ "$(/bin/ps -p "$TARGET" -o comm=)" != "$EXPECTED" ]; then echo 'Owned Instruments instance exited'; exit 0; fi
  if [ "$started" -lt 0 ] && /usr/bin/pmset -g assertions | LC_ALL=C /usr/bin/grep -Eq 'pid 4599\(Instruments\).*Instruments is recording'; then
    started=$SECONDS
    echo 'Recording assertion observed; three-minute observation deadline started'
  fi
  CACHE_NOW=$(cache_kb)
  FREE_NOW=$(free_kb)
  CACHE_GROWTH=$((CACHE_NOW-BASE_CACHE))
  FREE_LOSS=$((BASE_FREE-FREE_NOW))
  if [ "$CACHE_GROWTH" -ge 2097152 ] || [ "$FREE_LOSS" -ge 2097152 ]; then
    printf 'Storage guard triggered: cache_growth_KiB=%s, free_space_loss_KiB=%s; reproduction aborted\n' "$CACHE_GROWTH" "$FREE_LOSS"
    stop_owned
    exit 0
  fi
  if [ "$started" -ge 0 ] && [ "$((SECONDS-started))" -ge 180 ]; then
    echo 'Observation deadline reached; closing owned Instruments instance'
    stop_owned
    exit 0
  fi
  if [ "$started" -lt 0 ] && [ "$SECONDS" -ge 180 ]; then
    echo 'Start deadline reached; closing owned Instruments instance without a completed capture'
    stop_owned
    exit 0
  fi
  /bin/sleep 0.5
done
echo 'Overall watchdog deadline reached; closing owned Instruments instance'
stop_owned
