#!/usr/bin/env bash
# ZevaiRouter installer for macOS and Linux.
#
#   bash -c 'set -Eeuo pipefail; zevai_installer="$(mktemp)"; zevai_cleanup(){ rm -f -- "$zevai_installer"; }; trap zevai_cleanup EXIT; curl --proto "=https" --tlsv1.2 --retry 3 --retry-delay 1 -fsSL https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main/install.sh -o "$zevai_installer"; bash -n "$zevai_installer"; bash "$zevai_installer"'
#
# Environment:
#   PORT=1997
#   ZEVAI_HOST=127.0.0.1|0.0.0.0
#     Default: 0.0.0.0 for root systemd service installs (remote access is the
#     point of a server install), 127.0.0.1 for desktop/unprivileged installs.
#   ZEVAI_VERSION=latest|1.0.154
#   ZEVAI_SKIP_SERVICE=1
#   ZEVAI_SKIP_RESTART=1
#   ZEVAI_SKIP_BROWSERS=1
#   ZEVAI_INSTALL_NODE=0|1|auto
#   ZEVAI_RESTART_MODE=auto|tray|server|none

set -Eeuo pipefail

if [ "${PORT+x}" = x ] && [ -n "${PORT:-}" ]; then
  PORT_EXPLICIT=1
else
  PORT_EXPLICIT=0
fi
if [ "${ZEVAI_HOST+x}" = x ] && [ -n "${ZEVAI_HOST:-}" ]; then
  BIND_HOST_EXPLICIT=1
else
  BIND_HOST_EXPLICIT=0
fi
PORT="${PORT:-1997}"
# Resolved after OS detection — the default depends on whether this is a server
# install. An explicit ZEVAI_HOST always wins.
BIND_HOST="${ZEVAI_HOST:-}"
VERSION="${ZEVAI_VERSION:-latest}"
SKIP_SERVICE="${ZEVAI_SKIP_SERVICE:-0}"
SKIP_RESTART="${ZEVAI_SKIP_RESTART:-0}"
SKIP_BROWSERS="${ZEVAI_SKIP_BROWSERS:-0}"
INSTALL_NODE="${ZEVAI_INSTALL_NODE:-auto}"
RESTART_MODE="${ZEVAI_RESTART_MODE:-auto}"
MIN_NODE_MAJOR=22
MIN_NODE_MINOR=5
RELEASES_URL="https://github.com/Verifiedlabs/zevairouter-releases/releases"
RAW_BASE="https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main"
SERVICE_ENV_DIR="/etc/zevairouter"
SERVICE_ENV_FILE="${SERVICE_ENV_DIR}/zevairouter.env"
UNIT="/etc/systemd/system/zevairouter.service"

NODE_SETUP_TMP=""
NODE_DOWNLOAD_TMP=""
RELEASE_TMP=""
RELEASE_FILE=""
RELEASE_VERSION=""
UNIT_TMP=""
SERVICE_ENV_TMP=""
INSTALL_ROLLBACK_DIR=""
INSTALL_ROLLBACK_ARMED=0
INSTALL_ROLLBACK_VERSION=""
INSTALL_ROLLBACK_MODE=none

cleanup() {
  [ -z "$NODE_SETUP_TMP" ] || rm -f -- "$NODE_SETUP_TMP"
  [ -z "$NODE_DOWNLOAD_TMP" ] || rm -rf -- "$NODE_DOWNLOAD_TMP"
  [ -z "$RELEASE_TMP" ] || rm -rf -- "$RELEASE_TMP"
  [ -z "$UNIT_TMP" ] || rm -f -- "$UNIT_TMP"
  [ -z "$SERVICE_ENV_TMP" ] || rm -f -- "$SERVICE_ENV_TMP"
  if [ -n "$INSTALL_ROLLBACK_DIR" ] && [ "$INSTALL_ROLLBACK_ARMED" -eq 0 ]; then
    rm -rf -- "$INSTALL_ROLLBACK_DIR"
  fi
}

on_exit() {
  local status=$?
  trap - EXIT
  if [ "$status" -ne 0 ] && [ "$INSTALL_ROLLBACK_ARMED" -eq 1 ]; then
    warn "installation failed; restoring the previously working ZevaiRouter"
    restore_install_rollback \
      || warn "automatic rollback failed; the backup remains at $INSTALL_ROLLBACK_DIR until cleanup"
  fi
  cleanup
  exit "$status"
}
trap on_exit EXIT

ok()   { printf '  OK %s\n' "$*"; }
warn() { printf '  WARN %s\n' "$*" >&2; }
fail() { printf '  ERROR %s\n' "$*" >&2; exit 1; }
log()  { printf '\n=== %s ===\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

OS="$(uname -s 2>/dev/null || printf unknown)"
case "$OS" in
  Darwin) OS_ID=mac; OS_LABEL=macOS ;;
  Linux) OS_ID=linux; OS_LABEL=Linux ;;
  *) fail "Unsupported operating system: $OS" ;;
esac

existing_macos_launch_agent() {
  local plist
  [ "$OS_ID" = mac ] && [ -n "${HOME:-}" ] || return 1
  for plist in \
    "${HOME}/Library/LaunchAgents/com.zevairouter.autostart.plist" \
    "${HOME}/Library/LaunchAgents/com.zevai.tray.plist"; do
    if [ -f "$plist" ]; then
      printf '%s\n' "$plist"
      return 0
    fi
  done
  return 1
}

existing_macos_argument() {
  local flag="$1" plist="${MACOS_PERSISTENT_PLIST:-}"
  [ -n "$plist" ] && [ -f "$plist" ] || return 1
  awk -v expected="$flag" '
    /^[[:space:]]*<key>ProgramArguments<\/key>[[:space:]]*$/ {
      if (waiting_for_array || in_arguments || arguments_seen) invalid=1
      waiting_for_array=1
      next
    }
    waiting_for_array {
      if ($0 ~ /^[[:space:]]*$/) next
      if ($0 ~ /^[[:space:]]*<array>[[:space:]]*$/) {
        waiting_for_array=0
        in_arguments=1
        arguments_seen++
        next
      }
      invalid=1
      waiting_for_array=0
      next
    }
    in_arguments {
      if ($0 ~ /^[[:space:]]*$/) next
      if ($0 ~ /^[[:space:]]*<\/array>[[:space:]]*$/) {
        if (waiting_for_value) invalid=1
        waiting_for_value=0
        in_arguments=0
        arguments_closed++
        next
      }
      value=$0
      if (value !~ /^[[:space:]]*<string>.*<\/string>[[:space:]]*$/) {
        invalid=1
        next
      }
      sub(/^[[:space:]]*<string>/, "", value)
      sub(/<\/string>[[:space:]]*$/, "", value)
      if (waiting_for_value) {
        candidate=value
        candidate_count++
        waiting_for_value=0
        next
      }
      if (value == expected) {
        flag_count++
        waiting_for_value=1
      }
    }
    END {
      if (invalid || waiting_for_array || in_arguments || arguments_seen != arguments_closed) {
        print "__INVALID_PROGRAM_ARGUMENTS__"
      } else if (flag_count > 1 || candidate_count > 1 || flag_count != candidate_count) {
        print "__AMBIGUOUS_ARGUMENT__"
      } else if (flag_count == 1) {
        print candidate
      }
    }
  ' "$plist"
}

MACOS_PERSISTENT_PLIST=""
if [ "$OS_ID" = mac ]; then
  MACOS_PERSISTENT_PLIST="$(existing_macos_launch_agent || true)"
fi

