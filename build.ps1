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

function Invoke-CompileBas {
    param([string]$Src, [string]$Out)
    Write-Host "[build] $Src -> $Out"
    & $Qb64pe -x -w "$RootDir\$Src" -o "$RootDir\$Out"
    if ($LASTEXITCODE -ne 0) { throw "Compile failed for $Src (exit $LASTEXITCODE)" }
}

Write-Host "=== Wave 1: Language-rule auditor ==="
Invoke-CompileBas "AUDIT.BAS" "build\audit.exe"
& "$RootDir\build\audit.exe"
if ($LASTEXITCODE -ne 0) { throw "AUDIT failed on repository tree" }

foreach ($fix in @("bad_declare", "bad_include", "bad_clib", "bad_socket", "bad_width", "bad_nonbas", "bad_http")) {
    & "$RootDir\build\audit.exe" "test/audit_fixtures/$fix" | Out-Null
    if ($LASTEXITCODE -eq 0) { throw "AUDIT unexpectedly passed on $fix" }
    Write-Host "[ok] audit caught planted violation: $fix"
}

if (Test-Path "$RootDir\PROOF.BAS") {
    Write-Host "=== Wave 2: Proofreader ==="
    Invoke-CompileBas "PROOF.BAS" "build\proof.exe"
    & "$RootDir\build\proof.exe" --selftest
    if ($LASTEXITCODE -ne 0) { throw "PROOF self-test failed" }
    & "$RootDir\build\proof.exe" --check "test/proof_fixtures/clean.bas" "test/proof_fixtures/clean.chk"
    if ($LASTEXITCODE -ne 0) { throw "PROOF clean check failed" }
    & "$RootDir\build\proof.exe" --check "test/proof_fixtures/reformatted.bas" "test/proof_fixtures/clean.chk"
    if ($LASTEXITCODE -ne 0) { throw "PROOF reformatted check failed" }
    foreach ($typo in @("typo_sub", "typo_swap", "typo_drop_char", "typo_drop_line", "typo_swap_lines")) {
        & "$RootDir\build\proof.exe" --check "test/proof_fixtures/$typo.bas" "test/proof_fixtures/clean.chk" | Out-Null
        if ($LASTEXITCODE -eq 0) { throw "PROOF missed planted typo: $typo" }
        Write-Host "[ok] proofreader caught planted typo: $typo"
    }
}

if (Test-Path "$RootDir\QBARRAGE.BAS") {
    Write-Host "=== Wave 3: QBARRAGE core + physics and AI tests ==="
    Invoke-CompileBas "QBARRAGE.BAS" "build\qbarrage.exe"
    if (Test-Path "$RootDir\test\test_ballistics.bas") {
        Invoke-CompileBas "test\test_ballistics.bas" "build\test_ballistics.exe"
        & "$RootDir\build\test_ballistics.exe"
        if ($LASTEXITCODE -ne 0) { throw "Ballistics tests failed" }
    }
    if (Test-Path "$RootDir\test\test_ai.bas") {
        Invoke-CompileBas "test\test_ai.bas" "build\test_ai.exe"
        & "$RootDir\build\test_ai.exe"
        if ($LASTEXITCODE -ne 0) { throw "AI tests failed" }
    }
}

if ((Test-Path "$RootDir\tools\typeset\typeset.mjs") -and (Test-Path "$RootDir\QBARRAGE.BAS")) {
    Write-Host "=== Wave 4: Magazine listing typesetter ==="
    & node "$RootDir\tools\typeset\typeset.mjs" --verify "$RootDir\build\proof.exe"
    if ($LASTEXITCODE -ne 0) { throw "Typesetter verification failed" }
}

if (Test-Path "$RootDir\NETPLAY.BAS") {
    Write-Host "=== Wave 5: NETPLAY network chapter ==="
    Invoke-CompileBas "NETPLAY.BAS" "build\netplay.exe"
    if (Test-Path "$RootDir\test\test_netplay.mjs") {
        & node "$RootDir\test\test_netplay.mjs" "$RootDir\build\netplay.exe"
        if ($LASTEXITCODE -ne 0) { throw "NETPLAY protocol tests failed" }
    }
}

Write-Host "=== ALL CHECKS PASSED ==="
