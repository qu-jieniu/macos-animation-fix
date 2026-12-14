/usr/bin/clang -O2 -fobjc-arc -framework Cocoa -framework ApplicationServices /tmp/safari-animation.9WaCQ7/drag.m -o /tmp/safari-animation.9WaCQ7/drag && /usr/bin/osascript - "$(cat /tmp/safari-animation.9WaCQ7/test-marker)-control" <<'APPLESCRIPT'
on run argv
    set marker to item 1 of argv
    tell application "Safari"
        set priorIDs to id of every window
        make new document with properties {URL:marker & "-1"}
        set w to front window
        if (id of w) is in priorIDs then error "No isolated test window was created."
        make new tab at end of tabs of w with properties {URL:marker & "-2"}
        make new tab at end of tabs of w with properties {URL:marker & "-3"}
        set current tab of w to tab 2 of w
        set bounds of w to {-1070, 50, -10, 1510}
        activate
        return "CONTROL_WINDOW_ID=" & (id of w) & " OWNED_TABS=" & (count of tabs of w)
    end tell
end run
APPLESCRIPT
/tmp/safari-animation.9WaCQ7/drag inspect 62812