existing_persistent_port() {
  local candidate=""
  if [ "$OS_ID" = linux ] && [ -f "$UNIT" ]; then
    candidate="$(sed -n 's/^Environment="PORT=\([0-9][0-9]*\)"$/\1/p' "$UNIT" | tail -n 1)"
  elif [ "$OS_ID" = mac ]; then
    candidate="$(existing_macos_argument --port || true)"
  fi
  [[ "$candidate" =~ ^[0-9]+$ ]] || return 1
  (( candidate >= 1 && candidate <= 65535 )) || return 1
  printf '%s\n' "$candidate"
}

existing_persistent_host() {
  local candidate=""
  [ "$OS_ID" = mac ] || return 1
  candidate="$(existing_macos_argument --host || true)"
  case "$candidate" in
    127.0.0.1|0.0.0.0) printf '%s\n' "$candidate" ;;
    *) return 1 ;;
  esac
}

if [ "$PORT_EXPLICIT" -eq 0 ]; then
  persisted_port="$(existing_persistent_port || true)"
  if [ -n "$persisted_port" ]; then
    PORT="$persisted_port"
    ok "preserving configured port $PORT"
  fi
fi
if [ "$BIND_HOST_EXPLICIT" -eq 0 ]; then
  persisted_host="$(existing_persistent_host || true)"
  if [ -n "$persisted_host" ]; then
    BIND_HOST="$persisted_host"
    ok "preserving configured bind host $BIND_HOST"
  fi
fi

systemd_operational() {
  [ "$OS_ID" = linux ] && have systemctl && [ -d /run/systemd/system ] \
    && systemctl show-environment >/dev/null 2>&1
}

# Server installs (root Linux with an operational systemd service) exist to be
# reached from elsewhere, so they bind every interface. Desktop, unprivileged,
# and service-less installs (containers, WSL) stay on loopback: those fall back
# to the built-in default dashboard password, and binding them to the network
# would expose that. An explicit ZEVAI_HOST or a persisted host always takes
# precedence over both defaults.
server_install_expected() {
  [ "$OS_ID" = linux ] && [ "$(id -u)" -eq 0 ] && [ "$SKIP_SERVICE" != 1 ] \
    && systemd_operational
}
if [ -z "$BIND_HOST" ]; then
  if server_install_expected; then
    BIND_HOST=0.0.0.0
  else
    BIND_HOST=127.0.0.1
  fi
fi

[[ "$PORT" =~ ^[0-9]+$ ]] || fail "PORT must be an integer"
(( PORT >= 1 && PORT <= 65535 )) || fail "PORT must be between 1 and 65535"
case "$BIND_HOST" in
  127.0.0.1|0.0.0.0) ;;
  *) fail "ZEVAI_HOST must be 127.0.0.1 or 0.0.0.0" ;;
esac
case "$RESTART_MODE" in
  auto|tray|server|none) ;;
  *) fail "ZEVAI_RESTART_MODE must be auto, tray, server, or none" ;;
esac

node_is_supported() {
  local bin="$1" version major minor
  [ -x "$bin" ] || return 1
  version="$("$bin" -p 'process.versions.node' 2>/dev/null || true)"
  [[ "$version" =~ ^([0-9]+)\.([0-9]+)\. ]] || return 1
  major="${BASH_REMATCH[1]}"
  minor="${BASH_REMATCH[2]}"
  (( major > MIN_NODE_MAJOR || (major == MIN_NODE_MAJOR && minor >= MIN_NODE_MINOR) ))
}

ca_certificates_ready() {
  [ -s /etc/ssl/certs/ca-certificates.crt ] || [ -s /etc/pki/tls/certs/ca-bundle.crt ]
}

APT_UPDATED=0
apt_update_once() {
  if [ "$APT_UPDATED" -eq 0 ]; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    APT_UPDATED=1
  fi
}

ensure_base_tools() {
  if [ "$OS_ID" = linux ] && [ "$(id -u)" -eq 0 ] && have apt-get; then
    if ! have curl || ! ca_certificates_ready || ! have tar; then
      log "Base packages"
      apt_update_once
      apt-get install -y curl ca-certificates tar
    fi
  fi
  have curl || fail "curl is required"
  have tar || fail "tar is required"
  ca_certificates_ready || [ "$OS_ID" = mac ] || fail "CA certificates are missing"
}

install_node_with_apt() {
  have apt-get || return 1
  export DEBIAN_FRONTEND=noninteractive
  NODE_SETUP_TMP="$(mktemp "${TMPDIR:-/tmp}/zevai-nodesource.XXXXXX")"
  curl --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 -fsSL \
    https://deb.nodesource.com/setup_22.x -o "$NODE_SETUP_TMP"
  bash -n "$NODE_SETUP_TMP"
  bash "$NODE_SETUP_TMP"
  apt-get install -y nodejs
  rm -f -- "$NODE_SETUP_TMP"
  NODE_SETUP_TMP=""
}

sha256_file() {
  if have sha256sum; then
    sha256sum "$1" | awk '{print $1}'
  elif have shasum; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    return 1
  fi
}

install_user_node() {
  local dist_os dist_arch manifest archive expected actual install_base release stage
  case "$OS_ID" in
    mac) dist_os=darwin ;;
    linux) dist_os=linux ;;
  esac
  case "$(uname -m)" in
    x86_64|amd64) dist_arch=x64 ;;
    arm64|aarch64) dist_arch=arm64 ;;
    *) fail "No official Node binary bootstrap for architecture $(uname -m)" ;;
  esac

  have sha256sum || have shasum || fail "sha256sum or shasum is required to verify Node"
  log "Install verified Node 22 into the user prefix"
  manifest="$(curl --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 -fLSs \
    https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt)"
  archive="$(printf '%s\n' "$manifest" | awk -v tail="-${dist_os}-${dist_arch}.tar.gz" '
    substr($2, length($2) - length(tail) + 1) == tail { print $2; exit }
  ')"
  [ -n "$archive" ] || fail "Could not find the Node 22 archive in the checksum manifest"
  expected="$(printf '%s\n' "$manifest" | awk -v file="$archive" '$2 == file { print $1; exit }')"
  [[ "$expected" =~ ^[0-9a-fA-F]{64}$ ]] || fail "Invalid Node checksum manifest"

  NODE_DOWNLOAD_TMP="$(mktemp -d "${TMPDIR:-/tmp}/zevai-node.XXXXXX")"
  curl --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 -fSL \
    "https://nodejs.org/dist/latest-v22.x/${archive}" -o "${NODE_DOWNLOAD_TMP}/${archive}"
  actual="$(sha256_file "${NODE_DOWNLOAD_TMP}/${archive}")"
  [ "$actual" = "$expected" ] || fail "Node archive checksum mismatch"

  install_base="${HOME:?HOME is required}/.local/lib/zevai-node"
  release="${install_base}/${archive%.tar.gz}"
  mkdir -p "$install_base" "$HOME/.local/bin"
  if [ -e "$release" ]; then
    node_is_supported "$release/bin/node" || fail "Existing Node bootstrap is invalid: $release"
  else
    stage="${NODE_DOWNLOAD_TMP}/stage"
    mkdir -p "$stage"
    tar -xzf "${NODE_DOWNLOAD_TMP}/${archive}" -C "$stage" --strip-components=1
    node_is_supported "$stage/bin/node" || fail "Downloaded Node runtime failed validation"
    mv "$stage" "$release"
  fi
  ln -sfn "$release" "$install_base/current"
  ln -sfn "$install_base/current/bin/node" "$HOME/.local/bin/node"
  ln -sfn "$install_base/current/bin/npm" "$HOME/.local/bin/npm"
  ln -sfn "$install_base/current/bin/npx" "$HOME/.local/bin/npx"
  export PATH="$HOME/.local/bin:$install_base/current/bin:${PATH:-/usr/bin:/bin}"

  rm -rf -- "$NODE_DOWNLOAD_TMP"
  NODE_DOWNLOAD_TMP=""
}

