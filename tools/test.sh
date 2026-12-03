#!/bin/bash
# End-to-end test against a real Resolume Arena on this Mac.
# It launches, quits and KILLS Arena several times and lifts the curtain, so:
# save your work, quit Arena first, and never run this during a show.
# Don't touch Arena while it runs. Takes about 12 minutes. Your settings.txt is put back at the end. The
# uninstall check leaves one "Safety Curtain" folder in the Trash.
#
#   ./build.sh install && tools/test.sh
set -uo pipefail
cd "$(dirname "$0")/.."

APP="/Applications/Resolume Arena/Arena.app"
DEST="$HOME/Documents/Resolume Arena/Extra Effects/Safety Curtain"
SUPPORT="$HOME/Library/Application Support/Safety Curtain"
AGENT="$HOME/Library/LaunchAgents/fyi.cold.safetycurtain.plist"
BOOT=${BOOT_SECONDS:-25}
FAILS=0

[ -d "$APP" ] || { echo "Arena not found at $APP"; exit 2; }
[ -d "$DEST/SafetyCurtain.bundle" ] || { echo "Not installed. Run ./build.sh install"; exit 2; }
if pgrep -xq Arena; then echo "Arena is running. Quit it first."; exit 2; fi
swiftc -O -o build/list-covers tools/list-covers.swift 2>/dev/null || { echo "could not build list-covers"; exit 2; }

up()       { "$DEST/Curtain Up.app/Contents/MacOS/Curtain Up"; sleep 1; }
covers()   { build/list-covers | grep -vc "^Arena	"; }            # covers owned by a helper
incovers() { build/list-covers | grep -c "^Arena	"; }             # fallback covers inside Arena
helpers()  { pgrep -x SafetyCurtainHelper | wc -l | tr -d ' '; }
state()    { [ -f "$SUPPORT/state" ] && echo present || echo absent; }
check()    { if [ "$2" = "$3" ]; then echo "  ok    $1"; else echo "  FAIL  $1 (expected $3, got $2)"; FAILS=$((FAILS+1)); fi; }
launch()   { open -g -a "$APP"; sleep "$BOOT"; }
quit()     { osascript -e 'tell application id "com.resolume.arena" to quit' >/dev/null 2>&1
             for _ in $(seq 1 30); do pgrep -xq Arena || break; sleep 1; done; sleep 2
             # Arena asks before quitting if the composition changed. Nothing after this would mean anything.
             if pgrep -xq Arena; then echo "  STOPPED: Arena would not quit (is it showing a dialog?). Close it and run again."; exit 3; fi; }
hide()     { osascript -e 'tell application "System Events" to set visible of process "Arena" to false' >/dev/null 2>&1; sleep 2; }
unhide()   { osascript -e 'tell application id "com.resolume.arena" to activate' >/dev/null 2>&1; sleep 2; }
crash()    { pkill -9 -x Arena; sleep 3; }
settings() { printf 'stay-minutes-after-quit = %s\nstay-minutes-after-crash = %s\nsurvive-restart = %s\n' "$1" "$2" "$3" > "$DEST/settings.txt"; }
N=$(system_profiler SPDisplaysDataType 2>/dev/null | grep -c "Resolution:"); [ "$N" -ge 1 ] || N=1

cp "$DEST/settings.txt" build/settings.user 2>/dev/null
up; pkill -x SafetyCurtainHelper 2>/dev/null

echo "1. quit with stay-after-quit = 0: curtain lifts at once"
settings 0 60 yes
launch
check "helper running"               "$(helpers)" 1
check "one cover per display"        "$(covers)" "$N"
check "no covers inside Arena"       "$(incovers)" 0
check "login item installed"         "$([ -f "$AGENT" ] && echo yes || echo no)" yes
quit
check "helper gone after quit"       "$(helpers)" 0
check "covers gone after quit"       "$(covers)" 0
check "state cleared"                "$(state)" absent

echo "2. crash holds the curtain; reopening takes over"
launch
crash
check "helper survives the crash"    "$(helpers)" 1
check "covers survive the crash"     "$(covers)" "$N"
launch
check "one helper after reopening"   "$(helpers)" 1
check "covers not stacked"           "$(covers)" "$N"
quit
check "covers gone after quit"       "$(covers)" 0

echo "3. helper killed while Arena runs: fallback covers inside Arena"
launch
pkill -x SafetyCurtainHelper; sleep 3
check "Arena still running"          "$(pgrep -x Arena | wc -l | tr -d ' ')" 1
check "fallback covers in Arena"     "$(incovers)" "$N"
quit
check "fallback covers gone"         "$(incovers)" 0
up

echo "4. hold time runs out"
settings 0 0.1 yes                    # 6 seconds
launch
crash
check "covers held right after crash" "$(covers)" "$N"
sleep 8
check "covers gone after hold time"  "$(covers)" 0
check "state cleared"                "$(state)" absent

