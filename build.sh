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

# The compiler keeps its scratch object (internal/temp*/qbx.o) between runs and
# lets make compare timestamps. Apple's make compares whole seconds, so
# back-to-back compiles can link the previous program
# (QB64-Phoenix-Edition/QB64pe issue 848). Dropping the object first forces a
# real compile. Compiles run one at a time on purpose: every compiler process
# shares internal/config, and two that start together can stop each other.
QB64PE_DIR="$(cd "$(dirname "$(command -v "$QB64PE")")" && pwd)"

compile_all() {
    local pair src out
    for pair in "$@"; do
        src="${pair% *}"; out="${pair#* }"
        echo "[build] $src -> $out"
        rm -f "$ROOT_DIR/$out" "$QB64PE_DIR"/internal/temp*/qbx.o
        if ! "$QB64PE" -x -w "$ROOT_DIR/$src" -o "$ROOT_DIR/$out" >"$ROOT_DIR/build/compile.log" 2>&1 ||
            [ ! -x "$ROOT_DIR/$out" ]; then
            cat "$ROOT_DIR/build/compile.log" >&2
            echo "ERROR: compile failed for $src" >&2
            exit 1
        fi
    done
}

echo "=== Compile ==="
node "$ROOT_DIR/test/make_game_test.mjs"
compile_all \
    "AUDIT.BAS build/audit" \
    "PROOF.BAS build/proof" \
    "STARTER.BAS build/starter" \
    "steps/STEP1.BAS build/step1" \
    "steps/STEP2.BAS build/step2" \
    "steps/STEP3.BAS build/step3" \
    "steps/STEP4.BAS build/step4" \
    "QBARRAGE.BAS build/qbarrage" \
    "NOCARRIER.BAS build/nocarrier" \
    "NETPLAY.BAS build/netplay" \
    "test/test_ballistics.bas build/test_ballistics" \
    "test/test_ai.bas build/test_ai" \
    "test/test_collision.bas build/test_collision" \
    "build/test_game.bas build/test_game" \
    "build/test_starter.bas build/test_starter" \
    "build/test_fractional.bas build/test_fractional" \
    "build/test_step1.bas build/test_step1" \
    "build/test_step2.bas build/test_step2" \
    "build/test_step3.bas build/test_step3" \
    "build/test_step4.bas build/test_step4" \
    "build/test_steps.bas build/test_steps" \
    "build/test_nocarrier.bas build/test_nocarrier"

echo "=== Wave 1: Language-rule auditor ==="
"$ROOT_DIR/build/audit"

for fix in bad_declare bad_include bad_included bad_clib bad_socket bad_width bad_nonbas bad_http; do
    if "$ROOT_DIR/build/audit" "test/audit_fixtures/$fix" >/dev/null 2>&1; then
        echo "ERROR: audit unexpectedly passed on $fix" >&2
        exit 1
    fi
    echo "[ok] audit caught planted violation: $fix"
done

echo "=== Wave 2: Proofreader ==="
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

echo "=== Wave 3: Physics and AI tests ==="
"$ROOT_DIR/build/test_ballistics"
"$ROOT_DIR/build/test_ai"
"$ROOT_DIR/build/test_collision"
"$ROOT_DIR/build/test_game"
"$ROOT_DIR/build/test_starter"
"$ROOT_DIR/build/test_step1"
"$ROOT_DIR/build/test_step2"
"$ROOT_DIR/build/test_step3"
"$ROOT_DIR/build/test_step4"
"$ROOT_DIR/build/test_steps"

# Runs in build/ because it writes and damages a save file of its own
echo "=== Wave 22: NO CARRIER, every fight and whole nights ==="
(cd "$ROOT_DIR/build" && ./test_nocarrier)

echo "=== Wave 4: Magazine listing typesetter ==="
node "$ROOT_DIR/tools/typeset/typeset.mjs" --verify "$ROOT_DIR/build/proof"

echo "=== Wave 11: Recovery guide ==="
node "$ROOT_DIR/test/test_proof.mjs" "$ROOT_DIR/build/proof"

echo "=== Wave 5: NETPLAY network chapter ==="
node "$ROOT_DIR/test/test_netplay.mjs" "$ROOT_DIR/build/netplay"
node "$ROOT_DIR/test/test_client.mjs" "$ROOT_DIR/build/netplay"

if command -v Xvfb >/dev/null 2>&1 && command -v xdotool >/dev/null 2>&1; then
    echo "=== Real window ==="
    bash "$ROOT_DIR/test/test_window.sh" "$ROOT_DIR/build/qbarrage" "$ROOT_DIR/build/starter" "$ROOT_DIR/build/step4" "$ROOT_DIR/build/nocarrier"
else
    echo "=== Real window: skipped (needs Xvfb and xdotool) ==="
fi

echo "=== ALL CHECKS PASSED ==="