ensure_node() {
  local current="" brew_prefix="" want_install=1
  if have node; then current="$(command -v node)"; fi
  if [ -n "$current" ] && node_is_supported "$current" && have npm; then
    return 0
  fi

  case "$INSTALL_NODE" in
    0|false|no|NO) want_install=0 ;;
    1|true|yes|YES|auto) want_install=1 ;;
    *) fail "ZEVAI_INSTALL_NODE must be auto, 0, or 1" ;;
  esac
  [ "$want_install" -eq 1 ] || fail "Node.js >=${MIN_NODE_MAJOR}.${MIN_NODE_MINOR} and npm are required"

  if [ "$OS_ID" = linux ] && [ "$(id -u)" -eq 0 ] && have apt-get; then
    log "Install Node.js 22 with NodeSource"
    install_node_with_apt
  elif [ "$OS_ID" = mac ] && have brew; then
    log "Install Node.js with Homebrew"
    if ! brew install node; then
      brew upgrade node || warn "Homebrew could not provide Node; trying the verified user-local runtime"
    fi
    brew_prefix="$(brew --prefix node 2>/dev/null || true)"
    [ -z "$brew_prefix" ] || export PATH="$brew_prefix/bin:$PATH"
  else
    install_user_node
  fi

  current="$(command -v node 2>/dev/null || true)"
  if [ -z "$current" ] || ! node_is_supported "$current" || ! have npm; then
    # Distro packages or an old PATH can still leave the wrong runtime active.
    install_user_node
    current="$(command -v node 2>/dev/null || true)"
  fi
  [ -n "$current" ] && node_is_supported "$current" && have npm \
    || fail "Node.js >=${MIN_NODE_MAJOR}.${MIN_NODE_MINOR} with npm is still unavailable"
}

select_npm_prefix() {
  local detected parent
  detected="$("$NPM_BIN" prefix -g 2>/dev/null | awk 'NF { last=$0 } END { print last }' || true)"
  case "$detected" in
    /*) ;;
    *) detected="" ;;
  esac
  [ -n "$detected" ] || detected="$(dirname "$(dirname "$NODE_BIN")")"
  case "$detected" in
    "${HOME:?HOME is required}/.local/lib/zevai-node"|"$HOME/.local/lib/zevai-node/"*)
      detected="$HOME/.local"
      ;;
  esac
  parent="$(dirname "$detected")"
  if { [ -d "$detected" ] && [ -w "$detected" ]; } \
      || { [ ! -e "$detected" ] && [ -d "$parent" ] && [ -w "$parent" ]; }; then
    GLOBAL_PREFIX="$detected"
    NPM_EXPLICIT_PREFIX=0
  else
    GLOBAL_PREFIX="${HOME:?HOME is required}/.local"
    mkdir -p "$GLOBAL_PREFIX"
    NPM_EXPLICIT_PREFIX=1
    warn "npm global prefix is not writable; using $GLOBAL_PREFIX"
  fi
  GLOBAL_ROOT="${GLOBAL_PREFIX}/lib/node_modules"
  GLOBAL_BIN="${GLOBAL_PREFIX}/bin"
  export PATH="$GLOBAL_BIN:$NODE_DIR:${PATH:-/usr/bin:/bin}"
  if [ "$GLOBAL_BIN" = "$HOME/.local/bin" ]; then
    persist_local_bin_path
  fi
}

append_posix_path_profile() {
  local profile="$1"
  if [ -e "$profile" ] && [ ! -f "$profile" ]; then
    warn "cannot persist CLI PATH because $profile is not a regular file"
    return 1
  fi
  if [ -f "$profile" ] && grep -Fq '# ZevaiRouter CLI path' "$profile"; then
    return 0
  fi
  if ! printf '%s\n' \
      '' \
      '# ZevaiRouter CLI path' \
      'case ":${PATH:-}:" in' \
      '  *":$HOME/.local/bin:"*) ;;' \
      '  *) export PATH="$HOME/.local/bin:${PATH:-/usr/bin:/bin}" ;;' \
      'esac' >> "$profile"; then
    warn "could not persist CLI PATH in $profile"
    return 1
  fi
}

persist_local_bin_path() {
  local shell_name="${SHELL##*/}" persisted=0
  case "$shell_name" in
    zsh)
      append_posix_path_profile "$HOME/.zprofile" && persisted=1 || true
      append_posix_path_profile "$HOME/.zshrc" && persisted=1 || true
      ;;
    bash)
      append_posix_path_profile "$HOME/.profile" && persisted=1 || true
      append_posix_path_profile "$HOME/.bashrc" && persisted=1 || true
      ;;
    fish)
      local fish_dir="$HOME/.config/fish/conf.d"
      local fish_profile="$fish_dir/zevairouter.fish"
      if ! mkdir -p "$fish_dir"; then
        warn "could not create $fish_dir; add ~/.local/bin to fish PATH manually"
        return 0
      fi
      if [ -e "$fish_profile" ] && [ ! -f "$fish_profile" ]; then
        warn "cannot persist CLI PATH because $fish_profile is not a regular file"
        return 0
      fi
      if printf '%s\n' \
          '# ZevaiRouter CLI path' \
          'if not contains -- $HOME/.local/bin $PATH' \
          '    set -gx PATH $HOME/.local/bin $PATH' \
          'end' > "$fish_profile"; then
        persisted=1
      else
        warn "could not persist CLI PATH in $fish_profile"
      fi
      ;;
    *)
      append_posix_path_profile "$HOME/.profile" && persisted=1 || true
      warn "persisted ~/.local/bin in ~/.profile; add it to $shell_name manually if that shell does not read ~/.profile"
      ;;
  esac
  if [ "$persisted" -eq 1 ]; then
    ok "CLI PATH persisted for future shells"
  else
    warn "~/.local/bin is active now but could not be persisted; add it to your shell PATH"
  fi
}

