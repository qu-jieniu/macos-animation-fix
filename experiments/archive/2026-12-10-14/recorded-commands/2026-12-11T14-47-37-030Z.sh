COMMAND=$(cat <<'SHELL'
set -eu
set -o pipefail
PREDICATE='(subsystem == "com.apple.UIKit" AND (category == "UpdateCycle" OR category == "UpdateCycle.Stalls")) OR (subsystem == "com.apple.AppKit" AND (category == "UpdateCycle" OR category == "UpdateCycle.Stalls")) OR (subsystem == "com.apple.SkyLight" AND (category == "tracing" OR category == "tracing.stalls")) OR (subsystem == "com.apple.coreanimation" AND (category == "Transaction" OR category == "IOMFBServer" OR category == "Transaction.Stalls" OR category == "IOMFBServer.Stalls" OR category == "WindowServer.Stalls" OR category == "WindowServer"))'
/usr/bin/log stream --signpost --level debug --style ndjson --timeout 30 --predicate "$PREDICATE" | /usr/bin/awk '
BEGIN { started=0; records=0; signposts=0 }
{
  if (!started && ($0 ~ /^Filtering the log data/ || $0 ~ /^[[:space:]]*\{/)) {
    started=1
    if (system("/usr/bin/notifyutil -p com.jieniu.dell.signposts.20261211.1.started") != 0) exit 2
  }
  if ($0 ~ /^[[:space:]]*\{/) {
    records++
    if ($0 ~ /"eventType"[[:space:]]*:[[:space:]]*"signpost/ || $0 ~ /(^|[,{])[[:space:]]*"signpost(Type|ID|Identifier)"[[:space:]]*:/ || $0 ~ /"messageType"[[:space:]]*:[[:space:]]*"[Ss]ignpost/) signposts++
  }
}
END {
  printf "subscriber_start_signal=%s\n", started ? "sent" : "not observed"
  printf "matching_event_records=%d\n", records
  printf "signpost_marked_records=%d\n", signposts
}'
echo 'Native timed log stream completed; no event payloads or output file retained'
SHELL
)
/usr/bin/osascript - "$COMMAND" <<'APPLESCRIPT'
on run argv
    try
        with timeout of 100 seconds
            do shell script "/usr/bin/id -u" with administrator privileges
        end timeout
        with timeout of 180 seconds
            tell application "System Events"
                activate
                set decision to display dialog "The original 30-second administrator signpost test is ready. Click Start only when you are ready to test the Dell calendar animation immediately. The stream stops automatically; no recording files are created." with title "Dell animation test" buttons {"Cancel", "Start"} default button "Start" cancel button "Cancel" giving up after 120
            end tell
        end timeout
        if gave up of decision then return "Start dialog expired; no collector started"
        with timeout of 100 seconds
            do shell script (item 1 of argv) with administrator privileges
        end timeout
    on error errorText number errorNumber
        if errorNumber is -128 then return "Cancelled before collector start"
        error errorText number errorNumber
    end try
end run
APPLESCRIPT