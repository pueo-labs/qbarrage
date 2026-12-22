#!/bin/sh
# Makes a private CA, the host's certificate and one folder per friend.
#   make-certs.sh HOSTNAME FRIEND...   start, in an empty private folder
#   make-certs.sh --add FRIEND...      later, in the same folder
# Give each friend their own folder. DAYS=n changes the 30-day lifetime.
set -eu
umask 077
export MSYS_NO_PATHCONV=1 # Git for Windows would rewrite "/CN=..." as a path
days="${DAYS:-30}"
die() { echo "make-certs: $1" >&2; exit 1; }
issue() { # file, subject, extensions
    openssl req -new -newkey ed25519 -nodes -keyout "$1.key" -subj "/CN=$2" -out "$1.csr"
    printf '%s\n' "$3" > "$1.ext"
    openssl x509 -req -in "$1.csr" -CA ca.pem -CAkey ca.key -days "$days" -extfile "$1.ext" -out "$1.pem"
    rm -f "$1.csr" "$1.ext"
}
[ $# -ge 2 ] || die "usage: make-certs.sh HOSTNAME FRIEND... | --add FRIEND..."
first="$1"; shift
# Check every name before writing anything
seen=" "
for friend in "$@"; do
    case "$friend" in ''|-*|*[!A-Za-z0-9_-]*) die "use letters, digits, - and _ in a friend's name: '$friend'" ;; esac
    case "$seen" in *" $friend "*) die "$friend is listed twice" ;; esac
    [ ! -e "$friend" ] || die "$friend already exists here"
    seen="$seen$friend "
done
if [ "$first" = --add ]; then
    [ -f ca.key ] && [ -f ca.pem ] || die "no CA in this folder, start with a host name"
else
    case "$first" in ''|-*|*[!A-Za-z0-9.-]*) die "not a host name: '$first'" ;; esac
    for f in ca.key ca.pem host.key host.pem; do
        [ ! -e "$f" ] || die "$f exists; a new CA would lock every friend out. Use --add, or an empty folder"
    done
    openssl req -x509 -newkey ed25519 -nodes -keyout ca.key -subj "/CN=qbarrage private CA" -days "$days" -out ca.pem
    issue host "$first" "subjectAltName=DNS:$first
extendedKeyUsage=serverAuth"
fi
for friend in "$@"; do
    mkdir "$friend"
    issue "$friend/friend" "$friend" "extendedKeyUsage=clientAuth"
    cp ca.pem "$friend/ca.pem"
done
