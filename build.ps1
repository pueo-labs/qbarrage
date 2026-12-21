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

# The compiler keeps each scratch object (internal/temp*/qbx.o) between runs
# and lets make compare timestamps, so back-to-back compiles can link the
# previous program (QB64-Phoenix-Edition/QB64pe issue 848). Dropping the
# objects before every batch forces a real compile.
$Qb64pe = (Resolve-Path (Get-Command $Qb64pe).Source).Path
$Qb64peDir = Split-Path -Parent $Qb64pe
$Jobs = if ($env:JOBS) { [int]$env:JOBS } else { 4 }

# Compiles source/output pairs, at most $Jobs at a time. The compiler takes an
# exclusive lock on a scratch folder per process, so a batch is safe.
function Invoke-CompileAll {
    param([string[][]]$Pairs)
    for ($i = 0; $i -lt $Pairs.Count; $i += $Jobs) {
        Remove-Item "$Qb64peDir\internal\temp*\qbx.o" -Force -ErrorAction SilentlyContinue
        $last = [Math]::Min($i + $Jobs, $Pairs.Count) - 1
        $running = foreach ($pair in $Pairs[$i..$last]) {
            $src, $out = $pair
            Write-Host "[build] $src -> $out"
            Remove-Item "$RootDir\$out" -Force -ErrorAction SilentlyContinue
            $proc = Start-Process -FilePath $Qb64pe -PassThru -NoNewWindow `
                -ArgumentList "-x -w `"$RootDir\$src`" -o `"$RootDir\$out`"" `
                -RedirectStandardOutput "$RootDir\$out.log" -RedirectStandardError "$RootDir\$out.err.log"
            $null = $proc.Handle  # keeps ExitCode readable after exit
            [pscustomobject]@{ Proc = $proc; Out = $out }
        }
        foreach ($job in $running) {
            $job.Proc.WaitForExit()
            if ($job.Proc.ExitCode -ne 0 -or -not (Test-Path "$RootDir\$($job.Out)")) {
                Get-Content "$RootDir\$($job.Out).log", "$RootDir\$($job.Out).err.log" | Write-Host
                throw "Compile failed for $($job.Out) (exit $($job.Proc.ExitCode))"
            }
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
Invoke-CompileAll @(
    @("AUDIT.BAS", "build\audit.exe"),
    @("PROOF.BAS", "build\proof.exe"),
    @("QBARRAGE.BAS", "build\qbarrage.exe"),
    @("NETPLAY.BAS", "build\netplay.exe"),
    @("test\test_ballistics.bas", "build\test_ballistics.exe"),
    @("test\test_ai.bas", "build\test_ai.exe"),
    @("test\test_collision.bas", "build\test_collision.exe")
)

Write-Host "=== Wave 1: Language-rule auditor ==="
Invoke-Check "$RootDir\build\audit.exe"
foreach ($fix in @("bad_declare", "bad_include", "bad_clib", "bad_socket", "bad_width", "bad_nonbas", "bad_http")) {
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

Write-Host "=== Wave 4: Magazine listing typesetter ==="
Invoke-Check node @("$RootDir\tools\typeset\typeset.mjs", "--verify", $Proof)

Write-Host "=== Wave 11: Recovery guide ==="
Invoke-Check node @("$RootDir\test\test_proof.mjs", $Proof)

Write-Host "=== Wave 5: NETPLAY network chapter ==="
Invoke-Check node @("$RootDir\test\test_netplay.mjs", "$RootDir\build\netplay.exe")

Write-Host "=== ALL CHECKS PASSED ==="