# Fetches the release and the SHA-256 published with it. Runs before anything on
# this machine changes, so a bad or partial download leaves it as it was.
download_release() {
  local name latest expected actual
  log "Download ZevaiRouter"
  RELEASE_VERSION="${VERSION#v}"
  if [ "$VERSION" = latest ]; then
    latest="$(curl --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 -fsS \
      -o /dev/null -w '%{redirect_url}' "${RELEASES_URL}/latest")" \
      || fail "Could not look up the latest ZevaiRouter release"
    RELEASE_VERSION="${latest#"${RELEASES_URL}/tag/v"}"
  fi
  [[ "$RELEASE_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$ ]] \
    || fail "Not a ZevaiRouter release version: ${RELEASE_VERSION:-empty}"

  RELEASE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/zevai-release.XXXXXX")"
  RELEASE_TMP="$(cd "$RELEASE_TMP" && pwd -P)"
  name="zevairouter-${RELEASE_VERSION}.tgz"
  RELEASE_FILE="${RELEASE_TMP}/${name}"
  curl --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 -fSL \
    "${RELEASES_URL}/download/v${RELEASE_VERSION}/${name}" -o "$RELEASE_FILE" \
    || fail "Could not download ZevaiRouter $RELEASE_VERSION"
  curl --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 -fsSL \
    "${RELEASES_URL}/download/v${RELEASE_VERSION}/${name}.sha256" -o "${RELEASE_FILE}.sha256" \
    || fail "Could not download the checksum of ZevaiRouter $RELEASE_VERSION; nothing was installed"

  expected="$(awk -v file="$name" '$2 == file || $2 == "*" file { print $1; exit }' "${RELEASE_FILE}.sha256")"
  [[ "$expected" =~ ^[0-9a-f]{64}$ ]] \
    || fail "ZevaiRouter $RELEASE_VERSION has no valid checksum; nothing was installed"
  actual="$(sha256_file "$RELEASE_FILE")" \
    || fail "sha256sum or shasum is required to verify ZevaiRouter"
  [ "$actual" = "$expected" ] \
    || fail "The download does not match the published SHA-256 of ZevaiRouter $RELEASE_VERSION; nothing was installed"
  ok "SHA-256 verified for zevairouter $RELEASE_VERSION"
}

run_direct_npm_install() {
  if [ "$NPM_EXPLICIT_PREFIX" -eq 1 ]; then
    ZEVAI_MINIMAL_POSTINSTALL=1 "$NPM_BIN" install -g "$RELEASE_FILE" \
      --prefer-online --no-audit --no-fund --prefix "$GLOBAL_PREFIX"
  else
    ZEVAI_MINIMAL_POSTINSTALL=1 "$NPM_BIN" install -g "$RELEASE_FILE" \
      --prefer-online --no-audit --no-fund
  fi
}

snapshot_existing_install() {
  local package_dir commands runtime_pids
  package_dir="${GLOBAL_ROOT}/zevairouter"
  [ -f "${package_dir}/package.json" ] || return 0
  [ -f "${package_dir}/cli/cli.js" ] || {
    warn "existing ZevaiRouter package is incomplete; no working version is available to snapshot"
    return 0
  }
  [ -x "${GLOBAL_BIN}/zevai" ] || {
    warn "existing ZevaiRouter shim is incomplete; no working version is available to snapshot"
    return 0
  }

  INSTALL_ROLLBACK_VERSION="$("$NODE_BIN" "${package_dir}/cli/cli.js" --version 2>/dev/null || true)"
  [[ "$INSTALL_ROLLBACK_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]] || {
    INSTALL_ROLLBACK_VERSION=""
    warn "existing ZevaiRouter version could not be validated; update will continue without rollback"
    return 0
  }

  INSTALL_ROLLBACK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/zevai-install-rollback.XXXXXX")"
  tar -C "$GLOBAL_ROOT" -cpf "${INSTALL_ROLLBACK_DIR}/package.tar" zevairouter
  tar -C "$GLOBAL_BIN" -cpf "${INSTALL_ROLLBACK_DIR}/bin.tar" zevai

  INSTALL_ROLLBACK_MODE=none
  if systemd_operational && unit_is_zevairouter \
      && systemctl is-active --quiet zevairouter.service; then
    INSTALL_ROLLBACK_MODE=service
    cp -p -- "$UNIT" "${INSTALL_ROLLBACK_DIR}/systemd-unit"
  else
    commands="$(list_zevai_commands "${package_dir}/cli/cli.js" || true)"
    if [ -n "$commands" ]; then
      if printf '%s\n' "$commands" | grep -Eq -- '(^|[[:space:]])(--tray|-t)([[:space:]]|$)'; then
        INSTALL_ROLLBACK_MODE=tray
      else
        INSTALL_ROLLBACK_MODE=server
      fi
    else
      runtime_pids="$(list_macos_zevai_runtime_pids || true)"
      if [ -n "$runtime_pids" ]; then
        if [ -n "${MACOS_PERSISTENT_PLIST:-}" ] \
            && [ -f "$MACOS_PERSISTENT_PLIST" ] \
            && grep -Fq -- "<string>${package_dir}/cli/cli.js</string>" "$MACOS_PERSISTENT_PLIST" \
            && grep -Eq -- '<string>(--tray|-t)</string>' "$MACOS_PERSISTENT_PLIST"; then
          INSTALL_ROLLBACK_MODE=tray
        else
          INSTALL_ROLLBACK_MODE=server
        fi
      fi
    fi
  fi

  INSTALL_ROLLBACK_ARMED=1
  ok "rollback snapshot ready for zevairouter $INSTALL_ROLLBACK_VERSION"
}

install_package() {
  local safe_installer
  download_release
  # The npm recovery steps come from the release just verified. The installed
  # copy may be older and would download again without checking.
  safe_installer="${RELEASE_TMP}/package/cli/hooks/safeGlobalInstall.js"
  snapshot_existing_install
  log "Install zevairouter $RELEASE_VERSION into $GLOBAL_PREFIX"
  if [ "$INSTALL_ROLLBACK_ARMED" -eq 1 ] \
      && tar -xzf "$RELEASE_FILE" -C "$RELEASE_TMP" package/cli/hooks 2>/dev/null \
      && grep -Fq -- '--artifact' "$safe_installer"; then
    if ! npm_config_prefix="$GLOBAL_PREFIX" ZEVAI_MINIMAL_POSTINSTALL=1 \
        "$NODE_BIN" "$safe_installer" --version "$RELEASE_VERSION" \
        --artifact "$RELEASE_FILE" --external-rollback; then
      fail "safe npm update failed; the previous package will be restored"
    fi
  elif ! run_direct_npm_install; then
    fail "npm install failed; the installer will not delete the previous package"
  fi

  ZEVAI_CLI="${GLOBAL_ROOT}/zevairouter/cli/cli.js"
  ZEVAI_BIN="${GLOBAL_BIN}/zevai"
  [ -f "$ZEVAI_CLI" ] || fail "Package installed without cli/cli.js at $ZEVAI_CLI"
  [ -x "$ZEVAI_BIN" ] || fail "Package installed without an executable zevai shim at $ZEVAI_BIN"
  INSTALLED_VERSION="$("$NODE_BIN" "$ZEVAI_CLI" --version 2>/dev/null || true)"
  [[ "$INSTALLED_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]] \
    || fail "Installed ZevaiRouter did not report a valid version"
  [ "$INSTALLED_VERSION" = "$RELEASE_VERSION" ] \
    || fail "Requested zevairouter $RELEASE_VERSION but npm installed $INSTALLED_VERSION"
  ok "zevairouter $INSTALLED_VERSION ($ZEVAI_CLI)"
}

# OpenCode Free only accepts requests sent from the Bun runtime, so the router
# runs those requests through a `bun` child process. Optional: everything else
# works without it.
ensure_bun() {
  if have bun; then
    ok "bun $(bun --version 2>/dev/null) ($(command -v bun))"
    return 0
  fi
  log "Install Bun (used for OpenCode Free)"
  local status=0
  if [ "$NPM_EXPLICIT_PREFIX" -eq 1 ]; then
    "$NPM_BIN" install -g bun --no-audit --no-fund --prefix "$GLOBAL_PREFIX" || status=$?
  else
    "$NPM_BIN" install -g bun --no-audit --no-fund || status=$?
  fi
  if [ "$status" -eq 0 ] && have bun; then
    ok "bun $(bun --version 2>/dev/null) ($(command -v bun))"
  else
    warn "Bun install failed; OpenCode Free models will error until Bun is installed (https://bun.sh)"
  fi
}

prepare_runtime_packages() {
  local hook runtime_nm
  hook="${GLOBAL_ROOT}/zevairouter/cli/hooks/postinstall.js"
  runtime_nm="${DATA_DIR:-${HOME:?HOME is required}/.zevai}/runtime/node_modules"
  log "Prepare optional runtime packages"
  if [ ! -f "$hook" ]; then
    warn "Runtime hook is missing; optional packages will self-install on first use"
    return 0
  fi
  if [ "$SKIP_BROWSERS" = 1 ]; then
    ZEVAI_MINIMAL_POSTINSTALL=1 "$NODE_BIN" "$hook" \
      || warn "Optional runtime preparation failed; core routing remains available"
    ok "minimal runtime checked; browser packages and binary remain first-use downloads"
    return 0
  fi

  ZEVAI_MINIMAL_POSTINSTALL=0 "$NODE_BIN" "$hook" \
    || warn "Optional runtime preparation failed; features retry on first use"
  if [ -f "$runtime_nm/cloakbrowser/package.json" ] \
      && [ -f "$runtime_nm/playwright-core/package.json" ] \
      && [ -f "$runtime_nm/mmdb-lib/package.json" ]; then
    ok "CloakBrowser npm runtime packages present; browser binary may download on first automation"
  else
    warn "CloakBrowser npm runtime is incomplete; first automation will retry installation"
  fi
}

unit_is_zevairouter() {
  [ -f "$UNIT" ] \
    && grep -Eqi '(^|[^[:alnum:]_])zevai(router)?([^[:alnum:]_]|$)' "$UNIT"
}

random_hex() {
  local bytes="$1" value=""
  if have openssl; then
    value="$(openssl rand -hex "$bytes" 2>/dev/null || true)"
  fi
  if [ -z "$value" ] && [ -r /dev/urandom ]; then
    value="$(od -An -N "$bytes" -tx1 /dev/urandom | tr -d ' \n')"
  fi
  [ "${#value}" -eq $((bytes * 2)) ] && [[ "$value" =~ ^[0-9a-f]+$ ]] || return 1
  printf '%s' "$value"
}

append_service_secret() {
  local key="$1" value="$2"
  SERVICE_ENV_TMP="$(mktemp "${SERVICE_ENV_DIR}/.zevairouter.env.XXXXXX")"
  if [ -f "$SERVICE_ENV_FILE" ]; then
    cat -- "$SERVICE_ENV_FILE" > "$SERVICE_ENV_TMP"
    [ ! -s "$SERVICE_ENV_FILE" ] || printf '\n' >> "$SERVICE_ENV_TMP"
  fi
  # Generated secrets are hexadecimal, so EnvironmentFile quoting is unnecessary.
  printf '%s=%s\n' "$key" "$value" >> "$SERVICE_ENV_TMP"
  chown root:root "$SERVICE_ENV_TMP"
  chmod 0600 "$SERVICE_ENV_TMP"
  mv -f -- "$SERVICE_ENV_TMP" "$SERVICE_ENV_FILE"
  SERVICE_ENV_TMP=""
}

service_secret_value() {
  local key="$1" line value first last
  line="$(grep "^${key}=" "$SERVICE_ENV_FILE" | tail -n 1 || true)"
  value="${line#*=}"
  if [ "${#value}" -ge 2 ]; then
    first="${value:0:1}"
    last="${value: -1}"
    if { [ "$first" = \" ] && [ "$last" = \" ]; } \
        || { [ "$first" = "'" ] && [ "$last" = "'" ]; }; then
      value="${value:1:${#value}-2}"
    fi
  fi
  printf '%s' "$value"
}

ensure_service_env() {
  local initial_password="" jwt_secret="" password_created=0
  [ ! -L "$SERVICE_ENV_DIR" ] || fail "$SERVICE_ENV_DIR must not be a symlink"
  if [ -e "$SERVICE_ENV_DIR" ] && [ ! -d "$SERVICE_ENV_DIR" ]; then
    fail "$SERVICE_ENV_DIR must be a directory"
  fi
  install -d -m 0750 -o root -g root "$SERVICE_ENV_DIR"
  [ ! -L "$SERVICE_ENV_FILE" ] || fail "$SERVICE_ENV_FILE must not be a symlink"
  if [ -e "$SERVICE_ENV_FILE" ] && [ ! -f "$SERVICE_ENV_FILE" ]; then
    fail "$SERVICE_ENV_FILE must be a regular file"
  fi
  if [ -f "$SERVICE_ENV_FILE" ]; then
    chown root:root "$SERVICE_ENV_FILE"
    chmod 0600 "$SERVICE_ENV_FILE"
  fi
  if [ ! -f "$SERVICE_ENV_FILE" ] || ! grep -q '^INITIAL_PASSWORD=' "$SERVICE_ENV_FILE"; then
    if [ "${ZEVAI_GENERATE_INITIAL_PASSWORD:-0}" = "1" ]; then
      initial_password="$(random_hex 12)" || fail "Could not generate INITIAL_PASSWORD"
    else
      initial_password=123456
    fi
    append_service_secret INITIAL_PASSWORD "$initial_password"
    password_created=1
  fi
  if ! grep -q '^JWT_SECRET=' "$SERVICE_ENV_FILE"; then
    jwt_secret="$(random_hex 32)" || fail "Could not generate JWT_SECRET"
    append_service_secret JWT_SECRET "$jwt_secret"
  fi
  initial_password="$(service_secret_value INITIAL_PASSWORD)"
  jwt_secret="$(service_secret_value JWT_SECRET)"
  [ -n "$initial_password" ] || fail "INITIAL_PASSWORD in $SERVICE_ENV_FILE must not be empty"
  [ "${#jwt_secret}" -ge 32 ] || fail "JWT_SECRET in $SERVICE_ENV_FILE must contain at least 32 characters"
  chown root:root "$SERVICE_ENV_FILE"
  chmod 0600 "$SERVICE_ENV_FILE"
  ok "secure service environment preserved at $SERVICE_ENV_FILE (root:root 0600)"
  if [ "$password_created" -eq 1 ]; then
    if [ "$initial_password" = "123456" ]; then
      printf '  Initial dashboard password: 123456\n'
    else
      printf '  Initial dashboard password: %s\n' "$initial_password"
    fi
    printf '  Change it in Dashboard Profile after first login.\n'
  fi
}

ensure_xvfb() {
  local asound atk atk_bridge atspi cups glib gtk
  local -a packages
  [ "$OS_ID" = linux ] || return 0
  if { ! have Xvfb || ! have pgrep || ! linux_browser_runtime_ready; } \
      && [ "$(id -u)" -eq 0 ] && have apt-get; then
    log "Install Linux browser and Xvfb runtime"
    apt_update_once
    asound="$(apt_first_available libasound2t64 libasound2)" \
      || fail "libasound2 is unavailable from the configured apt repositories"
    atk="$(apt_first_available libatk1.0-0t64 libatk1.0-0)" \
      || fail "libatk1.0 is unavailable from the configured apt repositories"
    atk_bridge="$(apt_first_available libatk-bridge2.0-0t64 libatk-bridge2.0-0)" \
      || fail "libatk-bridge2.0 is unavailable from the configured apt repositories"
    atspi="$(apt_first_available libatspi2.0-0t64 libatspi2.0-0)" \
      || fail "libatspi2.0 is unavailable from the configured apt repositories"
    cups="$(apt_first_available libcups2t64 libcups2)" \
      || fail "libcups2 is unavailable from the configured apt repositories"
    glib="$(apt_first_available libglib2.0-0t64 libglib2.0-0)" \
      || fail "libglib2.0 is unavailable from the configured apt repositories"
    gtk="$(apt_first_available libgtk-3-0t64 libgtk-3-0)" \
      || fail "libgtk-3 is unavailable from the configured apt repositories"
    packages=(
      fontconfig fonts-liberation fonts-noto-color-emoji fonts-noto-core
      libcairo2 libcairo-gobject2 libdbus-1-3 libdrm2
      libegl1 libgbm1 libnspr4 libnss3 libpango-1.0-0
      libpangocairo-1.0-0 libudev1 libwayland-client0 libx11-6
      libx11-xcb1 libxcb1 libxcomposite1 libxcursor1 libxdamage1
      libxext6 libxfixes3 libxi6 libxkbcommon0 libxrandr2 libxrender1
      libxshmfence1 libxss1 libxtst6 procps python3 x11-utils xvfb
      "$asound" "$atk" "$atk_bridge" "$atspi" "$cups" "$glib" "$gtk"
    )
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"
  fi
  have Xvfb || fail "Xvfb is required for headed automation on this Linux host"
  have pgrep || fail "pgrep is required to supervise Xvfb :99"
  have xdpyinfo || fail "xdpyinfo is required to verify Xvfb :99 readiness"
}

linux_browser_runtime_ready() {
  local package
  have dpkg-query || return 1
  for package in \
    fontconfig fonts-liberation fonts-noto-color-emoji fonts-noto-core \
    libcairo2 libcairo-gobject2 libdbus-1-3 libdrm2 libegl1 libgbm1 \
    libnspr4 libnss3 libpango-1.0-0 libpangocairo-1.0-0 libudev1 \
    libwayland-client0 libx11-6 libx11-xcb1 libxcb1 libxcomposite1 \
    libxcursor1 libxdamage1 libxext6 libxfixes3 libxi6 libxkbcommon0 \
    libxrandr2 libxrender1 libxshmfence1 libxss1 libxtst6 procps \
    python3 x11-utils xvfb; do
    dpkg_package_installed "$package" || return 1
  done
  dpkg_any_package_installed libasound2t64 libasound2 || return 1
  dpkg_any_package_installed libatk1.0-0t64 libatk1.0-0 || return 1
  dpkg_any_package_installed libatk-bridge2.0-0t64 libatk-bridge2.0-0 || return 1
  dpkg_any_package_installed libatspi2.0-0t64 libatspi2.0-0 || return 1
  dpkg_any_package_installed libcups2t64 libcups2 || return 1
  dpkg_any_package_installed libglib2.0-0t64 libglib2.0-0 || return 1
  dpkg_any_package_installed libgtk-3-0t64 libgtk-3-0 || return 1
}

dpkg_package_installed() {
  [ "$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null || true)" = "install ok installed" ]
}

dpkg_any_package_installed() {
  local package
  for package in "$@"; do
    dpkg_package_installed "$package" && return 0
  done
  return 1
}

apt_first_available() {
  local candidate
  for candidate in "$@"; do
    if apt-cache policy "$candidate" 2>/dev/null \
        | awk '$1 == "Candidate:" && $2 != "(none)" { found=1 } END { exit !found }'; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

render_systemd_unit() {
  local xdpyinfo_bin xvfb_bin executable_path
  xvfb_bin="$(command -v Xvfb)"
  xdpyinfo_bin="$(command -v xdpyinfo)"
  for executable_path in "$NODE_BIN" "$ZEVAI_CLI" "$xvfb_bin" "$xdpyinfo_bin"; do
    if [[ "$executable_path" = *"'"* \
        || "$executable_path" = *'"'* \
        || "$executable_path" = *'\'* \
        || "$executable_path" = *'$'* \
        || "$executable_path" = *'`'* \
        || "$executable_path" = *'%'* \
        || "$executable_path" = *$'\n'* \
        || "$executable_path" = *$'\r'* ]]; then
      fail "systemd executable paths contain unsupported shell characters"
    fi
  done
  UNIT_TMP="$(mktemp "${TMPDIR:-/tmp}/zevairouter.service.XXXXXX")"
  cat > "$UNIT_TMP" <<EOF
[Unit]
Description=ZevaiRouter
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=/root
EnvironmentFile=$SERVICE_ENV_FILE
Environment="PATH=${NODE_DIR}:${GLOBAL_BIN}:/usr/local/bin:/usr/bin:/bin"
Environment="PORT=${PORT}"
Environment="DISPLAY=:99"
Environment="ZEVAI_MINIMAL_POSTINSTALL=1"
Environment="ZEVAI_SERVER_MODE=1"
Environment="ZEVAI_MAX_OLD_SPACE_SIZE=1536"
MemoryMax=2G
ExecStart=/bin/bash -c 'if "$xdpyinfo_bin" -display :99 >/dev/null 2>&1; then :; else owner=0; for candidate in \$\$(pgrep -f "Xvfb[[:space:]]+:99([[:space:]]|$)" || true); do comm=\$\$(cat "/proc/\$\$candidate/comm" 2>/dev/null || true); exe=\$\$(readlink -f "/proc/\$\$candidate/exe" 2>/dev/null || true); if [ "\$\$comm" = Xvfb ] && [ -n "\$\$exe" ]; then owner=1; break; fi; done; [ "\$\$owner" = 0 ] || exit 1; rm -f /tmp/.X99-lock /tmp/.X11-unix/X99; "$xvfb_bin" :99 -screen 0 1280x900x24 -ac -nolisten tcp & pid=\$\$!; ready=0; for _ in {1..30}; do if "$xdpyinfo_bin" -display :99 >/dev/null 2>&1; then ready=1; break; fi; kill -0 "\$\$pid" 2>/dev/null || exit 1; sleep 0.1; done; [ "\$\$ready" = 1 ] || exit 1; fi; exec "$NODE_BIN" "$ZEVAI_CLI" --port "$PORT" --host $BIND_HOST --no-browser --skip-update --log'
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
}

install_systemd_unit() {
  [ ! -L "$UNIT" ] || fail "$UNIT must not be a symlink"
  if [ -e "$UNIT" ] && [ ! -f "$UNIT" ]; then
    fail "$UNIT must be a regular file"
  fi
  ensure_service_env
  ensure_xvfb
  render_systemd_unit
  if [ -f "$UNIT" ] && cmp -s "$UNIT_TMP" "$UNIT"; then
    ok "systemd unit already current"
  else
    install -m 0644 -o root -g root "$UNIT_TMP" "$UNIT"
    ok "installed $UNIT"
  fi
  rm -f -- "$UNIT_TMP"
  UNIT_TMP=""
  systemctl daemon-reload
  systemctl enable zevairouter.service
  if [ "$SKIP_RESTART" = 1 ] || [ "$RESTART_MODE" = none ]; then
    warn "service restart skipped by installer settings"
    return 0
  fi
  systemctl restart zevairouter.service
  systemctl is-active --quiet zevairouter.service \
    || fail "systemd did not keep zevairouter.service active"
}

list_zevai_commands() {
  local cli_path="${1:-${GLOBAL_ROOT}/zevairouter/cli/cli.js}"
  local bin_path="${GLOBAL_BIN}/zevai"
  ps -axo pid=,state=,command= 2>/dev/null | awk -v cli="$cli_path" -v bin="$bin_path" '
    $2 !~ /^Z/ {
      executable=$3
      sub(/^.*\//, "", executable)
      if ((executable == "node" || executable == "nodejs") && ($4 == cli || $4 == bin)) print
    }
  '
}

macos_pid_is_next_server() {
  local pid="$1"
  ps -p "$pid" -o pid=,state=,command= 2>/dev/null | awk -v expected="$pid" '
    $1 == expected && $2 !~ /^Z/ && $3 == "next-server" { found=1 }
    END { exit(found ? 0 : 1) }
  '
}

list_macos_zevai_runtime_pids() {
  local lsof_bin candidates pid metadata matched
  [ "${OS_ID:-}" = mac ] || return 0
  lsof_bin="$(command -v lsof 2>/dev/null || true)"
  if [ -z "$lsof_bin" ] && [ -x /usr/sbin/lsof ]; then
    lsof_bin=/usr/sbin/lsof
  fi
  [ -n "$lsof_bin" ] || return 0
  candidates="$(ps -axo pid=,state=,command= 2>/dev/null | awk '
    $1 ~ /^[0-9]+$/ && $2 !~ /^Z/ && $3 == "next-server" { print $1 }
  ' || true)"
  for pid in $candidates; do
    [[ "$pid" =~ ^[0-9]+$ ]] || continue
    macos_pid_is_next_server "$pid" || continue
    metadata="$("$lsof_bin" -a -p "$pid" -d cwd -Fpcn 2>/dev/null || true)"
    matched="$(printf '%s\n' "$metadata" | awk -v root="$GLOBAL_ROOT" -v expected="$pid" '
      $0 == "p" expected { same_pid=1 }
      $0 == "cnode" { node_process=1 }
      /^n/ { cwd=substr($0, 2) }
      END {
        if (!same_pid || !node_process) exit
        if (cwd == root "/zevairouter/cli/app") {
          print expected
          exit
        }
        prefix=root "/.zevairouter-"
        if (index(cwd, prefix) != 1) exit
        suffix=substr(cwd, length(prefix) + 1)
        slash=index(suffix, "/")
        token=slash > 1 ? substr(suffix, 1, slash - 1) : ""
        tail=slash > 1 ? substr(suffix, slash) : ""
        if (token ~ /^[[:alnum:]_-]+$/ && tail == "/cli/app") print expected
      }
    ')"
    [ "$matched" = "$pid" ] || continue
    macos_pid_is_next_server "$pid" || continue
    printf '%s\n' "$pid"
  done
}

list_zevai_pids() {
  {
    list_zevai_commands | awk '{ print $1 }'
    list_macos_zevai_runtime_pids
  } | awk 'NF && !seen[$1]++ { print $1 }'
}

stop_zevai_processes() {
  local pids remaining attempt
  pids="$(list_zevai_pids || true)"
  [ -n "$pids" ] || return 0
  # shellcheck disable=SC2086
  kill $pids 2>/dev/null || true
  for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    sleep 1
    remaining="$(list_zevai_pids || true)"
    [ -z "$remaining" ] && return 0
  done
  # Only PIDs collected by the scoped ZevaiRouter matchers are force-killed.
  # shellcheck disable=SC2086
  kill -9 $remaining 2>/dev/null || true
  for attempt in {1..30}; do
    sleep 1
    remaining="$(list_zevai_pids || true)"
    [ -z "$remaining" ] && return 0
  done
  return 1
}

restore_install_rollback() {
  local package_dir bin_path failed_package failed_bin restored_version logfile restored_pid
  [ "$INSTALL_ROLLBACK_ARMED" -eq 1 ] || return 0
  [ -f "${INSTALL_ROLLBACK_DIR}/package.tar" ] \
    && [ -f "${INSTALL_ROLLBACK_DIR}/bin.tar" ] \
    || return 1

  package_dir="${GLOBAL_ROOT}/zevairouter"
  bin_path="${GLOBAL_BIN}/zevai"
  failed_package="${INSTALL_ROLLBACK_DIR}/failed-package"
  failed_bin="${INSTALL_ROLLBACK_DIR}/failed-bin"

  if systemd_operational && { [ "$INSTALL_ROLLBACK_MODE" = service ] \
      || { [ -f "$UNIT" ] && grep -Fq -- "${package_dir}/cli/cli.js" "$UNIT"; }; }; then
    if ! systemctl stop zevairouter.service >/dev/null 2>&1; then
      if systemctl is-active --quiet zevairouter.service; then
        return 1
      fi
    fi
  fi
  stop_zevai_processes || return 1

  if [ -e "$package_dir" ] || [ -L "$package_dir" ]; then
    mv -- "$package_dir" "$failed_package" || return 1
  fi
  if ! tar -C "$GLOBAL_ROOT" -xpf "${INSTALL_ROLLBACK_DIR}/package.tar"; then
    if [ -e "$package_dir" ] || [ -L "$package_dir" ]; then
      mv -- "$package_dir" "${INSTALL_ROLLBACK_DIR}/partial-restored-package" || true
    fi
    [ ! -e "$failed_package" ] || mv -- "$failed_package" "$package_dir" || true
    return 1
  fi

  if [ -e "$bin_path" ] || [ -L "$bin_path" ]; then
    mv -- "$bin_path" "$failed_bin" || return 1
  fi
  if ! tar -C "$GLOBAL_BIN" -xpf "${INSTALL_ROLLBACK_DIR}/bin.tar"; then
    [ ! -e "$failed_bin" ] && [ ! -L "$failed_bin" ] \
      || mv -- "$failed_bin" "$bin_path" || true
    return 1
  fi

  restored_version="$("$NODE_BIN" "${package_dir}/cli/cli.js" --version 2>/dev/null || true)"
  [ "$restored_version" = "$INSTALL_ROLLBACK_VERSION" ] || return 1
  INSTALLED_VERSION="$restored_version"

  case "$INSTALL_ROLLBACK_MODE" in
    service)
      [ ! -f "${INSTALL_ROLLBACK_DIR}/systemd-unit" ] \
        || install -m 0644 -o root -g root "${INSTALL_ROLLBACK_DIR}/systemd-unit" "$UNIT" \
        || return 1
      systemctl daemon-reload || return 1
      systemctl restart zevairouter.service || return 1
      wait_for_readiness || return 1
      ;;
    tray|server)
      mkdir -p "${HOME:?HOME is required}/.zevai/logs"
      logfile="${HOME}/.zevai/logs/install-rollback-$(date +%Y%m%d-%H%M%S).log"
      if [ "$INSTALL_ROLLBACK_MODE" = tray ]; then
        nohup "$NODE_BIN" "${package_dir}/cli/cli.js" --tray --port "$PORT" \
          --host "$BIND_HOST" \
          --skip-update >"$logfile" 2>&1 &
      else
        nohup "$NODE_BIN" "${package_dir}/cli/cli.js" --port "$PORT" --host "$BIND_HOST" \
          --no-browser --skip-update --log >"$logfile" 2>&1 &
      fi
      restored_pid=$!
      if ! wait_for_readiness; then
        kill "$restored_pid" 2>/dev/null || true
        return 1
      fi
      ;;
    none) ;;
  esac

  INSTALL_ROLLBACK_ARMED=0
  warn "restored zevairouter $INSTALL_ROLLBACK_VERSION successfully"
  return 0
}

commit_install_rollback() {
  INSTALL_ROLLBACK_ARMED=0
  if [ -n "$INSTALL_ROLLBACK_DIR" ]; then
    rm -rf -- "$INSTALL_ROLLBACK_DIR"
    INSTALL_ROLLBACK_DIR=""
  fi
}

http_response() {
  local path="$1" timeout="$2"
  curl --connect-timeout 1 --max-time "$timeout" -sS \
    -w $'\n%{http_code}' "http://127.0.0.1:${PORT}${path}" 2>/dev/null
}

response_code() { printf '%s' "${1##*$'\n'}"; }
response_body() { printf '%s' "${1%$'\n'*}"; }

json_health_ok() {
  "$NODE_BIN" -e 'try { const v=JSON.parse(process.argv[1]); process.exit(v.ok === true ? 0 : 1); } catch { process.exit(1); }' "$1"
}

json_database_ready() {
  "$NODE_BIN" -e 'try { const v=JSON.parse(process.argv[1]); process.exit(v.database === true ? 0 : 1); } catch { process.exit(1); }' "$1"
}

json_version_matches() {
  "$NODE_BIN" -e 'try { const v=JSON.parse(process.argv[1]); const expected=process.argv[2]; const legacy=["currentVersion","installedVersion","buildVersion","latestVersion"].every((key)=>Object.hasOwn(v,key)) && typeof v.hasUpdate === "boolean" && typeof v.buildMismatch === "boolean"; const own=v.product === "zevairouter" || legacy; const running=v.buildVersion || v.currentVersion; process.exit(own && running === expected && (v.currentVersion === expected || v.installedVersion === expected) && v.buildMismatch !== true ? 0 : 1); } catch { process.exit(1); }' "$1" "$INSTALLED_VERSION"
}

wait_for_readiness() {
  local timeout_seconds="${1:-90}" deadline health="" ready="" version="" code body
  deadline=$((SECONDS + timeout_seconds))
  while (( SECONDS < deadline )); do
    health="$(http_response /api/health 3 || true)"
    code="$(response_code "$health")"
    body="$(response_body "$health")"
    if [ "$code" = 200 ] && json_health_ok "$body"; then
      ready="$(http_response /api/health/ready 4 || true)"
      code="$(response_code "$ready")"
      body="$(response_body "$ready")"
      if { [ "$code" = 200 ] || [ "$code" = 503 ]; } && json_database_ready "$body"; then
        version="$(http_response '/api/version?local=1' 12 || true)"
        code="$(response_code "$version")"
        body="$(response_body "$version")"
        if [ "$code" = 200 ] && json_version_matches "$body"; then
          ok "health, database readiness, and version $INSTALLED_VERSION verified"
          return 0
        fi
      fi
    fi
    sleep 1
  done
  warn "last /api/health response: ${health:-none}"
  warn "last /api/health/ready response: ${ready:-none}"
  warn "last /api/version response: ${version:-none}"
  return 1
}

start_detached() {
  local mode="$1" logdir logfile host="$BIND_HOST"
  logdir="${HOME:?HOME is required}/.zevai/logs"
  mkdir -p "$logdir"
  logfile="${logdir}/install-start-$(date +%Y%m%d-%H%M%S).log"
  stop_zevai_processes || fail "Could not stop the previous ZevaiRouter process"
  if [ "$mode" = tray ]; then
    nohup "$NODE_BIN" "$ZEVAI_CLI" --tray --port "$PORT" --host "$host" \
      --skip-update >"$logfile" 2>&1 &
  else
    nohup "$NODE_BIN" "$ZEVAI_CLI" --port "$PORT" --host "$host" --no-browser --skip-update --log >"$logfile" 2>&1 &
  fi
  STARTED_PID=$!
  if ! wait_for_readiness; then
    kill "$STARTED_PID" 2>/dev/null || true
    fail "ZevaiRouter did not become ready; inspect $logfile"
  fi
  ok "started $mode process (pid $STARTED_PID, log $logfile)"
}

start_macos_tray() {
  local autostart_js
  autostart_js="${GLOBAL_ROOT}/zevairouter/cli/src/cli/tray/autostart.js"
  stop_zevai_processes || fail "Could not stop the previous ZevaiRouter tray process"
  if [ "$SKIP_SERVICE" != 1 ] && [ -f "$autostart_js" ]; then
    if "$NODE_BIN" -e '
      const api = require(process.argv[1]);
      const port = Number(process.argv[3]);
      const host = process.argv[4];
      process.exit(api.enableAutoStart(process.argv[2], { port, host }) ? 0 : 1);
    ' "$autostart_js" "$ZEVAI_CLI" "$PORT" "$BIND_HOST"; then
      if wait_for_readiness 30; then
        ok "macOS LaunchAgent installed and tray started"
        return 0
      fi
      warn "LaunchAgent was written but did not start in this session; using nohup now"
    else
      warn "Could not install the macOS LaunchAgent; using a session process"
    fi
  fi
  start_detached tray
}

log "ZevaiRouter install ($OS_LABEL)"
printf '  user=%s version=%s host=%s port=%s\n' "$(id -un)" "$VERSION" "$BIND_HOST" "$PORT"

ensure_base_tools
ensure_node
NODE_BIN="$(command -v node)"
NPM_BIN="$(command -v npm)"
NODE_DIR="$(dirname "$NODE_BIN")"
export PATH="$NODE_DIR:${PATH:-/usr/bin:/bin}"
node_is_supported "$NODE_BIN" || fail "Active Node runtime is below ${MIN_NODE_MAJOR}.${MIN_NODE_MINOR}"
ok "node $("$NODE_BIN" --version) ($NODE_BIN)"
ok "npm $("$NPM_BIN" --version) ($NPM_BIN)"

NPM_EXPLICIT_PREFIX=0
GLOBAL_PREFIX=""
GLOBAL_ROOT=""
GLOBAL_BIN=""
ZEVAI_CLI=""
ZEVAI_BIN=""
INSTALLED_VERSION=""
STARTED_PID=""
select_npm_prefix
install_package
ensure_bun
prepare_runtime_packages

SERVICE_INSTALLED=0
if [ "$OS_ID" = linux ] && [ "$(id -u)" -eq 0 ] && [ "$SKIP_SERVICE" != 1 ]; then
  if systemd_operational; then
    log "Install systemd service"
    install_systemd_unit
    SERVICE_INSTALLED=1
  else
    warn "systemd manager is not operational; using a non-persistent local process"
  fi
fi

if [ "$SKIP_RESTART" = 1 ]; then
  warn "start/restart skipped; run $ZEVAI_BIN when ready"
elif [ "$RESTART_MODE" = none ]; then
  warn "start/restart disabled by ZEVAI_RESTART_MODE=none"
elif [ "$SERVICE_INSTALLED" -eq 1 ]; then
  wait_for_readiness || {
    systemctl status zevairouter.service --no-pager 2>/dev/null || true
    fail "systemd service failed readiness checks"
  }
else
  MODE="$RESTART_MODE"
  if [ "$MODE" = auto ]; then
    [ "$OS_ID" = mac ] && MODE=tray || MODE=server
  fi
  if [ "$OS_ID" = mac ] && [ "$MODE" = tray ]; then
    start_macos_tray
  else
    start_detached "$MODE"
  fi
fi

# Keep the previous package until every requested startup/readiness check passes.
commit_install_rollback

printf '\n-------- install summary --------\n'
printf '  OS:       %s\n' "$OS_LABEL"
printf '  Node:     %s (%s)\n' "$("$NODE_BIN" --version)" "$NODE_BIN"
printf '  Zevai:    %s (%s)\n' "$INSTALLED_VERSION" "$ZEVAI_CLI"
printf '  Data:     %s\n' "${DATA_DIR:-${HOME:?HOME is required}/.zevai}"
printf '  Runtime:  npm helpers checked; browser binary can download on first automation\n'
if [ "$SERVICE_INSTALLED" -eq 1 ]; then
  printf '  Bind:     %s:%s\n' "$BIND_HOST" "$PORT"
  printf '  Service:  systemd enabled; secrets in %s\n' "$SERVICE_ENV_FILE"
  if [ "$BIND_HOST" = 0.0.0.0 ]; then
    printf '  Dashboard:http://SERVER_IP:%s/dashboard\n' "$PORT"
  else
    printf '  Dashboard:http://127.0.0.1:%s/dashboard (loopback only)\n' "$PORT"
  fi
else
  printf '  Bind:     %s:%s\n' "$BIND_HOST" "$PORT"
  printf '  Dashboard:http://127.0.0.1:%s/dashboard (local)\n' "$PORT"
  if [ "$BIND_HOST" = 0.0.0.0 ]; then
    printf '  LAN:      http://THIS_MACHINE_IP:%s/dashboard\n' "$PORT"
  fi
fi
printf '  Doctor:   %s --doctor\n' "$ZEVAI_BIN"
printf "  Re-run:   bash -c 'set -Eeuo pipefail; zevai_installer=\"\$(mktemp)\"; zevai_cleanup(){ rm -f -- \"\$zevai_installer\"; }; trap zevai_cleanup EXIT; curl --proto \"=https\" --tlsv1.2 --retry 3 --retry-delay 1 -fsSL %s/install.sh -o \"\$zevai_installer\"; bash -n \"\$zevai_installer\"; PORT=%s ZEVAI_HOST=%s bash \"\$zevai_installer\"'\n" "$RAW_BASE" "$PORT" "$BIND_HOST"
printf '%s\n' '---------------------------------'
