#!/bin/sh
# Makes a private CA and one certificate each for the host and one friend.
# Usage: make-certs.sh HOSTNAME [days]   (run in an empty private folder)
set -eu
umask 077
name="$1"; days="${2:-30}"
issue() { # file, subject, extensions
    openssl req -new -newkey ed25519 -nodes -keyout "$1.key" -subj "/CN=$2" -out "$1.csr"
    printf '%s\n' "$3" > "$1.ext"
    openssl x509 -req -in "$1.csr" -CA ca.pem -CAkey ca.key -days "$days" -extfile "$1.ext" -out "$1.pem"
    rm -f "$1.csr" "$1.ext"
}
openssl req -x509 -newkey ed25519 -nodes -keyout ca.key -subj "/CN=qbarrage private CA" -days "$days" -out ca.pem
issue host "$name" "subjectAltName=DNS:$name
extendedKeyUsage=serverAuth"
issue friend friend "extendedKeyUsage=clientAuth"
