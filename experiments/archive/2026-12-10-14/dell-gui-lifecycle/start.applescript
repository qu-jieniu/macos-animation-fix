on run argv
    set ownedPID to (item 1 of argv) as integer
    with timeout of 180 seconds
        tell application "System Events"
            activate
            set decision to display dialog "Ready for the actual last-night GUI procedure? Click Start, then test the Dell calendar animation immediately. Animation Hitches will record for about 43 seconds, then stop while Instruments remains open. A storage watchdog may abort the test; the app closes automatically after three minutes." with title "Dell: actual Instruments test" buttons {"Cancel", "Start"} default button "Start" cancel button "Cancel" giving up after 120
            if gave up of decision then error "Start dialog expired; no recording started" number -128
            set ownedProcess to first application process whose unix id is ownedPID
            tell ownedProcess
                set frontmost to true
                set w to window "Untitled – Next Recording"
                set recordButtons to buttons of toolbar 1 of w whose description is "Record"
                if (count of recordButtons) is not 1 then error "Prepared Record control unavailable"
                click item 1 of recordButtons
                delay 0.2
                set w to front window
                set stopButtons to buttons of toolbar 1 of w whose description is "Stop"
                if (count of stopButtons) is not 1 then error "Recording did not start"
                return "GUI_RECORDING_ACTIVE: " & (name of w as text) & "; PID=" & ownedPID
            end tell
        end tell
    end timeout
end run
