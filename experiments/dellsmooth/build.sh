#!/bin/bash
set -euo pipefail

SOURCE_DIR="$(cd "$(dirname "$0")" && pwd)"
usage() {
    printf 'Usage: %s [output-directory]\n' "$0"
    printf 'Build the recovered DellSmooth app, CLI symlink, and LaunchAgent plist.\n'
    printf 'Does not install, launch, enable a service, or request capture permission.\n'
    printf 'Existing output artifacts are never overwritten.\n'
}
case "${1:-}" in
    -h|--help) usage; exit 0 ;;
esac
if [ "$#" -gt 1 ]; then usage >&2; exit 2; fi

OUTPUT="${1:-$SOURCE_DIR/../build/dellsmooth}"
mkdir -p "$OUTPUT"
OUTPUT="$(cd "$OUTPUT" && pwd)"
APP="$OUTPUT/DellSmooth.app"
CLI="$OUTPUT/dellsmooth"
AGENT="$OUTPUT/local.jieniu.DellSmooth.plist"
for artifact in "$APP" "$CLI" "$AGENT" "$OUTPUT/logs"; do
    if [ -e "$artifact" ] || [ -L "$artifact" ]; then
        printf 'Refusing to overwrite existing artifact: %s\nChoose a fresh output directory.\n' "$artifact" >&2
        exit 1
    fi
done

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
/usr/bin/xcrun swiftc "$SOURCE_DIR/main.swift" \
    -swift-version 5 -O \
    -target "$(uname -m)-apple-macos13.0" \
    -framework AppKit -framework Foundation -framework CoreGraphics \
    -framework CoreVideo -framework ScreenCaptureKit -framework CoreMedia \
    -o "$APP/Contents/MacOS/DellSmooth"
cp "$SOURCE_DIR/Info.plist" "$APP/Contents/Info.plist"
cp "$SOURCE_DIR/main.swift" "$APP/Contents/Resources/main.swift"
/usr/bin/codesign --force --sign - "$APP"
ln -s "DellSmooth.app/Contents/MacOS/DellSmooth" "$CLI"

cp "$SOURCE_DIR/LaunchAgent.plist.in" "$AGENT"
/usr/bin/plutil -replace ProgramArguments.0 -string "$APP/Contents/MacOS/DellSmooth" "$AGENT"
/usr/bin/plutil -replace StandardOutPath -string "$OUTPUT/logs/stdout.log" "$AGENT"
/usr/bin/plutil -replace StandardErrorPath -string "$OUTPUT/logs/stderr.log" "$AGENT"
mkdir -p "$OUTPUT/logs"
chmod 700 "$OUTPUT/logs"
/usr/bin/plutil -lint "$APP/Contents/Info.plist" "$AGENT"
printf 'Built app: %s\nCLI: %s\nUnloaded LaunchAgent: %s\n' "$APP" "$CLI" "$AGENT"
