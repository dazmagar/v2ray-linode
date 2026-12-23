# Cross-platform backup script for Windows PowerShell (3x-ui)

param(
  [string]$PRIVATE_KEY_PATH,
  [string]$USER,
  [string]$INSTANCE_IP,
  [string]$BACKUP_PATH
)

$ErrorActionPreference = "Stop"
. (Join-Path (Split-Path $MyInvocation.MyCommand.Path -Parent) "..\openssh-helper.ps1")

if (-not $PRIVATE_KEY_PATH) { $PRIVATE_KEY_PATH = $env:PRIVATE_KEY_PATH }
if (-not $USER) { $USER = $env:USER }
if (-not $INSTANCE_IP) { $INSTANCE_IP = $env:INSTANCE_IP }
if (-not $BACKUP_PATH) { $BACKUP_PATH = $env:BACKUP_PATH }

if (-not $PRIVATE_KEY_PATH -or -not $USER -or -not $INSTANCE_IP -or -not $BACKUP_PATH) {
  Write-Error "Error: Required parameters not set"
  exit 1
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$yearDir = Join-Path $BACKUP_PATH (Get-Date -Format "yyyy")
$dated = Join-Path $yearDir "xui.backup.$timestamp"
$incoming = Join-Path $BACKUP_PATH "incoming.$timestamp"
$currentPath = Join-Path $BACKUP_PATH "current"
$remoteScript = "/tmp/xui-snapshot.$timestamp.$PID.sh"
$sshCommon = Get-SshCommonOptions -PrivateKeyPath $PRIVATE_KEY_PATH
$sshTarget = "$USER@${INSTANCE_IP}"

New-Item -ItemType Directory -Force -Path $yearDir | Out-Null
Write-Host "Starting 3x-ui backup at $timestamp into $BACKUP_PATH"

Invoke-OpenSshScp -ScpArguments ($sshCommon + @((Join-Path $scriptDir "snapshot.sh"), "${sshTarget}:$remoteScript"))

# stderr lines arrive as ErrorRecord, stdout as string.
$result = Invoke-OpenSshRemote -SshArguments ($sshCommon + @($sshTarget, "bash $remoteScript")) |
  Where-Object { $_ -is [string] } | Select-Object -Last 1
if ($result -eq "NO_XUI") {
  Write-Host "No 3x-ui data on the instance; nothing to back up"
  exit 0
}
if ($result -notmatch "^/\S+ [0-9a-f]{64}$") { throw "Snapshot failed on the instance; previous backup left as is" }
$remoteDir, $expected = $result -split " "

Invoke-OpenSshScp -ScpArguments ($sshCommon + @("-r", "${sshTarget}:$remoteDir", $incoming))
Invoke-OpenSshRemote -SshArguments ($sshCommon + @($sshTarget, "rm -rf '$remoteDir' $remoteScript"))

$db = Join-Path $incoming "db/x-ui.db"
$actual = ""
if (Test-Path $db) {
  # Not Get-FileHash: Windows PowerShell started from pwsh cannot find it.
  $bytes = [IO.File]::ReadAllBytes((Resolve-Path $db).ProviderPath)
  $actual = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($bytes)).Replace("-", "")
}
if ($actual -ne $expected) {
  if (Test-Path $incoming) { Remove-Item -Recurse -Force $incoming }
  throw "Downloaded backup does not match the server; previous backup left as is"
}

Copy-Item -Path $incoming -Destination $dated -Recurse
if (Test-Path $currentPath) { Remove-Item -Recurse -Force $currentPath }
Move-Item -Path $incoming -Destination $currentPath
Write-Host "Backup verified: $dated"
