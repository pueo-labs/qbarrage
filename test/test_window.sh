#!/usr/bin/env bash
# Plays the real game window with real key presses and a mouse drag on a
# virtual screen, then checks what the game wrote to disk.
# Usage: test_window.sh path/to/qbarrage path/to/starter [path/to/step4 [path/to/nocarrier]]
# Needs Xvfb and xdotool, so it runs on Linux only.
set -euo pipefail
GAME="$(realpath "$1")"; STARTER="$(realpath "$2")"
STEP="${3:+$(realpath "$3")}"; STORY="${4:+$(realpath "$4")}"
WORK="$(mktemp -d)"; XPID=""; PID=""
finish() {
    [ -n "$PID" ] && kill "$PID" 2>/dev/null || true
    [ -n "$XPID" ] && kill "$XPID" 2>/dev/null || true
    rm -rf "$WORK"
}
trap finish EXIT
fail() { echo "WINDOW TESTS FAIL: $1" >&2; tail -n 5 "$WORK"/*.err >&2 || true; exit 1; }
until_true() { # seconds, description, command...
    local end=$((SECONDS + $1)) what="$2"; shift 2
    until "$@" >/dev/null 2>&1; do [ $SECONDS -lt $end ] || fail "timeout: $what"; sleep 0.1; done
}
keys() { local k; for k in "$@"; do xdotool key --delay 50 "$k"; sleep 0.08; done; }
open_window() { # title
    until_true 20 "window $1" xdotool search --name "$1"
    WIN="$(xdotool search --name "$1" | tail -n 1)"
    sleep 1; xdotool windowfocus "$WIN"; sleep 0.3
}

exec 3<> "$WORK/display"
# Without -noreset the server restarts when its last client leaves. The first
# xdotool query did that now and then just as the game was connecting.
Xvfb -noreset -displayfd 3 -screen 0 1280x800x24 2>"$WORK/x.err" & XPID=$!
until_true 10 "virtual screen" test -s "$WORK/display"
DISPLAY=":$(tr -d '\n' < "$WORK/display")"; export DISPLAY LIBGL_ALWAYS_SOFTWARE=1

# The settings file belongs next to the program, so run a private copy
cp "$GAME" "$WORK/qbarrage"; cp "$STARTER" "$WORK/starter"; cd "$WORK"
CFG="$WORK/qbarrage.cfg"
./qbarrage --mute 2>game.err & PID=$!
open_window "rooftop floppy duel"
keys e 3 1 4 1 5 Return 1 f p
until_true 5 "settings saved" grep -qx "amber=1" "$CFG"
grep -qx "calm=1" "$CFG" && grep -qx "opponent=0" "$CFG" || fail "settings: $(tr '\n' ' ' < "$CFG")"
echo "[ok] keys reach the title screen; choices are saved at once"

# One long throw by mouse, then every player drops a floppy on their own roof.
# Drops cost the thrower the round, so five rounds end 2 to 3.
keys Return; sleep 0.5
# The help box stops the game and takes the keys; Esc only closes the box
keys h space 9 Escape
eval "$(xdotool getwindowgeometry --shell "$WIN")"
# A right click cancels a drag even if the hand still moves
xdotool mousemove $((X + 200)) $((Y + 200)) mousedown 1; sleep 0.2
xdotool click 3; sleep 0.2; xdotool mousemove $((X + 240)) $((Y + 90)); sleep 0.2
xdotool mouseup 1; sleep 0.3
# Type 45, change your mind, type 30 and throw. Player 2 throws by mouse.
keys 4 5 3 0 Tab 1 0 0 space; sleep 6
xdotool mousemove $((X + 400)) $((Y + 200)) mousedown 1; sleep 0.2
xdotool mousemove $((X + 330)) $((Y + 40)); sleep 0.2; xdotool mouseup 1; sleep 0.5
LOG="$WORK/qbarrage-match-31415.txt"
for _ in $(seq 60); do
    keys 1 Tab 1 space; sleep 0.6; keys l
    [ -s "$LOG" ] && break
done
[ -s "$LOG" ] || fail "no match log after 60 tries"
cat "$LOG"
head -n 1 "$LOG" | grep -q "SEED=31415" || fail "typed seed is not in the log"
grep -Eq "FINAL SCORE P1=(3 P2=[0-2]|[0-2] P2=3)" "$LOG" || fail "final score"
sed -n 3p "$LOG" | grep -q "^R1 P1 ANG=30 PWR=100 " || fail "first throw: help, cancelled drag or retyped number"
sed -n 4p "$LOG" | grep -q "^R1 P2 " || fail "second throw missing"
sed -n 4p "$LOG" | grep -q "ANG=1 PWR=1 \|ANG=45 PWR=55 " && fail "the mouse drag did not throw"
grep -q "ANG=1 PWR=1 " "$LOG" || fail "typed angle and power are not in the log"
echo "[ok] a whole match by mouse and keyboard, saved with its seed and score"

keys Escape; sleep 0.3; keys Escape
until_true 5 "Esc leaves the game" bash -c "! kill -0 $PID"
wait "$PID" || fail "exit code $?"
PID=""
echo "[ok] Esc returns to the title and then quits cleanly"

./starter 2>starter.err & PID=$!
open_window "qbarrage starter"
keys 5 5 Return 7 5 Return; sleep 4
kill -0 "$PID" || fail "the starter stopped"
kill "$PID"; wait "$PID" 2>/dev/null || true; PID=""

if [ -n "$STEP" ]; then
    # The last add-on waits for the player: the Enter after the city number must
    # not throw. If it did, Esc would have to wait for both throws to land.
    cp "$STEP" step4; ./step4 2>step4.err & PID=$!
    open_window "qbarrage starter"
    keys 4 2 Return; sleep 0.7; keys Escape
    until_true 2 "Esc on the first turn: something was thrown" bash -c "! kill -0 $PID"
    # A city number, arrow keys, a throw each, then Esc
    ./step4 2>step4.err & PID=$!
    open_window "qbarrage starter"
    keys 4 2 Return; sleep 0.5; keys Up Up Right Down Left Return; sleep 12
    kill -0 "$PID" || fail "the last add-on stopped"
    [ -z "${SHOT:-}" ] || import -window root "$SHOT"
    keys Escape
    until_true 5 "Esc leaves the last add-on" bash -c "! kill -0 $PID"
    PID=""
    echo "[ok] add-ons: arrow keys aim, the computer answers, Esc quits"
fi

if [ -n "$STORY" ]; then
    # NO CARRIER: change an option, then play the first fight from the title
    # to its end by keyboard. Win or lose, the result has to reach the disk.
    cp "$STORY" nocarrier; SAV="$WORK/nocarrier.sav"
    ./nocarrier --mute 2>nocarrier.err & PID=$!
    open_window "NO CARRIER - 555-0142"
    # Faster than any frame: every key counts, in order, Options opens
    sleep 2; xdotool key --delay 4 Down Down Down Down Return Down; sleep 1; keys Up Return
    saved() { tr -d '\r' < "$SAV" | grep -q "$1"; } # BASIC ends lines with CR LF
    until_true 20 "option saved" saved "^amber=1$"
    saved "^sound=1$" || fail "--mute must not be remembered"
    sleep 1; keys Escape; sleep 1; keys Up Up Up Up Return; sleep 1
    keys Escape; sleep 1; keys Escape; sleep 1.5; keys Escape; sleep 1; keys Return; sleep 1
    keys Up Up 2; xdotool keydown f
    for _ in $(seq 240); do
        keys Return; sleep 0.4
        saved "^stage=2$\|^tries=1$" && break
    done
    xdotool keyup f
    saved "^stage=2$\|^tries=1$" || fail "the first fight never ended: $(tr '\n' ' ' < "$SAV")"
    kill -0 "$PID" || fail "NO CARRIER stopped"
    # From wherever it is now: skip the scene, or pause and hang up, or quit
    for _ in $(seq 12); do
        keys Escape Up Return; sleep 1; kill -0 "$PID" 2>/dev/null || break
        keys Escape Return; sleep 1; kill -0 "$PID" 2>/dev/null || break
    done
    until_true 5 "NO CARRIER quits" bash -c "! kill -0 $PID"
    wait "$PID" || fail "NO CARRIER exit code $?"
    PID=""
    echo "[ok] NO CARRIER: options, story, a whole fight and quitting by keyboard"
fi
echo "WINDOW TESTS PASS"
