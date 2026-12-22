# ZevaiRouter Windows installer (PowerShell 5.1+)
#requires -Version 5.1
#
# Public (the GitHub release repository must be public):
#   & { $ErrorActionPreference = "Stop"; $url = "https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main/install.ps1"; $file = Join-Path ([IO.Path]::GetTempPath()) ("zevairouter-" + [Guid]::NewGuid().ToString("N") + ".ps1"); $protocol = [Net.ServicePointManager]::SecurityProtocol; try { [Net.ServicePointManager]::SecurityProtocol = $protocol -bor [Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file -TimeoutSec 60; $script = [ScriptBlock]::Create([IO.File]::ReadAllText($file)); & $script } finally { [Net.ServicePointManager]::SecurityProtocol = $protocol; Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue } }
#   or: powershell -ExecutionPolicy Bypass -File install.ps1
#
# Environment:
#   ZEVAI_VERSION=latest|1.0.154
#   ZEVAI_SKIP_RESTART=1
#   PORT=1997

& {
$ErrorActionPreference = "Stop"

function Get-PersistedWindowsPort {
  if (-not $env:APPDATA) { return $null }
  $startupPath = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup\zevai.vbs"
  if (-not (Test-Path -LiteralPath $startupPath)) { return $null }
  if (-not (Test-Path -LiteralPath $startupPath -PathType Leaf)) {
    throw "$startupPath exists but is not a regular file. Refusing to infer PORT from it."
  }
  $item = Get-Item -LiteralPath $startupPath
  if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw "$startupPath is a reparse point. Refusing to infer PORT from it."
  }
  $content = [IO.File]::ReadAllText($startupPath)
  if ($content -notmatch '(?i)--tray(?:\s|")') { return $null }
  $portMatches = [regex]::Matches($content, '(?i)(?:^|\s)--port\s+([0-9]+)(?=["\s,])')
  if ($portMatches.Count -eq 0) {
    if ($content -match '(?i)(?:^|\s)--port(?:\s|"|,|$)') {
      throw "$startupPath contains a malformed --port value. Set `$env:PORT explicitly."
    }
    return 1997
  }
  if ($portMatches.Count -ne 1) {
    throw "$startupPath contains multiple --port values. Set `$env:PORT explicitly."
  }
  [int]$persisted = 0
  if (-not [int]::TryParse($portMatches[0].Groups[1].Value, [ref]$persisted) -or $persisted -lt 1 -or $persisted -gt 65535) {
    throw "$startupPath contains an invalid --port value. Set `$env:PORT explicitly."
  }
  return $persisted
}

$MinimumNodeVersion = [Version]"22.5.0"
$Version = if ($env:ZEVAI_VERSION) { $env:ZEVAI_VERSION.Trim() } else { "latest" }
$GitHubRepo = "Verifiedlabs/zevairouter-releases"
$ReleasesUrl = "https://github.com/$GitHubRepo/releases"
# Only for npm dependencies. The package itself comes from the GitHub release.
$NpmRegistry = "https://registry.npmjs.org"
$SkipRestart = $env:ZEVAI_SKIP_RESTART -eq "1"
$PersistedPort = if ($env:PORT) { $null } else { Get-PersistedWindowsPort }
$PortText = if ($env:PORT) { $env:PORT.Trim() } elseif ($PersistedPort) { "$PersistedPort" } else { "1997" }
[int]$Port = 0

if ($Version -ne "latest" -and $Version -notmatch '^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$') {
  throw "Invalid ZEVAI_VERSION '$Version'. Use 'latest' or an exact semantic version."
}
if (-not [int]::TryParse($PortText, [ref]$Port) -or $Port -lt 1 -or $Port -gt 65535) {
  throw "Invalid PORT '$PortText'. Use a number from 1 to 65535."
}

function Get-ReleasePackageSpec {
  param([string]$TargetVersion)
  $clean = "$TargetVersion".Trim() -replace '^v(?=\d)', ''
  if (-not $clean -or $clean -eq "latest") {
    return "$ReleasesUrl/latest/download/zevairouter-latest.tgz"
  }
  return "$ReleasesUrl/download/v$clean/zevairouter-$clean.tgz"
}

$PackageSpec = Get-ReleasePackageSpec -TargetVersion $Version
$KeepStage = $false
$StageDir = Join-Path ([IO.Path]::GetTempPath()) ("zevairouter-install-" + [Guid]::NewGuid().ToString("N"))

Write-Host ""
Write-Host "=== ZevaiRouter install (Windows) ===" -ForegroundColor Cyan
Write-Host "  package:  $PackageSpec"
Write-Host "  registry: $NpmRegistry"
Write-Host "  bind:     127.0.0.1:$Port"

function Get-ApplicationPath {
  param([string[]]$Names)

  foreach ($name in $Names) {
    $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue |
      Select-Object -First 1
    if ($command) { return $command.Source }
  }
  return $null
}

function Refresh-ProcessPath {
  $pathParts = @()
  foreach ($scope in @("Machine", "User")) {
    $value = [Environment]::GetEnvironmentVariable("Path", $scope)
    if ($value) { $pathParts += $value.Split(';') }
  }
  if ($env:Path) { $pathParts += $env:Path.Split(';') }

  $seen = @{}
  $ordered = foreach ($part in $pathParts) {
    $trimmed = "$part".Trim()
    if (-not $trimmed) { continue }
    $key = $trimmed.ToLowerInvariant()
    if (-not $seen.ContainsKey($key)) {
      $seen[$key] = $true
      $trimmed
    }
  }
  $env:Path = ($ordered -join ';')
}

function Get-NodeVersion {
  param([string]$NodePath)

  if (-not $NodePath) { return $null }
  try {
    $raw = @(& $NodePath --version 2>$null | Select-Object -First 1)
    if ($LASTEXITCODE -ne 0 -or $raw.Count -eq 0) { return $null }
    $match = [regex]::Match("$($raw[0])", '(\d+)\.(\d+)\.(\d+)')
    if (-not $match.Success) { return $null }
    return [Version]("{0}.{1}.{2}" -f $match.Groups[1].Value, $match.Groups[2].Value, $match.Groups[3].Value)
  } catch {
    return $null
  }
}

