on findTransparencyControl()
    tell application "System Events"
        tell process "System Settings"
            if not (exists window 1) then error "Settings window unavailable"
            set nodes to entire contents of window 1
            repeat with elementRef in nodes
                try
                    if role of elementRef is "AXCheckBox" then
                        set labelText to ""
                        try
                            set labelText to (description of elementRef) as text
                        end try
                        if labelText is not "Reduce transparency" then
                            try
                                set labelText to (name of elementRef) as text
                            end try
                        end if
                        if labelText is "Reduce transparency" then return contents of elementRef
                    end if
                end try
            end repeat
        end tell
    end tell
    error "Reduce transparency control unavailable"
end findTransparencyControl

on run argv
    if (count of argv) is not 1 and (count of argv) is not 2 then error "Expected get or set 0/1"
    set modeName to item 1 of argv
    if modeName is not "get" and modeName is not "set" then error "Invalid operation"
    try
        set targetControl to findTransparencyControl()
    on error
        do shell script "/usr/bin/open 'x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Seeing_Display'"
        set targetControl to missing value
        repeat 5 times
            delay 0.4
            try
                set targetControl to findTransparencyControl()
                exit repeat
            end try
        end repeat
        if targetControl is missing value then error "Cannot locate transparency control"
    end try
    tell application "System Events" to set currentValue to (value of targetControl) as integer
    if modeName is "get" then return currentValue
    if (count of argv) is not 2 then error "Expected desired value"
    set desired to (item 2 of argv) as integer
    if desired is not 0 and desired is not 1 then error "Invalid value"
    if currentValue is not desired then
        tell application "System Events" to perform action "AXPress" of targetControl
        repeat 20 times
            delay 0.1
            tell application "System Events" to set currentValue to (value of targetControl) as integer
            if currentValue is desired then exit repeat
        end repeat
    end if
    if currentValue is not desired then error "Transparency control readback mismatch"
    return currentValue
end run