echo "5. quit with stay-after-quit = 60: stays black until Curtain Up"
settings 60 60 yes
launch
quit
check "covers stay after quit"       "$(covers)" "$N"
check "state kept"                   "$(state)" present
up
check "Curtain Up lifts it"          "$(covers)" 0
check "state cleared"                "$(state)" absent

echo "6. Curtain Up / Curtain Down while Arena is running"
settings 0 60 yes
launch
up
check "lifted while Arena runs"      "$(covers)" 0
check "Arena unaffected"             "$(pgrep -x Arena | wc -l | tr -d ' ')" 1
open -g "$DEST/Curtain Down.app"; sleep 3
check "dropped again"                "$(covers)" "$N"
check "still exactly one helper"     "$(helpers)" 1
quit
check "covers gone after quit"       "$(covers)" 0

echo "7. Curtain Down with no Resolume, then Curtain Up"
open -g "$DEST/Curtain Down.app"; sleep 3
check "covers up by hand"            "$(covers)" "$N"
up
check "covers gone"                  "$(covers)" 0

echo "8. after a restart (login item started through launchd)"
echo "$(( $(date +%s) + 600 ))" > "$SUPPORT/state"
launchctl bootout "gui/$(id -u)/fyi.cold.safetycurtain" 2>/dev/null
launchctl bootstrap "gui/$(id -u)" "$AGENT"; sleep 3
check "covers restored at login"     "$(covers)" "$N"
up
check "Curtain Up lifts it"          "$(covers)" 0
echo "$(( $(date +%s) - 10 ))" > "$SUPPORT/state"
launchctl kickstart "gui/$(id -u)/fyi.cold.safetycurtain"; sleep 2
check "expired state: nothing shown" "$(covers)" 0
check "expired state cleared"        "$(state)" absent
launchctl bootout "gui/$(id -u)/fyi.cold.safetycurtain" 2>/dev/null

echo "9. survive-restart = no removes the login item"
settings 0 0 no
launch; quit
check "login item removed"           "$([ -f "$AGENT" ] && echo yes || echo no)" no

echo "10. enabled = no: Resolume opens with the normal desktop"
settings 0 60 yes; echo "enabled = no" >> "$DEST/settings.txt"
launch
check "Arena running"                "$(pgrep -x Arena | wc -l | tr -d ' ')" 1
check "no helper"                    "$(helpers)" 0
check "no covers"                    "$(covers)" 0
check "no covers inside Arena"       "$(incovers)" 0
quit

echo "11. hiding Arena (Cmd-H) five times leaves the curtain down"
settings 0 60 yes
launch
for i in 1 2 3 4 5; do
  hide;   check "covers while hidden ($i)"    "$(covers)" "$N"
  unhide; check "covers after unhiding ($i)"  "$(covers)" "$N"
done
check "still one helper"             "$(helpers)" 1
quit

echo "12. the app: switch off and on, uninstall, install"
APPBIN="build/Safety Curtain.app/Contents/MacOS/Safety Curtain"
AVENUE="$HOME/Documents/Resolume Avenue/Extra Effects/Safety Curtain"
AVENUE_BEFORE=$([ -d "$AVENUE" ] && echo yes || echo no)
settings 0 60 yes
"$APPBIN" --disable
check "switching off writes the setting" "$(grep -c '^enabled = no' "$DEST/settings.txt")" 1
"$APPBIN" --enable
check "switching on writes the setting"  "$(grep -c '^enabled = yes' "$DEST/settings.txt")" 1
launch
check "covers after switching on"    "$(covers)" "$N"
quit
"$APPBIN" --uninstall
check "plugin folder removed"        "$([ -d "$DEST" ] && echo yes || echo no)" no
check "login item removed"           "$([ -f "$AGENT" ] && echo yes || echo no)" no
check "support folder removed"       "$([ -d "$SUPPORT" ] && echo yes || echo no)" no
launch
check "Arena runs without it"        "$(pgrep -x Arena | wc -l | tr -d ' ')" 1
check "nothing covered"              "$(build/list-covers | wc -l | tr -d ' ')" 0
quit
"$APPBIN" --install
check "plugin folder installed"      "$([ -d "$DEST/SafetyCurtain.bundle" ] && echo yes || echo no)" yes
launch
check "covers after install"         "$(covers)" "$N"
quit
up
# The app installs for every Resolume product it finds; undo Avenue if it wasn't there before.
[ "$AVENUE_BEFORE" = no ] && [ -d "$AVENUE" ] && mv "$AVENUE" "build/avenue-install-from-test"

[ -f build/settings.user ] && cp build/settings.user "$DEST/settings.txt" || cp settings.txt "$DEST/settings.txt"
up
echo
if [ "$FAILS" = 0 ]; then echo "ALL PASSED"; else echo "$FAILS CHECK(S) FAILED"; fi
exit "$FAILS"
