#!/bin/bash
# Plays or watches over one TCP connection and prints every server line.
# Usage: play.sh play|watch host port
exec 3<>"/dev/tcp/$2/$3" || exit 7
shots=("45 60" "52 68" "60 75" "38 62"); n=0
[ "$1" = watch ] && printf 'WATCH\n' >&3
while IFS= read -r -t 20 line <&3; do
    line="${line%$'\r'}"; printf '%s\n' "$line"
    case "$1 $line" in
        "play HELLO"*) printf 'PLAY\n' >&3 ;;
        "play TURN 1")
            if [ $n -lt ${#shots[@]} ]; then printf 'FIRE %s\n' "${shots[$n]}" >&3; n=$((n + 1))
            else printf 'QUIT\n' >&3; fi ;;
    esac
done
