on run argv
    set ownedPID to (item 1 of argv) as integer
    with timeout of 15 seconds
        tell application "System Events"
            set ownedProcess to first application process whose unix id is ownedPID
            tell ownedProcess
                set w to window "Untitled – Next Recording"
                set recordButtons to buttons of toolbar 1 of w whose description is "Record"
                if (count of recordButtons) is not 1 then error "Prepared Record control unavailable"
                click item 1 of recordButtons
                delay 0.2
                set w to front window
                set stopButtons to buttons of toolbar 1 of w whose description is "Stop"
                if (count of stopButtons) is not 1 then error "Recording did not start"
                return "GUI_RECORDING_ACTIVE: " & (name of w as text)
            end tell
        end tell
    end timeout
end run
