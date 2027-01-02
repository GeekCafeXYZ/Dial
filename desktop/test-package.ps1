$ErrorActionPreference = 'Stop'
$archive = Get-ChildItem "$PSScriptRoot/../.build/desktop/Dial-*-Windows-x64.zip" | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$archive) { throw 'Run npm run build first' }
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
try {
    Expand-Archive -LiteralPath $archive.FullName -DestinationPath $testRoot
    $app = Join-Path $testRoot 'Dial/resources/app'
    foreach ($test in @("smoke.cjs","menu-qa.cjs")) {
        Copy-Item "$PSScriptRoot/$test" $app
        $config = Get-Content "$app/package.json" -Raw | ConvertFrom-Json
        $config.main = $test
        $config | ConvertTo-Json | Set-Content -Encoding utf8NoBOM "$app/package.json"
        $proc = Start-Process -FilePath "$testRoot/Dial/Dial.exe" -PassThru
        if (!$proc.WaitForExit(45000)) {
            $proc.Kill($true)
            throw 'Dial startup timed out'
        }
        if ($proc.ExitCode -ne 0) { throw "Startup failed with exit code $($proc.ExitCode)" }
        if ($test -eq 'smoke.cjs') {
            Get-Content "$app/status.json" -Raw -ErrorAction Stop
        } else {
            $report = Get-Content "$testRoot/qa.log" -Raw -ErrorAction Stop
            Write-Output $report
            if (!$report.Contains('sign-in completed')) { throw 'Menu test did not finish' }
        }
    }
} finally {
    if (Test-Path $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
