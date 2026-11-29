# Starts the two local co-op test instances (A and B) on this PC, the same way tools/mp/start.ps1 does:
# separate user data + profile XUID per instance, --net_mode=direct, fixed port offsets (A 20000, B 21000),
# each instance pointing at the other as its peer.
#
# Differences from start.ps1: it can start both at once, it picks the dev build if there is one, and a
# missing DLC folder (Documents\crackdown2\0000000000000000) no longer aborts the first run.
#
# Put this file in tools\mp\ (or anywhere inside the repo's tools\ folder), then from the repo root:
#   powershell -ExecutionPolicy Bypass -File tools\mp\duo.ps1                  # start A, then B
#   powershell -ExecutionPolicy Bypass -File tools\mp\duo.ps1 -Role A          # only A
#   powershell -ExecutionPolicy Bypass -File tools\mp\duo.ps1 -Extra "--net_trace --log_level=debug"
# Logs: out\mp\A\<timestamp>.log and out\mp\B\<timestamp>.log
param(
  [ValidateSet('A', 'B', 'Both')][string]$Role = 'Both',
  [string]$Extra = '',
  [string]$Build = '',      # build folder under crackdown2\out\build; empty = dev if present, else win-amd64-release
  [int]$DelayS = 5          # seconds between starting A and B
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot/../..").Path

if (-not $Build) {
  $Build = if (Test-Path "$repo\crackdown2\out\build\dev\crackdown2.exe") { 'dev' } else { 'win-amd64-release' }
}
$exe = "$repo\crackdown2\out\build\$Build\crackdown2.exe"
if (-not (Test-Path $exe)) { throw "Game exe not found: $exe" }
foreach ($d in 'game', 'tu') {
  if (-not (Test-Path "$repo\$d")) { throw "Missing $repo\$d (copy the extracted game / title update folders here)" }
}

function Start-Instance([string]$r) {
  $dir = "$repo\out\mp\$r"
  $xuid = if ($r -eq 'A') { 'B100000000000001' } else { 'B100000000000002' }
  if (-not (Test-Path "$dir\user\$xuid")) {
    # First run: copy the user's data and give this instance its own profile.
    New-Item -ItemType Directory -Force "$dir\user" | Out-Null
    $src = "$env:USERPROFILE\Documents\crackdown2"
    foreach ($n in '0000000000000000', 'achievements') {
      if (Test-Path "$src\$n") { Copy-Item "$src\$n" "$dir\user" -Recurse }
    }
    if (-not (Test-Path "$src\B13EBABEBABEBABE")) {
      throw "No profile at $src\B13EBABEBABEBABE. Run the game once normally so it creates one."
    }
    Copy-Item "$src\B13EBABEBABEBABE" "$dir\user\$xuid" -Recurse
  }
  $offset = if ($r -eq 'A') { 20000 } else { 21000 }
  $peer = if ($r -eq 'A') { '127.0.0.1:22001' } else { '127.0.0.1:21001' }
  $log = "$dir\$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
  $argv = @("--game_data_root=`"$repo\game`"", "--update_data_root=`"$repo\tu`"",
    "--user_data_root=`"$dir\user`"", "--cache_root=`"$dir\user\cache`"", "--log_file=`"$log`"",
    '--net_mode=direct', '--net_bind_ip=127.0.0.1', "--net_port_offset=$offset", "--net_peer_endpoints=$peer",
    "--net_instance_id=$r", "--coop_profile_xuid=$([Convert]::ToUInt64($xuid, 16))", "--coop_profile_name=Agent$r",
    '--fullscreen=false', '--window_width=960', '--window_height=540', '--log_flush_interval=1') +
    ($Extra -split ' ' | Where-Object { $_ })
  $p = Start-Process $exe -ArgumentList $argv -WorkingDirectory (Split-Path $exe) -PassThru
  Write-Host "Instance $r started (pid $($p.Id)), log: $log"
}

if ($Role -eq 'Both') {
  Start-Instance 'A'
  Start-Sleep -Seconds $DelayS
  Start-Instance 'B'
} else {
  Start-Instance $Role
}
