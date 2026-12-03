# ZevaiRouter Releases

Official public distribution repository for **ZevaiRouter** — self-hosted AI router with one OpenAI-compatible `/v1` endpoint and web dashboard.

This repository hosts the public installers (`install.sh`, `install.ps1`, `vps-setup.sh`), `CHANGELOG.md`, and verified release tarballs (`.tgz` + `.sha256`) on [GitHub Releases](https://github.com/Verifiedlabs/zevairouter-releases/releases).

## Install

### macOS & Linux

```bash
bash -c 'set -Eeuo pipefail; zevai_installer="$(mktemp)"; zevai_cleanup(){ rm -f -- "$zevai_installer"; }; trap zevai_cleanup EXIT; curl --proto "=https" --tlsv1.2 --retry 3 --retry-delay 1 -fsSL https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main/install.sh -o "$zevai_installer"; bash -n "$zevai_installer"; bash "$zevai_installer"'
```

### Windows (PowerShell 5.1+)

```powershell
& { $ErrorActionPreference = "Stop"; $url = "https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main/install.ps1"; $file = Join-Path ([IO.Path]::GetTempPath()) ("zevairouter-" + [Guid]::NewGuid().ToString("N") + ".ps1"); $protocol = [Net.ServicePointManager]::SecurityProtocol; try { [Net.ServicePointManager]::SecurityProtocol = $protocol -bor [Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file -TimeoutSec 60; $script = [ScriptBlock]::Create([IO.File]::ReadAllText($file)); & $script } finally { [Net.ServicePointManager]::SecurityProtocol = $protocol; Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue } }
```

### Ubuntu / Debian VPS (root)

```bash
apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y curl ca-certificates && bash -c 'set -Eeuo pipefail; zevai_installer="$(mktemp)"; zevai_cleanup(){ rm -f -- "$zevai_installer"; }; trap zevai_cleanup EXIT; curl --proto "=https" --tlsv1.2 --retry 3 --retry-delay 1 -fsSL https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main/vps-setup.sh -o "$zevai_installer"; bash -n "$zevai_installer"; bash "$zevai_installer"'
```

### Direct npm tarball install (Node.js 22.5+)

```bash
npm install -g https://github.com/Verifiedlabs/zevairouter-releases/releases/latest/download/zevairouter-latest.tgz && zevai
```

To install a specific version (for example `1.1.95`):

```bash
npm install -g https://github.com/Verifiedlabs/zevairouter-releases/releases/download/v1.1.95/zevairouter-1.1.95.tgz
```

## Update

```bash
zevai update
```

Or re-run the installer above.

## Verify Tarball Checksum

Every release includes a `.sha256` checksum file alongside the tarball:

```bash
curl -fsSLO https://github.com/Verifiedlabs/zevairouter-releases/releases/download/v<VERSION>/zevairouter-<VERSION>.tgz
curl -fsSLO https://github.com/Verifiedlabs/zevairouter-releases/releases/download/v<VERSION>/zevairouter-<VERSION>.tgz.sha256
sha256sum -c zevairouter-<VERSION>.tgz.sha256
```
