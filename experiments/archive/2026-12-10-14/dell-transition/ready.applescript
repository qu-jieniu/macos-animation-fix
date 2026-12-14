with timeout of 180 seconds
    tell application "System Events"
        activate
        set decision to display dialog "Ready for a measured 20-second Dell test? After Start, approve the administrator prompt for read-only power telemetry. Then there are five seconds of baseline before Animation Hitches starts recording. Test the Dell calendar animation throughout and note whether it starts smooth then becomes laggy. The app closes automatically after the test or if the storage watchdog trips." with title "Dell transition measurement" buttons {"Cancel", "Start"} default button "Start" cancel button "Cancel" giving up after 120
        if gave up of decision then error "Readiness dialog expired; no recording started" number -128
    end tell
end timeout
return "USER_READY"
