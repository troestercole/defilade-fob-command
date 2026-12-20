# Installs the mod, then runs its tests inside the real game without a window.
# Takes about a minute. The test mod is removed from the game afterwards.
param([string]$Game = 'C:\Program Files (x86)\Steam\steamapps\common\Defilade')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
& "$PSScriptRoot\install.ps1" -Game $Game

$test = "$Game\mods\fob_command_test"
$out = "$env:TEMP\fob_command_test.out"
$err = "$env:TEMP\fob_command_test.err"
if (Test-Path $test) { Remove-Item $test -Recurse -Force -Confirm:$false }
Copy-Item "$root\tests\fob_command_test" $test -Recurse
$clock = [Diagnostics.Stopwatch]::StartNew()
try {
    $run = Start-Process "$Game\Defilade.exe" -ArgumentList '--headless' -WorkingDirectory $Game -WindowStyle Hidden -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    # The game can linger while closing, so stop waiting soon after the tests report.
    while (-not $run.HasExited -and $clock.Elapsed.TotalSeconds -lt 90) {
        Start-Sleep -Milliseconds 500
        if (Select-String -Path $out -Pattern 'TESTS DONE' -Quiet) { $run.WaitForExit(8000) | Out-Null; break }
    }
    if (-not $run.HasExited) { Stop-Process -Id $run.Id -Force -Confirm:$false; $run.WaitForExit(5000) | Out-Null }
} finally {
    Remove-Item $test -Recurse -Force -Confirm:$false
}

$lines = Get-Content $out, $err
$problems = $lines | Select-String -Pattern '\] FAIL |SCRIPT ERROR|Parse Error|Compile error|\[ERROR\]'
$problems | ForEach-Object Line
"Passed: $(($lines | Select-String '\] PASS ').Count) in $([int]$clock.Elapsed.TotalSeconds) s"
if ($problems -or -not ($lines | Select-String 'TESTS DONE failed=0' -Quiet)) { "FAILED. Full output: $out"; exit 1 }
'All tests passed'
