/usr/bin/osascript - "$(/usr/bin/id -u)" "$(/usr/bin/id -g)" <<'APPLESCRIPT'
on run argv
    set ownerSpec to (item 1 of argv) & ":" & (item 2 of argv)
    set diagnosticCommand to "umask 077; D=$(/usr/bin/mktemp -d /private/tmp/safari-root-diagnostic.XXXXXX) || exit 1; /usr/bin/sample 181 15 20 -file \"$D/windowserver.sample.txt\" >\"$D/windowserver-sampler.log\" 2>&1 & S=$!; /usr/bin/powermetrics --samplers gpu_power,thermal --sample-rate 200 --sample-count 75 >\"$D/gpu-power.txt\" 2>&1 & G=$!; wait \"$S\"; SS=$?; wait \"$G\"; GS=$?; /usr/sbin/chown -R " & quoted form of ownerSpec & " \"$D\"; printf 'ROOT_DIAGNOSTIC_DIRECTORY=%s\\nWINDOWSERVER_SAMPLE_STATUS=%s\\nGPU_SAMPLE_STATUS=%s\\n' \"$D\" \"$SS\" \"$GS\""
    return do shell script diagnosticCommand with administrator privileges
end run
APPLESCRIPT