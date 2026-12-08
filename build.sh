#!/usr/bin/env bash
set -euo pipefail

# Tooling: compiles QB64-PE BASIC programs and runs qbarrage checks.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

QB64PE="${QB64PE:-qb64pe}"
if ! command -v "$QB64PE" >/dev/null 2>&1; then
    if [ -x "$ROOT_DIR/.agents/toolchain/qb64pe/qb64pe" ]; then
        QB64PE="$ROOT_DIR/.agents/toolchain/qb64pe/qb64pe"
    else
        echo "ERROR: qb64pe compiler not found in PATH or .agents/toolchain/qb64pe/qb64pe" >&2
        exit 1
    fi
fi

mkdir -p "$ROOT_DIR/build"

compile_bas() {
    local src="$1"
    local out="$2"
    echo "[build] $src -> $out"
    "$QB64PE" -x -w "$ROOT_DIR/$src" -o "$ROOT_DIR/$out"
}

echo "=== Wave 1: Language-rule auditor ==="
compile_bas "AUDIT.BAS" "build/audit"
"$ROOT_DIR/build/audit"

for fix in bad_declare bad_include bad_clib bad_socket bad_width bad_nonbas bad_http; do
    if "$ROOT_DIR/build/audit" "test/audit_fixtures/$fix" >/dev/null 2>&1; then
        echo "ERROR: audit unexpectedly passed on $fix" >&2
        exit 1
    fi
    echo "[ok] audit caught planted violation: $fix"
done

if [ -f "$ROOT_DIR/PROOF.BAS" ]; then
    echo "=== Wave 2: Proofreader ==="
    compile_bas "PROOF.BAS" "build/proof"
    "$ROOT_DIR/build/proof" --selftest
    "$ROOT_DIR/build/proof" --check "test/proof_fixtures/clean.bas" "test/proof_fixtures/clean.chk"
    "$ROOT_DIR/build/proof" --check "test/proof_fixtures/reformatted.bas" "test/proof_fixtures/clean.chk"
    for typo in typo_sub typo_swap typo_drop_char typo_drop_line typo_swap_lines; do
        if "$ROOT_DIR/build/proof" --check "test/proof_fixtures/$typo.bas" "test/proof_fixtures/clean.chk" >/dev/null 2>&1; then
            echo "ERROR: proofreader missed planted typo: $typo" >&2
            exit 1
        fi
        echo "[ok] proofreader caught planted typo: $typo"
    done
fi

if [ -f "$ROOT_DIR/QBARRAGE.BAS" ]; then
    echo "=== Wave 3: QBARRAGE core + physics and AI tests ==="
    compile_bas "QBARRAGE.BAS" "build/qbarrage"
    if [ -f "$ROOT_DIR/test/test_ballistics.bas" ]; then
        compile_bas "test/test_ballistics.bas" "build/test_ballistics"
        "$ROOT_DIR/build/test_ballistics"
    fi
    if [ -f "$ROOT_DIR/test/test_ai.bas" ]; then
        compile_bas "test/test_ai.bas" "build/test_ai"
        "$ROOT_DIR/build/test_ai"
    fi
fi

if [ -f "$ROOT_DIR/tools/typeset/typeset.mjs" ] && [ -f "$ROOT_DIR/QBARRAGE.BAS" ]; then
    echo "=== Wave 4: Magazine listing typesetter ==="
    node "$ROOT_DIR/tools/typeset/typeset.mjs" --verify "$ROOT_DIR/build/proof"
fi

if [ -f "$ROOT_DIR/NETPLAY.BAS" ]; then
    echo "=== Wave 5: NETPLAY network chapter ==="
    compile_bas "NETPLAY.BAS" "build/netplay"
    if [ -f "$ROOT_DIR/test/test_netplay.mjs" ]; then
        node "$ROOT_DIR/test/test_netplay.mjs" "$ROOT_DIR/build/netplay"
    fi
fi

echo "=== ALL CHECKS PASSED ==="
