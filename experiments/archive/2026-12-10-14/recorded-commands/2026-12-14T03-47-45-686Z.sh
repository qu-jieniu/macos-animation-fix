D=/tmp/dell-native-trace.YGKlto
mkdir -p "$D"
cat > "$D/capture.command" <<'EOF'
#!/bin/bash
D=/tmp/dell-native-trace.YGKlto
echo "START $(date '+%Y-%m-%d %H:%M:%S')"
sudo sample 181 5 -file "$D/windowserver-sample.txt"
echo "MID $(date '+%Y-%m-%d %H:%M:%S')"
sudo spindump 181 5 10 -file "$D/windowserver-spindump.txt"
echo "END $(date '+%m-%d %H:%M:%S')"
EOF
chmod 700 "$D/capture.command"
open -a Terminal "$D/capture.command"