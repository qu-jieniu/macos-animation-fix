COMMAND=$(cat <<'SHELL'
set -eu
initialized=0
cleanup() {
  if [ "$initialized" -eq 1 ]; then
    /usr/bin/ktrace remove
    initialized=0
    echo 'Reservation released'
  fi
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM
before=$(/usr/bin/ktrace info)
printf '=== BEFORE RESERVATION\n%s\n' "$before"
printf '%s\n' "$before" | /usr/bin/grep -q 'Kernel buffer is not initialized' || { echo 'Existing trace buffer detected; no changes made' >&2; exit 1; }
printf '%s\n' "$before" | /usr/bin/grep -q 'Tracing is in the background' || { echo 'Foreground trace client detected; no changes made' >&2; exit 1; }
/usr/bin/ktrace init -b 16
initialized=1
status=$(/usr/bin/ktrace info)
printf '=== RESERVED STATE\n%s\n' "$status"
printf '%s\n' "$status" | /usr/bin/grep -q 'Kernel buffer is initialized' || { echo 'Buffer initialization not verified' >&2; exit 1; }
printf '%s\n' "$status" | /usr/bin/grep -q 'Kernel tracing is disabled' || { echo 'Unexpected event collection state; aborting' >&2; exit 1; }
printf '%s\n' "$status" | /usr/bin/grep -q 'Tracing is in the foreground' || { echo 'Foreground reservation not verified; aborting' >&2; exit 1; }
/usr/bin/notifyutil -p com.jieniu.dell.trace-reservation.20261210.1.started
/bin/sleep 30
cleanup
trap - EXIT
/bin/sleep 1
echo '=== AFTER RELEASE'
/usr/bin/ktrace info
SHELL
)
/usr/bin/osascript - "$COMMAND" <<'APPLESCRIPT'
on run argv
    with timeout of 100 seconds
        do shell script (item 1 of argv) with administrator privileges
    end timeout
end run
APPLESCRIPT