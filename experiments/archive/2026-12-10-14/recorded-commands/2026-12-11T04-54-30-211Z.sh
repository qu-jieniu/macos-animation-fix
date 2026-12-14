COMMAND=$(cat <<'SHELL'
set -eu
initialized=0
cleanup() {
  if [ "$initialized" -eq 1 ]; then
    /usr/bin/ktrace disable
    /usr/bin/ktrace remove
    initialized=0
    echo 'Event tracing disabled; RAM buffer released'
  fi
}
trap cleanup EXIT
trap 'exit 130' HUP INT TERM
before=$(/usr/bin/ktrace info)
printf '=== BEFORE EVENT TRACING\n%s\n' "$before"
printf '%s\n' "$before" | /usr/bin/grep -q 'Kernel buffer is not initialized' || { echo 'Existing trace buffer detected; no changes made' >&2; exit 1; }
printf '%s\n' "$before" | /usr/bin/grep -q 'Tracing is in the background' || { echo 'Foreground trace client detected; no changes made' >&2; exit 1; }
FILTER='S0x0105,S0x0109,S0x010c,S0x0125,S0x0130,S0x0140,S0x0180,S0x040c,C0x07,S0x1f05,S0x1f07,S0x2111,C0x25,S0x2619,S0x2638,S0x2b65,S0x2b87,S0x2bd8,S0x2bdc,C0x2d,S0x3180,S0x31b0,S0x31ca,S0x31d0,S0x340f,S0x3411,S0x8501,S0x8502,S0x8508,S0x8509,S0x8518,S0x8520,S0x8530,S0x85af,S0x85c0,S0x85c1,S0x85c2'
/usr/bin/ktrace init -b 16
initialized=1
/usr/bin/ktrace setopt -w -f "$FILTER"
/usr/bin/ktrace enable
status=$(/usr/bin/ktrace info)
printf '=== ACTIVE EVENT TRACING\n%s\n' "$status"
printf '%s\n' "$status" | /usr/bin/grep -q 'Kernel buffer is initialized' || { echo 'Buffer initialization not verified' >&2; exit 1; }
printf '%s\n' "$status" | /usr/bin/grep -q 'Kernel tracing is enabled' || { echo 'Event collection not verified; aborting' >&2; exit 1; }
printf '%s\n' "$status" | /usr/bin/grep -q 'Kernel buffer wrap is enabled' || { echo 'Circular buffer not verified; aborting' >&2; exit 1; }
printf '%s\n' "$status" | /usr/bin/grep -q 'Collection based on a filter is enabled' || { echo 'Event filter not verified; aborting' >&2; exit 1; }
/usr/bin/notifyutil -p com.jieniu.dell.trace-events.20261210.1.started
/bin/sleep 30
cleanup
trap - EXIT
/bin/sleep 1
echo '=== AFTER EVENT TRACING'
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