function Ensure-SupportedNode {
  $nodePath = Get-ApplicationPath @("node.exe", "node")
  $nodeVersion = Get-NodeVersion $nodePath
  if ($nodeVersion -and $nodeVersion -ge $MinimumNodeVersion) {
    return $nodePath
  }

  $found = if ($nodeVersion) { "v$nodeVersion" } else { "not installed" }
  Write-Host "  Node.js is $found; v$MinimumNodeVersion or newer is required." -ForegroundColor Yellow

  $winget = Get-ApplicationPath @("winget.exe", "winget")
  if (-not $winget) {
    throw "Node.js v$MinimumNodeVersion or newer is required. Trusted automatic bootstrap is unavailable because winget was not found. Install the current Node.js LTS from https://nodejs.org and re-run this installer."
  }

  $verbs = if ($nodeVersion) { @("upgrade", "install") } else { @("install") }
  $lastWingetExit = $null
  foreach ($verb in $verbs) {
    Write-Host "  bootstrapping current Node.js LTS with winget ($verb)..."
    & $winget $verb --id OpenJS.NodeJS.LTS --exact --source winget --silent --accept-package-agreements --accept-source-agreements |
      ForEach-Object { Write-Host $_ }
    $lastWingetExit = $LASTEXITCODE
    Refresh-ProcessPath

    $nodePath = Get-ApplicationPath @("node.exe", "node")
    $nodeVersion = Get-NodeVersion $nodePath
    if ($nodeVersion -and $nodeVersion -ge $MinimumNodeVersion) {
      Write-Host "  Node.js v$nodeVersion ready." -ForegroundColor Green
      return $nodePath
    }
  }

  $after = if ($nodeVersion) { "v$nodeVersion" } else { "not found on refreshed PATH" }
  throw "winget did not provide a supported Node.js runtime (exit $lastWingetExit; detected $after). Install the current Node.js LTS from https://nodejs.org, open a new PowerShell window, and re-run."
}

function Get-NpmPathForNode {
  param([string]$NodePath)

  $nodeDir = Split-Path -Parent $NodePath
  foreach ($name in @("npm.cmd", "npm.exe")) {
    $candidate = Join-Path $nodeDir $name
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
      return $candidate
    }
  }
  throw "npm was not found beside the selected Node.js runtime ($NodePath). Repair the current Node.js LTS installation and re-run."
}

function Invoke-NativeCapture {
  param(
    [string]$FilePath,
    [string[]]$Arguments,
    [string]$Description
  )

  $output = @(& $FilePath @Arguments)
  $exitCode = $LASTEXITCODE
  if ($exitCode -ne 0) {
    throw "$Description failed with exit code $exitCode."
  }
  return ($output -join [Environment]::NewLine).Trim()
}

function Get-InstalledVersion {
  param([string]$PackageDir)

  $manifest = Join-Path $PackageDir "package.json"
  if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) { return $null }
  try {
    $json = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    if ($json.name -ne "zevairouter" -or -not $json.version) { return $null }
    return "$($json.version)"
  } catch {
    return $null
  }
}

function Get-InstalledCliVersion {
  param(
    [string]$NodePath,
    [string]$PackageDir
  )

  $cliPath = Join-Path $PackageDir "cli\cli.js"
  if (-not (Test-Path -LiteralPath $cliPath -PathType Leaf)) { return $null }
  try {
    $value = @(& $NodePath $cliPath --version 2>$null | Select-Object -First 1)
    if ($LASTEXITCODE -ne 0 -or $value.Count -eq 0) { return $null }
    return "$($value[0])".Trim()
  } catch {
    return $null
  }
}

function Save-NpmPackage {
  param(
    [string]$NpmPath,
    [string]$Spec,
    [string]$Destination,
    [string]$ExpectedVersion
  )

  New-Item -ItemType Directory -Force -Path $Destination | Out-Null
  $packArgs = @(
    "pack", $Spec,
    "--pack-destination", $Destination,
    "--json",
    "--ignore-scripts"
  )
  $jsonText = Invoke-NativeCapture -FilePath $NpmPath -Arguments $packArgs -Description "Downloading $Spec"

  try {
    $metadata = @($jsonText | ConvertFrom-Json)
  } catch {
    throw "npm returned invalid package metadata while downloading $Spec."
  }
  if ($metadata.Count -ne 1 -or $metadata[0].name -ne "zevairouter") {
    throw "npm returned an unexpected package while downloading $Spec."
  }

  $resolvedVersion = "$($metadata[0].version)"
  if ($ExpectedVersion -and $resolvedVersion -ne $ExpectedVersion) {
    throw "Downloaded zevairouter@$resolvedVersion, expected zevairouter@$ExpectedVersion."
  }

  $archive = Join-Path $Destination "$($metadata[0].filename)"
  if (-not (Test-Path -LiteralPath $archive -PathType Leaf)) {
    throw "Downloaded package archive was not created: $archive"
  }
  if ((Get-Item -LiteralPath $archive).Length -le 0) {
    throw "Downloaded package archive is empty: $archive"
  }

  return [PSCustomObject]@{
    Archive = $archive
    Version = $resolvedVersion
  }
}

