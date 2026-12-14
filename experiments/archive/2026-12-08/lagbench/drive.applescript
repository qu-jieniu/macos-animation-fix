on run argv
  set n to (item 1 of argv) as integer
  tell application "Safari"
    set w to window id (item 2 of argv as integer)
    repeat with i from 1 to n
      if i mod 2 = 0 then
        set bounds of w to {-1060, 0, -60, 1500}
      else
        set bounds of w to {-1060, 0, -360, 1100}
      end if
      delay 0.12
    end repeat
    repeat with i from 1 to n
      set current tab of w to tab (1 + (i mod 2)) of w
      delay 0.12
    end repeat
  end tell
end run
