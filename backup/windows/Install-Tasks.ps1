<#
.SYNOPSIS
  One-time setup on the Windows PC: copies the backup scripts to C:\TwinEngine\backup
  and registers two scheduled tasks for the current user.

.DESCRIPTION
  "Twin WSL keep-alive"    at logon: starts WSL2 and keeps it running, so Docker,
                           the cluster and the backup timers keep running with no
                           Ubuntu window open.
  "Twin WSL weekly export" every Sunday at 03:00: Export-Wsl.ps1. If the PC was off,
                           it runs as soon as the PC is on again.

  Safe to run again: the tasks are replaced.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\<user>\pit-stop\backup\windows\Install-Tasks.ps1 -Destination D:\Backups\wsl
#>
param(
  [string]$Distro = "Ubuntu",
  [string]$Destination = "D:\Backups\wsl",
  [int]$Keep = 4,
  [string]$ScriptDir = "C:\TwinEngine\backup"
)

$ErrorActionPreference = "Stop"

# The tasks run copies on C:, because the WSL path disappears while WSL is stopped.
New-Item -ItemType Directory -Force -Path $ScriptDir, $Destination | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot "*.ps1") -Destination $ScriptDir -Force
Write-Output "copied scripts to $ScriptDir"

$user = "$env:USERDOMAIN\$env:USERNAME"
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive

# 1. Keep WSL2 running (no window: conhost --headless).
$keepAlive = New-ScheduledTaskAction -Execute "conhost.exe" `
  -Argument "--headless wsl.exe -d $Distro --exec /bin/sleep infinity"
$keepAliveSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
  -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName "Twin WSL keep-alive" -Force `
  -Action $keepAlive -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $user) `
  -Settings $keepAliveSettings -Principal $principal `
  -Description "Keeps WSL2 ($Distro) running for Docker, the twin cluster and the backup timers." | Out-Null
Write-Output "registered: Twin WSL keep-alive (at logon)"

# 2. Weekly export.
$exportScript = Join-Path $ScriptDir "Export-Wsl.ps1"
$export = New-ScheduledTaskAction -Execute "powershell.exe" `
  -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$exportScript`" -Distro $Distro -Destination `"$Destination`" -Keep $Keep"
$exportSettings = New-ScheduledTaskSettingsSet -StartWhenAvailable -WakeToRun -AllowStartIfOnBatteries `
  -ExecutionTimeLimit (New-TimeSpan -Hours 3)
Register-ScheduledTask -TaskName "Twin WSL weekly export" -Force `
  -Action $export -Trigger (New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At 3am) `
  -Settings $exportSettings -Principal $principal `
  -Description "Exports WSL2 ($Distro) to $Destination and keeps the newest $Keep exports." | Out-Null
Write-Output "registered: Twin WSL weekly export (Sundays 03:00)"

Start-ScheduledTask -TaskName "Twin WSL keep-alive"
Get-ScheduledTask -TaskName "Twin WSL*" | Get-ScheduledTaskInfo |
  Select-Object TaskName, LastRunTime, NextRunTime | Format-Table -AutoSize