function Assert-ReleaseChecksum {
  param(
    [string]$Archive,
    [string]$TargetVersion
  )

  $name = "zevairouter-$TargetVersion.tgz"
  $checksumFile = "$Archive.sha256"
  $protocol = [Net.ServicePointManager]::SecurityProtocol
  try {
    [Net.ServicePointManager]::SecurityProtocol = $protocol -bor [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -UseBasicParsing -Uri "$ReleasesUrl/download/v$TargetVersion/$name.sha256" -OutFile $checksumFile -TimeoutSec 60
  } catch {
    throw "Could not download the checksum of zevairouter@$TargetVersion. Nothing was installed. $($_.Exception.Message)"
  } finally {
    [Net.ServicePointManager]::SecurityProtocol = $protocol
  }

  $published = [regex]::Match([IO.File]::ReadAllText($checksumFile), '(?m)^([0-9a-f]{64})\s+\*?' + [regex]::Escape($name) + '\s*$')
  if (-not $published.Success) {
    throw "zevairouter@$TargetVersion has no valid checksum. Nothing was installed."
  }
  $actual = (Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($actual -ne $published.Groups[1].Value) {
    throw "The download does not match the published SHA-256 of zevairouter@$TargetVersion. Nothing was installed."
  }
  Write-Host "  SHA-256 verified for zevairouter@$TargetVersion."
}

function Install-PackedPackage {
  param(
    [string]$NpmPath,
    [string]$Archive
  )

  # npm receives a fully-downloaded local tarball. There is deliberately no
  # uninstall, force-clean, or package-directory deletion before this point.
  $hadMinimal = Test-Path Env:ZEVAI_MINIMAL_POSTINSTALL
  $oldMinimal = $env:ZEVAI_MINIMAL_POSTINSTALL
  try {
    # Keep the one-command install bounded. Automation downloads its browser
    # binary on first use; the core runtime is verified explicitly below.
    $env:ZEVAI_MINIMAL_POSTINSTALL = "1"
    & $NpmPath install --global $Archive --prefer-offline --registry $NpmRegistry
    if ($LASTEXITCODE -ne 0) {
      throw "npm global install failed with exit code $LASTEXITCODE."
    }
  } finally {
    if ($hadMinimal) { $env:ZEVAI_MINIMAL_POSTINSTALL = $oldMinimal }
    else { Remove-Item Env:ZEVAI_MINIMAL_POSTINSTALL -ErrorAction SilentlyContinue }
  }
  Refresh-ProcessPath
}

function Assert-PostinstallAndRuntime {
  param(
    [string]$NodePath,
    [string]$PackageDir,
    [string]$ExpectedVersion
  )

  $postinstall = Join-Path $PackageDir "cli\hooks\postinstall.js"
  $server = Join-Path $PackageDir "cli\app\server.js"
  if (-not (Test-Path -LiteralPath $postinstall -PathType Leaf)) {
    throw "Installed postinstall hook is missing: $postinstall"
  }
  if (-not (Test-Path -LiteralPath $server -PathType Leaf)) {
    throw "Installed standalone server is missing: $server"
  }

  $hadMinimal = Test-Path Env:ZEVAI_MINIMAL_POSTINSTALL
  $oldMinimal = $env:ZEVAI_MINIMAL_POSTINSTALL
  try {
    # Run the core warm-up explicitly even when npm is configured with
    # ignore-scripts. Heavy browser assets remain lazy for this verification.
    $env:ZEVAI_MINIMAL_POSTINSTALL = "1"
    & $NodePath $postinstall
    if ($LASTEXITCODE -ne 0) {
      throw "ZevaiRouter postinstall verification failed with exit code $LASTEXITCODE."
    }
  } finally {
    if ($hadMinimal) { $env:ZEVAI_MINIMAL_POSTINSTALL = $oldMinimal }
    else { Remove-Item Env:ZEVAI_MINIMAL_POSTINSTALL -ErrorAction SilentlyContinue }
  }

  $probe = @'
const fs = require("fs");
const path = require("path");
const packageDir = process.argv[1];
const manifest = require(path.join(packageDir, "package.json"));
const server = path.join(packageDir, "cli", "app", "server.js");
const runtime = require(path.join(packageDir, "cli", "hooks", "sqliteRuntime.js"));
const state = runtime.ensureSqliteRuntime({ silent: true });
let nodeSqlite = false;
try { nodeSqlite = typeof require("node:sqlite").DatabaseSync === "function"; } catch {}
const sqlJs = [
  path.join(packageDir, "cli", "app", "node_modules", "sql.js", "package.json"),
  path.join(packageDir, "node_modules", "sql.js", "package.json"),
].some((candidate) => fs.existsSync(candidate));
if (!fs.existsSync(server)) throw new Error("standalone server missing");
if (!state || typeof state.betterSqlite !== "boolean") throw new Error("invalid SQLite runtime result");
if (!nodeSqlite && !state.betterSqlite && !sqlJs) throw new Error("no usable SQLite engine");
process.stdout.write(JSON.stringify({ version: manifest.version, runtimeReady: true, nodeSqlite, betterSqlite: state.betterSqlite, sqlJs }));
'@
  $probeOutput = @(& $NodePath -e $probe $PackageDir)
  if ($LASTEXITCODE -ne 0 -or $probeOutput.Count -eq 0) {
    throw "Installed runtime probe failed."
  }
  try {
    $result = ($probeOutput -join "") | ConvertFrom-Json
  } catch {
    throw "Installed runtime probe returned invalid output."
  }
  if ($result.version -ne $ExpectedVersion -or -not $result.runtimeReady) {
    throw "Installed runtime probe did not validate zevairouter@$ExpectedVersion."
  }
  Write-Host "  runtime: ready (node:sqlite=$($result.nodeSqlite), better-sqlite3=$($result.betterSqlite), sql.js=$($result.sqlJs))" -ForegroundColor Green
}

function Test-ZevaiCommandOwnership {
  param(
    [string]$CommandLine,
    [string]$ExpectedCliPath
  )

  if (-not $CommandLine -or -not $ExpectedCliPath) {
    return $false
  }

  # Match the CLI from this npm prefix, not an arbitrary source checkout that
  # happens to contain zevairouter\cli\cli.js.
  $cliIndex = $CommandLine.IndexOf($ExpectedCliPath, [StringComparison]::OrdinalIgnoreCase)
  if ($cliIndex -lt 0) {
    return $false
  }
  $afterCli = $cliIndex + $ExpectedCliPath.Length
  $beforeIsBoundary = $cliIndex -eq 0 -or $CommandLine[$cliIndex - 1] -eq '"' -or [char]::IsWhiteSpace($CommandLine[$cliIndex - 1])
  $afterIsBoundary = $afterCli -eq $CommandLine.Length -or $CommandLine[$afterCli] -eq '"' -or [char]::IsWhiteSpace($CommandLine[$afterCli])
  if (-not $beforeIsBoundary -or -not $afterIsBoundary) {
    return $false
  }
  return $true
}

function Test-ZevaiCommandForPort {
  param(
    [string]$CommandLine,
    [int]$TargetPort,
    [string]$ExpectedCliPath
  )

  if (-not (Test-ZevaiCommandOwnership -CommandLine $CommandLine -ExpectedCliPath $ExpectedCliPath)) {
    return $false
  }
  $portMatch = [regex]::Match($CommandLine, '(?i)(?:--port|-p)(?:=|\s+)(\d{1,5})(?:\s|$)')
  if ($portMatch.Success) {
    return [int]$portMatch.Groups[1].Value -eq $TargetPort
  }
  return $TargetPort -eq 1997
}

function Get-CliPathZevaiRouterProcesses {
  param([string]$ExpectedCliPath)

  try {
    $allProcesses = @(Get-CimInstance Win32_Process -ErrorAction Stop)
  } catch {
    throw "Windows process enumeration failed; refusing to mutate a global install whose active users cannot be identified: $($_.Exception.Message)"
  }
  @($allProcesses | Where-Object {
    Test-ZevaiCommandOwnership -CommandLine $_.CommandLine -ExpectedCliPath $ExpectedCliPath
  })
}

function Get-OwnedZevaiRouterProcesses {
  param(
    [string]$ExpectedNodePath,
    [string]$ExpectedCliPath
  )

  @(Get-CliPathZevaiRouterProcesses -ExpectedCliPath $ExpectedCliPath | Where-Object {
    $_.ExecutablePath -and [string]::Equals("$($_.ExecutablePath)", $ExpectedNodePath, [StringComparison]::OrdinalIgnoreCase)
  })
}

function Get-ZevaiRouterProcesses {
  param(
    [int]$TargetPort,
    [string]$ExpectedNodePath,
    [string]$ExpectedCliPath
  )

  @(Get-OwnedZevaiRouterProcesses -ExpectedNodePath $ExpectedNodePath -ExpectedCliPath $ExpectedCliPath | Where-Object {
    Test-ZevaiCommandForPort -CommandLine $_.CommandLine -TargetPort $TargetPort -ExpectedCliPath $ExpectedCliPath
  })
}

function Get-ScopedProcessSnapshot {
  param([object[]]$RootProcesses)

  if (-not $RootProcesses -or $RootProcesses.Count -eq 0) { return @() }
  try {
    $all = @(Get-CimInstance Win32_Process -ErrorAction Stop)
  } catch {
    throw "Windows process-tree snapshot failed before shutdown: $($_.Exception.Message)"
  }
  $selected = @{}
  $rootIds = @{}
  foreach ($root in $RootProcesses) {
    $id = [int]$root.ProcessId
    $selected[$id] = $root
    $rootIds[$id] = $true
  }

  $changed = $true
  while ($changed) {
    $changed = $false
    foreach ($process in $all) {
      $id = [int]$process.ProcessId
      $parentId = [int]$process.ParentProcessId
      if (-not $selected.ContainsKey($id) -and $selected.ContainsKey($parentId)) {
        $selected[$id] = $process
        $changed = $true
      }
    }
  }

  @($selected.Values | ForEach-Object {
    [PSCustomObject]@{
      ProcessId = [int]$_.ProcessId
      ParentProcessId = [int]$_.ParentProcessId
      CreationDate = "$($_.CreationDate)"
      CommandLine = "$($_.CommandLine)"
      IsRoot = $rootIds.ContainsKey([int]$_.ProcessId)
    }
  })
}

function Test-SameCapturedProcess {
  param([object]$Snapshot)

  try {
    $current = Get-CimInstance Win32_Process -Filter "ProcessId = $($Snapshot.ProcessId)" -ErrorAction Stop
  } catch {
    throw "Could not revalidate captured PID $($Snapshot.ProcessId); no process was stopped: $($_.Exception.Message)"
  }
  if (-not $current) { return $false }
  return "$($current.CreationDate)" -eq $Snapshot.CreationDate
}

function Get-ListenerCount {
  param([int]$TargetPort)

  if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
    $netError = $null
    $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $TargetPort -ErrorAction SilentlyContinue -ErrorVariable netError)
    if (-not $netError) { return $listeners.Count }
  }

  $client = New-Object Net.Sockets.TcpClient
  try {
    $pending = $client.BeginConnect("127.0.0.1", $TargetPort, $null, $null)
    if (-not $pending.AsyncWaitHandle.WaitOne(300)) { return 0 }
    $client.EndConnect($pending)
    return 1
  } catch {
    return 0
  } finally {
    $client.Dispose()
  }
}

