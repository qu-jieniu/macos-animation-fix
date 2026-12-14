on run argv
    set ownedPID to (item 1 of argv) as integer
    with timeout of 15 seconds
        tell application "System Events"
            set ownedProcess to first application process whose unix id is ownedPID
            tell ownedProcess
                set w to window "Untitled – Run 1"
                set stopButtons to buttons of toolbar 1 of w whose description is "Stop"
                if (count of stopButtons) is not 1 then error "Stop control unavailable"
                click item 1 of stopButtons
                delay 0.2
                if exists static text "Analyzing" of group 1 of splitter group 1 of w then
                    return "GUI_STOP_REQUESTED; phase=analyzing; Instruments left open"
                end if
                return "GUI_STOP_REQUESTED; Instruments left open; analysis overlay not observed"
            end tell
        end tell
    end timeout
end run
