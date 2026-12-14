#!/bin/bash
set -euo pipefail
CONTROL=/tmp/dell-alternative-controls.C8yOvK/transparency.applescript
public_state() {
    /usr/bin/osascript -l JavaScript -e "ObjC.import('AppKit'); Number(\$.NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency);"
}
original=$(/usr/bin/osascript "$CONTROL" get)
if [[ "$original" != 0 ]]; then
    printf 'TRIAL_NOT_STARTED: Reduce Transparency is already enabled.\n'
    exit 1
fi
capture=$(/usr/bin/osascript -e 'tell application "System Events" to tell process "DellSmooth" to get name of every menu bar item of menu bar 1')
if [[ "$capture" != 'Dell–' ]]; then
    printf 'TRIAL_NOT_STARTED: DellSmooth is not confirmed paused.\n'
    exit 1
fi
changed=0
restore() {
    result=$?
    trap - EXIT HUP INT TERM
    if [[ "$changed" == 1 ]]; then
        if ! /usr/bin/osascript "$CONTROL" set "$original"; then
            printf 'RESTORE_FAILED: Transparency switch could not be restored.\n'
            exit 1
        fi
        actual=$(public_state)
        if [[ "$actual" != "$original" ]]; then
            printf 'RESTORE_FAILED: Public readback is %s, expected %s.\n' "$actual" "$original"
            exit 1
        fi
        printf 'TRANSPARENCY_TRIAL_RESTORED: reduceTransparency=%s; capture remains paused.\n' "$actual"
    fi
    exit "$result"
}
trap restore EXIT
trap 'exit 130' INT
trap 'exit 143' HUP TERM
changed=1
/usr/bin/osascript "$CONTROL" set 1
actual=$(public_state)
if [[ "$actual" != 1 ]]; then
    printf 'TRIAL_NOT_STARTED: Public setting readback did not become enabled.\n'
    exit 1
fi
printf 'TRANSPARENCY_TRIAL_ACTIVE: 90 seconds; capture off; animations and resolutions unchanged.\n'
printf 'TRIAL_DEADLINE_EPOCH=%s\n' "$(($(date +%s)+90))"
/bin/sleep 90