function Stop-ScopedRouterProcesses {
  param(
    [object[]]$Snapshot,
    [int]$TargetPort,
    [string]$ExpectedCliPath
  )

  if (-not $Snapshot -or $Snapshot.Count -eq 0) { return }
  foreach ($process in @($Snapshot | Where-Object { $_.IsRoot })) {
    if (-not (Test-SameCapturedProcess $process)) { continue }
    if (-not (Test-ZevaiCommandForPort -CommandLine $process.CommandLine -TargetPort $TargetPort -ExpectedCliPath $ExpectedCliPath)) {
      throw "Refusing to stop PID $($process.ProcessId): it is no longer the captured ZevaiRouter process."
    }
    Write-Host "  stopping captured router PID $($process.ProcessId)"
    try {
      Stop-Process -Id $process.ProcessId -ErrorAction Stop
    } catch {
      # Exiting between the identity check and Stop-Process is harmless. Any
      # still-live process with the captured identity remains a hard failure.
      if (Test-SameCapturedProcess $process) { throw }
    }
  }

  for ($i = 0; $i -lt 5; $i++) {
    if ((Get-ListenerCount $TargetPort) -eq 0) { break }
    Start-Sleep -Seconds 1
  }

  # A terminated parent can leave its captured Next.js child behind. Only the
  # original descendants with the same PID + creation time may be forced down.
  foreach ($process in @($Snapshot | Where-Object { -not $_.IsRoot } | Sort-Object ProcessId -Descending)) {
    if (Test-SameCapturedProcess $process) {
      Write-Host "  stopping captured child PID $($process.ProcessId)"
      Stop-Process -Id $process.ProcessId -Force -ErrorAction SilentlyContinue
    }
  }

  for ($i = 0; $i -lt 15; $i++) {
    if ((Get-ListenerCount $TargetPort) -eq 0) { return }
    Start-Sleep -Seconds 1
  }
  throw "Port $TargetPort is still occupied after stopping the captured ZevaiRouter process tree. No unrelated process was killed."
}

function Get-DataRoot {
  if ($env:DATA_DIR) { return $env:DATA_DIR }
  if ($env:APPDATA) { return (Join-Path $env:APPDATA "zevai") }
  return (Join-Path $env:USERPROFILE "AppData\Roaming\zevai")
}

