D=/tmp/dell-native-trace.YGKlto
mkdir -p "$D"; chmod 700 "$D"
cat > "$D/ab.command" <<'EOF'
#!/bin/bash
D=/tmp/dell-native-trace.YGKlto
B=/Applications/BetterDisplay.app/Contents/MacOS/BetterDisplay
echo "START $(date '+%H:%M:%S')"
sudo -v || exit 1
echo "--- A: Dell normal mode ---"
"$B" set -tagID=22 -displayModeNumber=44 >/dev/null 2>&1; sleep 3
sudo spindump 181 5 10 -file "$D/A-normal.txt"; grep -m1 'CPU Time' "$D/A-normal.txt" | sed 's/^/A /'
echo "--- B: Dell at 720x1280 HiDPI ---"
"$B" set -tagID=22 -displayModeNumber=21 >/dev/null 2>&1; sleep 3
sudo spindump 181 5 10 -file "$D/B-low.txt"; grep -m1 'CPU Time' "$D/B-low.txt" | sed 's/^/B /'
echo "--- C: Dell normal mode again ---"
"$B" set -tagID=22 -displayModeNumber=44 >/dev/null 2>&1; sleep 3
sudo spindump 181 5 10 -file "$D/C-normal.txt"; grep -m1 'CPU Time' "$D/C-normal.txt" | sed 's/^/C /'
"$B" set -tagID=22 -placement=-1080x0 >/dev/null 2>&1
echo "END $(date '+%H:%M:%S') mode=$("$B" get -tagID=22 -displayModeNumber 2>/dev/null | head -1 | cut -c1-40)"
EOF
chmod 700 "$D/ab.command"
rm -f "$D"/A-normal.txt "$D"/B-low.txt "$D"/C-normal.txt
open -a Terminal "$D/ab.command"
sleep 3
pgrep -lf 'ab.command|sudo -v' | grep -v pgrep | cut -c1-100