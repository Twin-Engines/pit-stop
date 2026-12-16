<#
.SYNOPSIS
  Restore test: import the newest WSL2 export under a test name, time it, check it, remove it.

.DESCRIPTION
  The real distribution is not touched. The result (date, file, seconds, OK/FAILED)
  is added to restore-tests.csv next to the exports, as evidence for the monthly test.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File C:\TwinEngine\backup\Test-WslRestore.ps1 -Destination D:\Backups\wsl
#>
param(
  [string]$Distro = "Ubuntu",
  [string]$Destination = "D:\Backups\wsl",
  [string]$TestName = "TwinRestoreTest"
)

$ErrorActionPreference = "Stop"
$csv = Join-Path $Destination "restore-tests.csv"
$installDir = Join-Path $Destination "restore-test"

# Windows PowerShell 5.1 turns stderr of a native command into an error when
# $ErrorActionPreference is Stop, so cleanup calls run with Continue.
function Remove-TestDistro {
  [CmdletBinding(SupportsShouldProcess)]
  param()
  $ErrorActionPreference = "Continue"
  if ($PSCmdlet.ShouldProcess($TestName, "Unregister the test WSL distribution")) {
    wsl.exe --unregister $TestName *> $null
    if (Test-Path $installDir) { Remove-Item -Recurse -Force $installDir }
  }
}

$export = Get-ChildItem -Path $Destination -Filter "$Distro-*.vhdx" |
  Sort-Object Name -Descending | Select-Object -First 1
if (-not $export) { throw "no export found in $Destination (run Export-Wsl.ps1 first)" }

$result = "FAILED"
$seconds = 0
try {
  Remove-TestDistro   # leftovers from an earlier test that was interrupted

  Write-Output "importing $($export.Name) as $TestName ..."
  $timer = [Diagnostics.Stopwatch]::StartNew()
  wsl.exe --import $TestName $installDir $export.FullName --vhd
  if ($LASTEXITCODE -ne 0) { throw "wsl --import exited with code $LASTEXITCODE" }
  $timer.Stop()
  $seconds = [int]$timer.Elapsed.TotalSeconds

  # The restored system must start and contain the repository and Docker.
  $check = wsl.exe -d $TestName -- sh -c "grep PRETTY_NAME /etc/os-release && ls -d /home/*/pit-stop && command -v docker"
  if ($LASTEXITCODE -ne 0) { throw "the restored system did not pass the check" }
  Write-Output $check
  $result = "OK"
}
catch {
  Write-Output "FAILED: $($_.Exception.Message)"
}
finally {
  Remove-TestDistro
}

[pscustomobject]@{
  Date    = Get-Date -Format "yyyy-MM-dd HH:mm"
  Export  = $export.Name
  Seconds = $seconds
  Result  = $result
} | Export-Csv -Path $csv -Append -NoTypeInformation

Write-Output ("restore test {0}: {1} s, recorded in {2}" -f $result, $seconds, $csv)
if ($result -ne "OK") { exit 1 }