function Install-WindowsAutoStart {
  param(
    [string]$NodePath,
    [string]$CliPath,
    [int]$TargetPort
  )

  if (-not $env:APPDATA) {
    throw "APPDATA is unavailable; Windows tray auto-start could not be configured."
  }
  if (-not (Test-Path -LiteralPath $NodePath -PathType Leaf) -or -not (Test-Path -LiteralPath $CliPath -PathType Leaf)) {
    throw "Windows tray auto-start paths do not exist."
  }

  $startupDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup"
  New-Item -ItemType Directory -Force -Path $startupDir | Out-Null
  $startupPath = Join-Path $startupDir "zevai.vbs"
  if ((Test-Path -LiteralPath $startupPath) -and -not (Test-Path -LiteralPath $startupPath -PathType Leaf)) {
    throw "$startupPath exists but is not a regular file. Refusing to replace it."
  }
  $previousExists = Test-Path -LiteralPath $startupPath -PathType Leaf
  $previousBytes = if ($previousExists) { [IO.File]::ReadAllBytes($startupPath) } else { $null }
  if ($previousExists -and ((Get-Item -LiteralPath $startupPath).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "$startupPath is a reparse point. Refusing to replace it."
  }
  $tempPath = Join-Path $startupDir (".zevai-" + [Guid]::NewGuid().ToString("N") + ".vbs")
  $command = '"""' + $NodePath + '"" ""' + $CliPath + '"" --tray --skip-update --port ' + $TargetPort + ' --host 127.0.0.1"'
  $content = "Set WshShell = CreateObject(`"WScript.Shell`")`r`nWshShell.Run $command, 0, False`r`n"
  $targetReplaced = $false

  try {
    # WSH reliably detects UTF-16LE, including non-ASCII Windows profile paths.
    [IO.File]::WriteAllText($tempPath, $content, [Text.Encoding]::Unicode)
    if ($previousExists) {
      [IO.File]::Replace($tempPath, $startupPath, $null)
    } else {
      [IO.File]::Move($tempPath, $startupPath)
    }
    $targetReplaced = $true
    if ([IO.File]::ReadAllText($startupPath) -ne $content) {
      throw "Windows tray auto-start verification failed."
    }
  } catch {
    $writeError = $_.Exception.Message
    if ($targetReplaced) {
      try {
        if ($previousExists) {
          [IO.File]::WriteAllBytes($startupPath, $previousBytes)
        } elseif (Test-Path -LiteralPath $startupPath -PathType Leaf) {
          Remove-Item -LiteralPath $startupPath -Force
        }
      } catch {
        throw "Windows tray auto-start failed ($writeError) and its previous state could not be restored: $($_.Exception.Message)"
      }
    }
    throw "Windows tray auto-start failed: $writeError"
  } finally {
    if (Test-Path -LiteralPath $tempPath) {
      Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
    }
  }
  return $startupPath
}

function Start-LocalRouter {
  param(
    [string]$NodePath,
    [string]$PackageDir,
    [int]$TargetPort,
    [bool]$TrayMode
  )

  if ((Get-ListenerCount $TargetPort) -ne 0) {
    throw "Port $TargetPort is occupied. Refusing to start or kill an unidentified listener."
  }

  $cliPath = Join-Path $PackageDir "cli\cli.js"
  $logDir = Join-Path (Get-DataRoot) "logs"
  New-Item -ItemType Directory -Force -Path $logDir | Out-Null
  $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
  $stdoutLog = Join-Path $logDir "install-restart-$stamp.out.log"
  $stderrLog = Join-Path $logDir "install-restart-$stamp.err.log"
  $routerArgs = if ($TrayMode) {
    @("--tray", "--skip-update", "--port", "$TargetPort", "--host", "127.0.0.1")
  } else {
    @("--port", "$TargetPort", "--host", "127.0.0.1", "--no-browser", "--skip-update", "--log")
  }

  $hadHostname = Test-Path Env:HOSTNAME
  $oldHostname = $env:HOSTNAME
  $hadPort = Test-Path Env:PORT
  $oldPort = $env:PORT
  $hadServerMode = Test-Path Env:ZEVAI_SERVER_MODE
  $oldServerMode = $env:ZEVAI_SERVER_MODE
  try {
    # Windows onboarding is local-only. Remote exposure must be configured
    # explicitly later instead of being inherited from a machine-wide setting.
    $env:HOSTNAME = "127.0.0.1"
    $env:PORT = "$TargetPort"
    $env:ZEVAI_SERVER_MODE = if ($TrayMode) { "" } else { "1" }
    $argumentLine = '"' + $cliPath + '" ' + ($routerArgs -join ' ')
    $process = Start-Process -FilePath $NodePath -ArgumentList $argumentLine -WorkingDirectory $PackageDir -WindowStyle Hidden -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog -PassThru
  } finally {
    if ($hadHostname) { $env:HOSTNAME = $oldHostname } else { Remove-Item Env:HOSTNAME -ErrorAction SilentlyContinue }
    if ($hadPort) { $env:PORT = $oldPort } else { Remove-Item Env:PORT -ErrorAction SilentlyContinue }
    if ($hadServerMode) { $env:ZEVAI_SERVER_MODE = $oldServerMode } else { Remove-Item Env:ZEVAI_SERVER_MODE -ErrorAction SilentlyContinue }
  }

  Write-Host "  started local router PID $($process.Id) ($($routerArgs -join ' '))"
  Write-Host "  stdout: $stdoutLog"
  Write-Host "  stderr: $stderrLog"
  return [PSCustomObject]@{
    Process = $process
    StdoutLog = $stdoutLog
    StderrLog = $stderrLog
  }
}

function Invoke-JsonEndpoint {
  param(
    [int]$TargetPort,
    [string]$Path,
    [int]$TimeoutSec = 5,
    [int[]]$AllowedStatusCodes = @(200)
  )

  $uri = "http://127.0.0.1:$TargetPort$Path"
  $statusCode = $null
  $content = $null
  try {
    $response = Invoke-WebRequest -Uri $uri -UseBasicParsing -TimeoutSec $TimeoutSec
    $statusCode = [int]$response.StatusCode
    $content = "$($response.Content)"
  } catch {
    $errorResponse = $_.Exception.Response
    if (-not $errorResponse) {
      throw "$Path request failed: $($_.Exception.Message)"
    }
    try {
      $statusCode = [int]$errorResponse.StatusCode
      if ($AllowedStatusCodes -notcontains $statusCode) {
        throw "$Path returned HTTP $statusCode, expected $($AllowedStatusCodes -join ' or ')."
      }
      if ($errorResponse.PSObject.Methods.Name -contains "GetResponseStream") {
        $stream = $errorResponse.GetResponseStream()
        $reader = New-Object IO.StreamReader($stream)
        try { $content = $reader.ReadToEnd() } finally { $reader.Dispose() }
      } elseif ($errorResponse.Content -and $errorResponse.Content.PSObject.Methods.Name -contains "ReadAsStringAsync") {
        $content = $errorResponse.Content.ReadAsStringAsync().GetAwaiter().GetResult()
      } else {
        throw "$Path returned HTTP $statusCode without a readable response body."
      }
    } catch {
      if ($_.Exception.Message -like "$Path returned HTTP*") { throw }
      throw "$Path response could not be read: $($_.Exception.Message)"
    }
  }
  if ($AllowedStatusCodes -notcontains $statusCode) {
    throw "$Path returned HTTP $statusCode, expected $($AllowedStatusCodes -join ' or ')."
  }
  try {
    return ($content | ConvertFrom-Json)
  } catch {
    throw "$Path returned invalid JSON."
  }
}

function Assert-LiveRouter {
  param(
    [int]$TargetPort,
    [string]$ExpectedVersion,
    [object]$StartedProcess
  )

  $health = $null
  $lastHealthError = "no response"
  $healthWatch = [Diagnostics.Stopwatch]::StartNew()
  while ($healthWatch.Elapsed.TotalSeconds -lt 90) {
    if ($StartedProcess -and $StartedProcess.HasExited) {
      throw "Router process exited with code $($StartedProcess.ExitCode) before health verification."
    }
    try {
      $health = Invoke-JsonEndpoint -TargetPort $TargetPort -Path "/api/health" -TimeoutSec 3
      if ($health.ok -eq $true) { break }
      $lastHealthError = "response did not contain ok=true"
    } catch {
      $lastHealthError = $_.Exception.Message
    }
    Start-Sleep -Seconds 1
  }
  if (-not $health -or $health.ok -ne $true) {
    throw "/api/health verification failed: $lastHealthError"
  }

  $ready = $null
  $lastReadyError = "no response"
  $readyWatch = [Diagnostics.Stopwatch]::StartNew()
  while ($readyWatch.Elapsed.TotalSeconds -lt 30) {
    if ($StartedProcess -and $StartedProcess.HasExited) {
      throw "Router process exited with code $($StartedProcess.ExitCode) before readiness verification."
    }
    try {
      # A brand-new install has no provider connections yet, so this endpoint
      # correctly returns 503 with database=true. Database readiness is the
      # installer invariant; provider readiness belongs to onboarding.
      $ready = Invoke-JsonEndpoint -TargetPort $TargetPort -Path "/api/health/ready" -TimeoutSec 5 -AllowedStatusCodes @(200, 503)
      if ($ready.database -eq $true) { break }
      $lastReadyError = "response did not contain database=true"
    } catch {
      $lastReadyError = $_.Exception.Message
    }
    Start-Sleep -Seconds 1
  }
  if (-not $ready -or $ready.database -ne $true) {
    throw "/api/health/ready verification failed: $lastReadyError"
  }

  $versionInfo = Invoke-JsonEndpoint -TargetPort $TargetPort -Path "/api/version?local=1" -TimeoutSec 12
  if ($versionInfo.product -and "$($versionInfo.product)" -ne "zevairouter") {
    throw "/api/version reported an unexpected product identity: $($versionInfo.product)."
  }
  foreach ($field in @("currentVersion", "installedVersion", "buildVersion")) {
    if ("$($versionInfo.$field)" -ne $ExpectedVersion) {
      throw "/api/version reported $field=$($versionInfo.$field), expected $ExpectedVersion."
    }
  }
  if ($versionInfo.buildMismatch -eq $true) {
    throw "/api/version reported buildMismatch=true."
  }

  $listenerCount = Get-ListenerCount $TargetPort
  if ($listenerCount -ne 1) {
    throw "Expected exactly one listener on local port $TargetPort, found $listenerCount."
  }
  Write-Host "  health:    HTTP 200, ok=true" -ForegroundColor Green
  Write-Host "  readiness: database=true, active connections=$($ready.activeConnections)" -ForegroundColor Green
  Write-Host "  version:   $ExpectedVersion (build/current/installed match)" -ForegroundColor Green
}

function Assert-RestoredRouter {
  param(
    [int]$TargetPort,
    [string]$ExpectedVersion,
    [object]$StartedProcess
  )

  $health = $null
  $healthWatch = [Diagnostics.Stopwatch]::StartNew()
  while ($healthWatch.Elapsed.TotalSeconds -lt 90) {
    if ($StartedProcess -and $StartedProcess.HasExited) {
      throw "Restored router exited with code $($StartedProcess.ExitCode)."
    }
    try {
      $health = Invoke-JsonEndpoint -TargetPort $TargetPort -Path "/api/health" -TimeoutSec 3
      if ($health.ok -eq $true) { break }
    } catch {}
    Start-Sleep -Seconds 1
  }
  if (-not $health -or $health.ok -ne $true) {
    throw "Restored router did not pass /api/health."
  }

  $versionInfo = Invoke-JsonEndpoint -TargetPort $TargetPort -Path "/api/version?local=1" -TimeoutSec 12
  if ($versionInfo.product -and "$($versionInfo.product)" -ne "zevairouter") {
    throw "Restored router reported an unexpected product identity: $($versionInfo.product)."
  }
  foreach ($field in @("currentVersion", "installedVersion", "buildVersion")) {
    if ("$($versionInfo.$field)" -ne $ExpectedVersion) {
      throw "Restored router reported $field=$($versionInfo.$field), expected $ExpectedVersion."
    }
  }
  if ($versionInfo.buildMismatch -eq $true) {
    throw "Restored router reported buildMismatch=true."
  }
}

function Restore-PreviousVersion {
  param(
    [string]$NpmPath,
    [string]$NodePath,
    [string]$PackageDir,
    [object]$RollbackPackage,
    [string]$PreviousVersion,
    [bool]$WasRunning,
    [bool]$WasTray,
    [int]$TargetPort
  )

  Write-Host "  restoring working zevairouter@$PreviousVersion..." -ForegroundColor Yellow
  $expectedCliPath = Join-Path $PackageDir "cli\cli.js"
  $currentRoots = @(Get-ZevaiRouterProcesses -TargetPort $TargetPort -ExpectedNodePath $NodePath -ExpectedCliPath $expectedCliPath)
  if ($currentRoots.Count -gt 0) {
    $currentSnapshot = @(Get-ScopedProcessSnapshot -RootProcesses $currentRoots)
    Stop-ScopedRouterProcesses -Snapshot $currentSnapshot -TargetPort $TargetPort -ExpectedCliPath $expectedCliPath
  }

  # Reinstall even for same-version reruns: a failed postinstall or partial npm
  # replacement can corrupt files without changing package.json or --version.
  Install-PackedPackage -NpmPath $NpmPath -Archive $RollbackPackage.Archive

  $diskVersion = Get-InstalledVersion $PackageDir
  $cliVersion = Get-InstalledCliVersion -NodePath $NodePath -PackageDir $PackageDir
  if ($diskVersion -ne $PreviousVersion -or $cliVersion -ne $PreviousVersion) {
    throw "Rollback package did not restore zevairouter@$PreviousVersion."
  }

  if ($WasRunning) {
    $restored = Start-LocalRouter -NodePath $NodePath -PackageDir $PackageDir -TargetPort $TargetPort -TrayMode $WasTray
    # Rollback restores the exact prior state. It must be healthy and run the
    # prior build, but it may have been intentionally unready (no providers).
    Assert-RestoredRouter -TargetPort $TargetPort -ExpectedVersion $PreviousVersion -StartedProcess $restored.Process
  }
  Write-Host "  previous version restored." -ForegroundColor Green
}

$NodePath = $null
$NpmPath = $null
$GlobalRoot = $null
$PackageDir = $null
$CliPath = $null
$TargetPackage = $null
$RollbackPackage = $null
$PreviousVersion = $null
$HadWorkingInstall = $false
$WasRunning = $false
$WasTray = $false
$TargetTrayMode = $false
$InstallAttempted = $false
$Started = $null
$InstallLock = $null
$InstallLockPath = Join-Path ([IO.Path]::GetTempPath()) "zevairouter-install.lock"

try {
  try {
    $InstallLock = [IO.File]::Open(
      $InstallLockPath,
      [IO.FileMode]::OpenOrCreate,
      [IO.FileAccess]::ReadWrite,
      [IO.FileShare]::None
    )
  } catch {
    throw "Another ZevaiRouter installer is already running, or the install lock is inaccessible: $InstallLockPath"
  }

  $NodePath = Ensure-SupportedNode
  Refresh-ProcessPath
  $NodeVersion = Get-NodeVersion $NodePath
  if (-not $NodeVersion -or $NodeVersion -lt $MinimumNodeVersion) {
    throw "Node.js v$MinimumNodeVersion or newer is required."
  }

  $NpmPath = Get-NpmPathForNode -NodePath $NodePath
  $NpmVersion = Invoke-NativeCapture -FilePath $NpmPath -Arguments @("--version") -Description "npm version check"
  Write-Host "  node: v$NodeVersion  $NodePath"
  Write-Host "  npm:  $NpmVersion  $NpmPath"

  $GlobalRoot = Invoke-NativeCapture -FilePath $NpmPath -Arguments @("root", "--global") -Description "npm global root lookup"
  $GlobalPrefix = Invoke-NativeCapture -FilePath $NpmPath -Arguments @("prefix", "--global") -Description "npm global prefix lookup"
  if (-not [IO.Path]::IsPathRooted($GlobalRoot) -or -not [IO.Path]::IsPathRooted($GlobalPrefix)) {
    throw "npm returned an invalid global installation path."
  }
  $PackageDir = Join-Path $GlobalRoot "zevairouter"
  $CliPath = Join-Path $PackageDir "cli\cli.js"
  Write-Host "  global root: $GlobalRoot"
  Write-Host "  global bin:  $GlobalPrefix"

  $PreviousVersion = Get-InstalledVersion $PackageDir
  $previousCliVersion = Get-InstalledCliVersion -NodePath $NodePath -PackageDir $PackageDir
  $HadWorkingInstall = $PreviousVersion -and $previousCliVersion -eq $PreviousVersion

  $packageRoots = @(Get-CliPathZevaiRouterProcesses -ExpectedCliPath $CliPath)
  $foreignNodeRoots = @($packageRoots | Where-Object {
    -not $_.ExecutablePath -or -not ([string]::Equals("$($_.ExecutablePath)", $NodePath, [StringComparison]::OrdinalIgnoreCase))
  })
  if ($foreignNodeRoots.Count -gt 0) {
    throw "The selected global ZevaiRouter installation is active under a different Node.js runtime. Refusing to replace files used by that process; no process was killed."
  }
  $ownedRoots = @($packageRoots)
  $existingRoots = @($ownedRoots | Where-Object {
    Test-ZevaiCommandForPort -CommandLine $_.CommandLine -TargetPort $Port -ExpectedCliPath $CliPath
  })
  $otherPortRoots = @($ownedRoots | Where-Object {
    -not (Test-ZevaiCommandForPort -CommandLine $_.CommandLine -TargetPort $Port -ExpectedCliPath $CliPath)
  })
  if ($otherPortRoots.Count -gt 0) {
    throw "The selected global ZevaiRouter installation is running on another port. Stop those instance(s), or set PORT to the active port before updating; no process was killed."
  }
  $WasRunning = $existingRoots.Count -gt 0
  $WasTray = $WasRunning -and @($existingRoots | Where-Object { $_.CommandLine -match '(?i)(?:^|\s)--tray(?:\s|$)' }).Count -gt 0
  $TargetTrayMode = $WasTray -or -not $WasRunning
  $existingSnapshot = if ($WasRunning) { @(Get-ScopedProcessSnapshot -RootProcesses $existingRoots) } else { @() }
  if (-not $WasRunning -and (Get-ListenerCount $Port) -ne 0) {
    throw "Port $Port is occupied by an unmanaged process. The installer will not kill it."
  }
  if ($WasRunning -and -not $HadWorkingInstall) {
    throw "A running ZevaiRouter was found on port $Port, but it is not owned by the supported Node/npm installation selected for this update. Refusing to stop it without a verified rollback. Re-run from the Node installation that owns the active router, or stop and migrate it explicitly."
  }
  if ($WasRunning -and $SkipRestart) {
    throw "ZEVAI_SKIP_RESTART=1 cannot safely replace a running Windows installation because npm may encounter locked files. Stop ZevaiRouter first, or re-run without ZEVAI_SKIP_RESTART."
  }
  if ($WasRunning) {
    try {
      $preHealth = Invoke-JsonEndpoint -TargetPort $Port -Path "/api/health" -TimeoutSec 5
      $preVersion = Invoke-JsonEndpoint -TargetPort $Port -Path "/api/version?local=1" -TimeoutSec 12
    } catch {
      throw "The running ZevaiRouter did not pass the pre-update health/version check. Refusing downtime: $($_.Exception.Message)"
    }
    if ($preHealth.ok -ne $true -or "$($preVersion.currentVersion)" -ne $PreviousVersion -or "$($preVersion.installedVersion)" -ne $PreviousVersion -or "$($preVersion.buildVersion)" -ne $PreviousVersion -or $preVersion.buildMismatch -eq $true) {
      throw "The running ZevaiRouter is unhealthy or version-mismatched. Refusing to replace a state that cannot be verified for rollback."
    }
    Write-Host "  running local router detected (tray=$WasTray, roots=$($existingRoots.Count))"
  }
  if ($PreviousVersion) {
    Write-Host "  installed: zevairouter@$PreviousVersion (working=$HadWorkingInstall)"
  }

  New-Item -ItemType Directory -Force -Path $StageDir | Out-Null
  Write-Host ""
  Write-Host "=== Downloading before install ===" -ForegroundColor Cyan
  $TargetPackage = Save-NpmPackage -NpmPath $NpmPath -Spec $PackageSpec -Destination (Join-Path $StageDir "target")
  if ($Version -ne "latest" -and $TargetPackage.Version -ne $Version) {
    throw "The release contains zevairouter@$($TargetPackage.Version), expected $Version."
  }
  Assert-ReleaseChecksum -Archive $TargetPackage.Archive -TargetVersion $TargetPackage.Version
  Write-Host "  target zevairouter@$($TargetPackage.Version) staged."

  if ($HadWorkingInstall) {
    if ($PreviousVersion -eq $TargetPackage.Version) {
      $RollbackPackage = $TargetPackage
    } else {
      $RollbackPackage = Save-NpmPackage -NpmPath $NpmPath -Spec $PackageDir -Destination (Join-Path $StageDir "rollback") -ExpectedVersion $PreviousVersion
    }
    Write-Host "  rollback zevairouter@$PreviousVersion staged."
  }

  Write-Host ""
  Write-Host "=== Installing staged package ===" -ForegroundColor Cyan
  $InstallAttempted = $true
  if (-not $SkipRestart -and $WasRunning) {
    # The target and rollback archives are both durable before downtime. Stop
    # the captured tree now so Windows file locks cannot corrupt the update.
    Stop-ScopedRouterProcesses -Snapshot $existingSnapshot -TargetPort $Port -ExpectedCliPath $CliPath
  }
  Install-PackedPackage -NpmPath $NpmPath -Archive $TargetPackage.Archive

  $installedVersion = Get-InstalledVersion $PackageDir
  $installedCliVersion = Get-InstalledCliVersion -NodePath $NodePath -PackageDir $PackageDir
  if ($installedVersion -ne $TargetPackage.Version -or $installedCliVersion -ne $TargetPackage.Version) {
    throw "Installed package verification failed (manifest=$installedVersion, CLI=$installedCliVersion, expected=$($TargetPackage.Version))."
  }
  Assert-PostinstallAndRuntime -NodePath $NodePath -PackageDir $PackageDir -ExpectedVersion $TargetPackage.Version
  Write-Host "  package and CLI: $($TargetPackage.Version)" -ForegroundColor Green

  if ($SkipRestart) {
    Write-Host ""
    Write-Host "  restart skipped by ZEVAI_SKIP_RESTART=1." -ForegroundColor Yellow
    Write-Host "  Endpoint verification was intentionally not claimed; restart ZevaiRouter to activate $($TargetPackage.Version)." -ForegroundColor Yellow
  } else {
    Write-Host ""
    Write-Host "=== Restarting scoped local router ===" -ForegroundColor Cyan
    $Started = Start-LocalRouter -NodePath $NodePath -PackageDir $PackageDir -TargetPort $Port -TrayMode $TargetTrayMode
    Assert-LiveRouter -TargetPort $Port -ExpectedVersion $TargetPackage.Version -StartedProcess $Started.Process
  }

  if ($TargetTrayMode) {
    $autoStartPath = Install-WindowsAutoStart -NodePath $NodePath -CliPath $CliPath -TargetPort $Port
    Write-Host "  auto-start: $autoStartPath" -ForegroundColor Green
  }

  Write-Host ""
  if ($SkipRestart) {
    Write-Host "INSTALL COMPLETE: zevairouter@$($TargetPackage.Version) staged on disk; activation is pending." -ForegroundColor Yellow
  } else {
    Write-Host "DONE: zevairouter@$($TargetPackage.Version) installed, started, and verified." -ForegroundColor Green
  }
  Write-Host "  dashboard: http://127.0.0.1:$Port/dashboard"
  Write-Host "  doctor:    zevai --doctor"
  $bootstrapCommand = '& { $ErrorActionPreference = "Stop"; $url = "https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main/install.ps1"; $file = Join-Path ([IO.Path]::GetTempPath()) ("zevairouter-" + [Guid]::NewGuid().ToString("N") + ".ps1"); $protocol = [Net.ServicePointManager]::SecurityProtocol; try { [Net.ServicePointManager]::SecurityProtocol = $protocol -bor [Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file -TimeoutSec 60; $script = [ScriptBlock]::Create([IO.File]::ReadAllText($file)); & $script } finally { [Net.ServicePointManager]::SecurityProtocol = $protocol; Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue } }'
  Write-Host ("  re-run:    `$env:PORT='{0}'; {1}" -f $Port, $bootstrapCommand)
} catch {
  $originalError = $_.Exception.Message
  $recoveryError = $null
  $recoveryAction = "automatic recovery"

  if ($InstallAttempted -and $HadWorkingInstall -and $RollbackPackage) {
    try {
      Restore-PreviousVersion -NpmPath $NpmPath -NodePath $NodePath -PackageDir $PackageDir -RollbackPackage $RollbackPackage -PreviousVersion $PreviousVersion -WasRunning $WasRunning -WasTray $WasTray -TargetPort $Port
    } catch {
      $recoveryAction = "rollback"
      $recoveryError = $_.Exception.Message
      $KeepStage = $true
    }
  } elseif ($Started) {
    try {
      $failedRoots = @(Get-ZevaiRouterProcesses -TargetPort $Port -ExpectedNodePath $NodePath -ExpectedCliPath $CliPath)
      if ($failedRoots.Count -gt 0) {
        $failedSnapshot = @(Get-ScopedProcessSnapshot -RootProcesses $failedRoots)
        Stop-ScopedRouterProcesses -Snapshot $failedSnapshot -TargetPort $Port -ExpectedCliPath $CliPath
      }
    } catch {
      $recoveryAction = "failed-start cleanup"
      $recoveryError = $_.Exception.Message
      $KeepStage = $true
    }
  }

  Write-Host ""
  Write-Host "INSTALL FAILED: $originalError" -ForegroundColor Red
  if ($recoveryError) {
    Write-Host "RECOVERY FAILED ($recoveryAction): $recoveryError" -ForegroundColor Red
    Write-Host "Rollback artifacts preserved at: $StageDir" -ForegroundColor Yellow
    throw "ZevaiRouter install failed and $recoveryAction also failed."
  }
  if ($InstallAttempted -and $HadWorkingInstall) {
    Write-Host "The previous working version ($PreviousVersion) was preserved/restored." -ForegroundColor Yellow
  }
  throw "ZevaiRouter install failed: $originalError"
} finally {
  if ($InstallLock) { $InstallLock.Dispose() }
  if (-not $KeepStage -and (Test-Path -LiteralPath $StageDir)) {
    Remove-Item -LiteralPath $StageDir -Recurse -Force -ErrorAction SilentlyContinue
  }
}
}
