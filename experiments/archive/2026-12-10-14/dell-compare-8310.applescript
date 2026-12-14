with timeout of 30 seconds
    set reportText to ""
    tell application "System Events" to tell process "Instruments"
        set w to window "Untitled – Next Recording"
        set recordButtons to buttons of toolbar 1 of w whose description is "Record"
        if (count of recordButtons) is not 1 then error "Prepared Record control unavailable"
        click item 1 of recordButtons
    end tell
    try
        set reportText to reportText & (do shell script "/bin/echo '=== DURING RECORDING'; /bin/date '+%Y-%m-%d %H:%M:%S %z'; /usr/bin/ktrace info; /usr/bin/ktrace config | /usr/bin/awk '/^(owner:|kdebug:|kperf:|kpc:)/ || /period = [1-9]|samplers = [1-9]|lazy CPU/'; /usr/bin/powermetrics --samplers gpu_power -i 250 -n 4" with administrator privileges) & linefeed
    on error errorText
        set reportText to reportText & "DURING SNAPSHOT ERROR: " & errorText & linefeed
    end try
    try
        tell application "System Events" to tell process "Instruments"
            set w to window "Untitled – Run 1"
            set stopButtons to buttons of toolbar 1 of w whose description is "Stop"
            if (count of stopButtons) is not 1 then error "Stop control unavailable"
            click item 1 of stopButtons
            set reportText to reportText & "Stop requested" & linefeed
            if exists static text "Analyzing" of group 1 of splitter group 1 of w then
                set reportText to reportText & "GUI phase: analyzing" & linefeed
            end if
        end tell
        set reportText to reportText & (do shell script "/bin/echo '=== AFTER STOP REQUEST'; /bin/date '+%Y-%m-%d %H:%M:%S %z'; /usr/bin/ktrace info; /usr/bin/ktrace config | /usr/bin/awk '/^(owner:|kdebug:|kperf:|kpc:)/ || /period = [1-9]|samplers = [1-9]|lazy CPU/'; /usr/bin/powermetrics --samplers gpu_power -i 250 -n 4" with administrator privileges) & linefeed
    on error errorText
        set reportText to reportText & "POST-STOP SNAPSHOT UNAVAILABLE: " & errorText & linefeed
    end try
    return reportText
end timeout
