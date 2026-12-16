#!/bin/bash
set -eu
cd "$(dirname "$0")"
id=local.luckysuzhan.VoltBell
dir="/Applications/VoltBell.app"
plist="$HOME/Library/LaunchAgents/$id.plist"
domain="gui/$(id -u)"
if [[ -d "$dir" ]]; then
    case "$(defaults read "$dir/Contents/Info.plist" CFBundleIdentifier)" in
        "$id"|local.luckysuzhan.voltbell.macos) ;;
        *) exit 1 ;;
    esac
fi
if [[ ${1:-} != uninstall ]]; then bash build.sh; fi
launchctl bootout "$domain/$id" 2>/dev/null || true
pkill -f "^$dir/Contents/MacOS/VoltBell$" 2>/dev/null || true
if [[ ${1:-} == uninstall ]]; then
    rm -f "$plist"
    rm -rf "$dir"
    defaults delete "$id" 2>/dev/null || true
    exit
fi
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -f "$dir/Contents/Resources/Ocean-"{0,2,3,4}.wav
ditto build/VoltBell.app "$dir"
touch "$dir"
codesign --verify --strict "$dir"
reg=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$reg" -u "$PWD/build/VoltBell.app" || true
"$reg" -f "$dir" || true
if [[ ${1:-} == update && ! -f "$plist" ]]; then open "$dir"; exit; fi
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$id</string>
<key>ProgramArguments</key><array><string>$dir/Contents/MacOS/VoltBell</string><string>--background</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
</dict></plist>
PLIST
plutil -lint "$plist"
launchctl bootstrap "$domain" "$plist"
