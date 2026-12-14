/usr/bin/clang -O2 -fobjc-arc -framework Cocoa -framework ApplicationServices /tmp/safari-animation.9WaCQ7/drag.m -o /tmp/safari-animation.9WaCQ7/drag && /usr/bin/osascript - "$(cat /tmp/safari-animation.9WaCQ7/test-marker)-control" <<'APPLESCRIPT'
on run argv
    set marker to item 1 of argv
    tell application "Safari"
        set w to window id 16383
        repeat with t in tabs of w
            if URL of t is not in {marker & "-1", marker & "-2", marker & "-3"} then error "Control window contains a non-test tab; stopping."
        end repeat
        set index of w to 1
        activate
    end tell
end run
APPLESCRIPT
sleep 0.5
/tmp/safari-animation.9WaCQ7/drag drag -420 118 -420 430
sleep 1
/usr/bin/osascript - "$(cat /tmp/safari-animation.9WaCQ7/test-marker)-control" <<'APPLESCRIPT'
on run argv
    set marker to item 1 of argv
    set report to ""
    tell application "Safari"
        repeat with w in windows
            set ownCount to 0
            set targetPresent to false
            repeat with t in tabs of w
                if URL of t is in {marker & "-1", marker & "-2", marker & "-3"} then set ownCount to ownCount + 1
                if URL of t is (marker & "-2") then set targetPresent to true
            end repeat
            if ownCount > 0 then set report to report & "CONTROL_WINDOW id=" & (id of w) & " ownedTabs=" & ownCount & " totalTabs=" & (count of tabs of w) & " targetPresent=" & targetPresent & linefeed
        end repeat
    end tell
    return report
end run
APPLESCRIPT
/tmp/safari-animation.9WaCQ7/drag inspect 62812