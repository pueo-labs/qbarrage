$ErrorActionPreference = "Stop"

# Tooling: compiles QB64-PE BASIC programs and runs qbarrage checks on Windows.
$RootDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $RootDir

$Qb64pe = $env:QB64PE
if (-not $Qb64pe) {
    $cmd = Get-Command qb64pe -ErrorAction SilentlyContinue
    if ($cmd) {
        $Qb64pe = $cmd.Source
    } elseif (Test-Path "$RootDir\.agents\toolchain\qb64pe\qb64pe.exe") {
        $Qb64pe = "$RootDir\.agents\toolchain\qb64pe\qb64pe.exe"
    } else {
        throw "qb64pe.exe not found in PATH or .agents\toolchain\qb64pe\qb64pe.exe"
    }
}

New-Item -ItemType Directory -Force -Path "$RootDir\build" | Out-Null

# The compiler keeps its scratch object (internal/temp*/qbx.o) between runs and
# lets make compare timestamps, so back-to-back compiles can link the previous
# program (QB64-Phoenix-Edition/QB64pe issue 848). Dropping the object first
# forces a real compile. Compiles run one at a time on purpose: every compiler
# process shares internal/config, and two that start together can stop each
# other.
$Qb64pe = (Resolve-Path (Get-Command $Qb64pe).Source).Path
$Qb64peDir = Split-Path -Parent $Qb64pe

function Invoke-CompileAll {
    param([string[][]]$Pairs)
    foreach ($pair in $Pairs) {
        $src, $out = $pair
        Write-Host "[build] $src -> $out"
        Remove-Item "$RootDir\$out", "$Qb64peDir\internal\temp*\qbx.o" -Force -ErrorAction SilentlyContinue
        $log = & $Qb64pe -x -w "$RootDir\$src" -o "$RootDir\$out" 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path "$RootDir\$out")) {
            $log | Write-Host
            throw "Compile failed for $src (exit $LASTEXITCODE)"
        }
    }
}

# Runs a check and stops the build if it fails.
function Invoke-Check {
    param([string]$Exe, [string[]]$Arguments = @())
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Check failed: $Exe $Arguments (exit $LASTEXITCODE)" }
}

Write-Host "=== Compile ==="
Invoke-Check "node" @("$RootDir\test\make_game_test.mjs")
Invoke-CompileAll @(
    @("AUDIT.BAS", "build\audit.exe"),
    @("PROOF.BAS", "build\proof.exe"),
    @("STARTER.BAS", "build\starter.exe"),
    @("steps\STEP1.BAS", "build\step1.exe"),
    @("steps\STEP2.BAS", "build\step2.exe"),
    @("steps\STEP3.BAS", "build\step3.exe"),
    @("steps\STEP4.BAS", "build\step4.exe"),
    @("QBARRAGE.BAS", "build\qbarrage.exe"),
    @("NOCARRIER.BAS", "build\nocarrier.exe"),
    @("NETPLAY.BAS", "build\netplay.exe"),
    @("test\test_ballistics.bas", "build\test_ballistics.exe"),
    @("test\test_ai.bas", "build\test_ai.exe"),
    @("test\test_collision.bas", "build\test_collision.exe"),
    @("build\test_game.bas", "build\test_game.exe"),
    @("build\test_starter.bas", "build\test_starter.exe"),
    @("build\test_steps.bas", "build\test_steps.exe"),
    @("build\test_nocarrier.bas", "build\test_nocarrier.exe")
)

Write-Host "=== Wave 1: Language-rule auditor ==="
Invoke-Check "$RootDir\build\audit.exe"
foreach ($fix in @("bad_declare", "bad_include", "bad_included", "bad_clib", "bad_socket", "bad_width", "bad_nonbas", "bad_http")) {
    & "$RootDir\build\audit.exe" "test/audit_fixtures/$fix" | Out-Null
    if ($LASTEXITCODE -eq 0) { throw "AUDIT unexpectedly passed on $fix" }
    Write-Host "[ok] audit caught planted violation: $fix"
}

Write-Host "=== Wave 2: Proofreader ==="
$Proof = "$RootDir\build\proof.exe"
Invoke-Check $Proof @("--selftest")
Invoke-Check $Proof @("--check", "test/proof_fixtures/clean.bas", "test/proof_fixtures/clean.chk")
Invoke-Check $Proof @("--check", "test/proof_fixtures/reformatted.bas", "test/proof_fixtures/clean.chk")
foreach ($typo in @("typo_sub", "typo_swap", "typo_drop_char", "typo_drop_line", "typo_swap_lines")) {
    & $Proof --check "test/proof_fixtures/$typo.bas" "test/proof_fixtures/clean.chk" | Out-Null
    if ($LASTEXITCODE -eq 0) { throw "PROOF missed planted typo: $typo" }
    Write-Host "[ok] proofreader caught planted typo: $typo"
}

Write-Host "=== Wave 3: Physics and AI tests ==="
Invoke-Check "$RootDir\build\test_ballistics.exe"
Invoke-Check "$RootDir\build\test_ai.exe"
Invoke-Check "$RootDir\build\test_collision.exe"
Invoke-Check "$RootDir\build\test_game.exe"
Invoke-Check "$RootDir\build\test_starter.exe"
Invoke-Check "$RootDir\build\test_steps.exe"

# Runs in build\ because it writes and damages a save file of its own
Write-Host "=== Wave 22: NO CARRIER, every fight and whole nights ==="
Push-Location "$RootDir\build"
try { Invoke-Check "$RootDir\build\test_nocarrier.exe" } finally { Pop-Location }

Write-Host "=== Wave 4: Magazine listing typesetter ==="
Invoke-Check node @("$RootDir\tools\typeset\typeset.mjs", "--verify", $Proof)

Write-Host "=== Wave 11: Recovery guide ==="
Invoke-Check node @("$RootDir\test\test_proof.mjs", $Proof)

Write-Host "=== Wave 5: NETPLAY network chapter ==="
Invoke-Check node @("$RootDir\test\test_netplay.mjs", "$RootDir\build\netplay.exe")
Invoke-Check node @("$RootDir\test\test_client.mjs", "$RootDir\build\netplay.exe")

Write-Host "=== ALL CHECKS PASSED ==="
