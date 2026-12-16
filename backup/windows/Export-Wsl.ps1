<#
.SYNOPSIS
  Weekly export of the WSL2 distribution to the HDD, keeping the newest exports.

.DESCRIPTION
  Stops the distribution (the cluster pauses for a few minutes), exports it as a
  .vhdx file, deletes old exports beyond -Keep, and starts the distribution again.
  Run by the "Twin WSL weekly export" scheduled task (see Install-Tasks.ps1).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File C:\TwinEngine\backup\Export-Wsl.ps1 -Distro Ubuntu -Destination D:\Backups\wsl
#>
param(
  [string]$Distro = "Ubuntu",
  [string]$Destination = "D:\Backups\wsl",
  [int]$Keep = 4
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force -Path $Destination | Out-Null
$log = Join-Path $Destination "export.log"

function Write-BackupLog([string]$Message) {
  $line = "{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date), $Message
  Add-Content -Path $log -Value $line
  Write-Output $line
}

$file = Join-Path $Destination ("{0}-{1:yyyy-MM-dd}.vhdx" -f $Distro, (Get-Date))

try {
  Write-BackupLog "stopping $Distro"
  wsl.exe --terminate $Distro

  Write-BackupLog "exporting to $file"
  $timer = [Diagnostics.Stopwatch]::StartNew()
  wsl.exe --export $Distro $file --format vhd
  if ($LASTEXITCODE -ne 0) { throw "wsl --export exited with code $LASTEXITCODE" }
  $timer.Stop()

  $sizeGb = (Get-Item $file).Length / 1GB
  Write-BackupLog ("OK exported {0:N1} GB in {1:N0} s" -f $sizeGb, $timer.Elapsed.TotalSeconds)

  # Keep only the newest $Keep exports (file names sort by date).
  Get-ChildItem -Path $Destination -Filter "$Distro-*.vhdx" |
      Sort-Object Name -Descending |
    Select-Object -Skip $Keep |
    ForEach-Object {
      Write-BackupLog "deleting old export $($_.Name)"
      Remove-Item -Path $_.FullName -Force
    }
}
catch {
  Write-BackupLog "FAILED: $($_.Exception.Message)"
  exit 1
}
finally {
  # Start the distribution (and with it Docker and the cluster) again.
  Write-BackupLog "starting $Distro again"
  Start-ScheduledTask -TaskName "Twin WSL keep-alive" -ErrorAction SilentlyContinue
}
