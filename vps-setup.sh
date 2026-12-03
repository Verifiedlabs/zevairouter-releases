#!/usr/bin/env bash
# Strict Ubuntu/Debian VPS bootstrap for ZevaiRouter.
#
#   apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y curl ca-certificates \
#     && bash -c 'set -Eeuo pipefail; zevai_installer="$(mktemp)"; zevai_cleanup(){ rm -f -- "$zevai_installer"; }; trap zevai_cleanup EXIT; curl --proto "=https" --tlsv1.2 --retry 3 --retry-delay 1 -fsSL https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main/vps-setup.sh -o "$zevai_installer"; bash -n "$zevai_installer"; bash "$zevai_installer"'
#
# Optional: ZEVAI_SKIP_SWAP=1 skips the best-effort swapfile setup.

set -Eeuo pipefail

if [ "${PORT+x}" = x ] && [ -n "${PORT:-}" ]; then
  PORT_EXPLICIT=1
else
  PORT_EXPLICIT=0
fi
PORT="${PORT:-1997}"
INSTALL_NODE="${ZEVAI_INSTALL_NODE:-auto}"
SKIP_BROWSERS="${ZEVAI_SKIP_BROWSERS:-0}"
SKIP_SWAP="${ZEVAI_SKIP_SWAP:-0}"
VERSION="${ZEVAI_VERSION:-latest}"
RAW_BASE="https://raw.githubusercontent.com/Verifiedlabs/zevairouter-releases/main"

INSTALLER_TMP=""
SWAP_TMP=""
cleanup() {
  [ -z "$INSTALLER_TMP" ] || rm -f -- "$INSTALLER_TMP"
  [ -z "$SWAP_TMP" ] || rm -f -- "$SWAP_TMP"
}
trap cleanup EXIT

ok()   { printf '  OK %s\n' "$*"; }
warn() { printf '  WARN %s\n' "$*" >&2; }
fail() { printf '  ERROR %s\n' "$*" >&2; exit 1; }
log()  { printf '\n=== %s ===\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

[ "$(uname -s 2>/dev/null || true)" = Linux ] || fail "vps-setup.sh supports Linux only"
[ "$(id -u)" -eq 0 ] || fail "vps-setup.sh must run as root"
have apt-get || fail "vps-setup.sh currently supports Ubuntu/Debian hosts with apt-get"

if [ "$PORT_EXPLICIT" -eq 0 ] && [ -f /etc/systemd/system/zevairouter.service ]; then
  persisted_port="$(sed -n 's/^Environment="PORT=\([0-9][0-9]*\)"$/\1/p' \
    /etc/systemd/system/zevairouter.service | tail -n 1)"
  if [[ "$persisted_port" =~ ^[0-9]+$ ]] \
      && (( persisted_port >= 1 && persisted_port <= 65535 )); then
    PORT="$persisted_port"
    ok "preserving configured port $PORT"
  fi
fi
[[ "$PORT" =~ ^[0-9]+$ ]] || fail "PORT must be an integer"
(( PORT >= 1 && PORT <= 65535 )) || fail "PORT must be between 1 and 65535"
case "$SKIP_SWAP" in
  0|1) ;;
  *) fail "ZEVAI_SKIP_SWAP must be 0 or 1" ;;
esac

ensure_fetch_tools() {
  if ! have curl || [ ! -s /etc/ssl/certs/ca-certificates.crt ]; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y curl ca-certificates
  fi
  have curl || fail "curl is still unavailable"
  [ -s /etc/ssl/certs/ca-certificates.crt ] || fail "CA certificate bundle is unavailable"
}

swap_is_active() {
  swapon --noheadings --show=NAME 2>/dev/null | awk '$1 == "/swapfile" { found=1 } END { exit !found }'
}

ensure_swap() {
  local available_kb created_swap=0 swap_total_kb
  swap_total_kb="$(awk '/SwapTotal:/{print $2; exit}' /proc/meminfo 2>/dev/null || printf 0)"
  [[ "$swap_total_kb" =~ ^[0-9]+$ ]] || swap_total_kb=0
  if (( swap_total_kb >= 1000000 )); then
    ok "swap already available ($((swap_total_kb / 1024)) MiB)"
    return 0
  fi

  if [ "$SKIP_SWAP" = 1 ]; then
    warn "automatic swap setup skipped by ZEVAI_SKIP_SWAP=1"
    return 0
  fi
  if ! have swapon || ! have mkswap; then
    warn "swapon/mkswap unavailable; continuing without automatic swap"
    return 0
  fi

  log "Try to create a verified 2 GiB swapfile for install/runtime headroom"
  if [ -e /swapfile ]; then
    if [ -L /swapfile ] || [ ! -f /swapfile ]; then
      warn "/swapfile is not a regular file; leaving it untouched and continuing without automatic swap"
      return 0
    fi
    if ! chmod 0600 /swapfile; then
      warn "could not secure existing /swapfile; continuing without activating it"
      return 0
    fi
    if ! swap_is_active && ! swapon /swapfile; then
      warn "existing /swapfile could not be activated; leaving it untouched"
      return 0
    fi
  else
    available_kb="$(df -Pk / 2>/dev/null | awk 'END { print $4 }' || printf 0)"
    [[ "$available_kb" =~ ^[0-9]+$ ]] || available_kb=0
    if (( available_kb > 0 && available_kb < 2359296 )); then
      warn "less than 2.25 GiB disk is free; continuing without the optional 2 GiB swapfile"
      return 0
    fi
    if ! SWAP_TMP="$(mktemp /swapfile.zevairouter.XXXXXX)"; then
      SWAP_TMP=""
      warn "could not stage a swapfile; continuing without automatic swap"
      return 0
    fi
    if have fallocate; then
      if ! fallocate -l 2G "$SWAP_TMP"; then
        rm -f -- "$SWAP_TMP"
        SWAP_TMP=""
        warn "could not allocate a 2 GiB swapfile; continuing without automatic swap"
        return 0
      fi
    else
      if ! dd if=/dev/zero of="$SWAP_TMP" bs=1M count=2048 status=none; then
        rm -f -- "$SWAP_TMP"
        SWAP_TMP=""
        warn "could not allocate a 2 GiB swapfile; continuing without automatic swap"
        return 0
      fi
    fi
    if ! chmod 0600 "$SWAP_TMP" || ! mkswap "$SWAP_TMP" >/dev/null; then
      rm -f -- "$SWAP_TMP"
      SWAP_TMP=""
      warn "could not format the staged swapfile; continuing without automatic swap"
      return 0
    fi
    if [ -e /swapfile ]; then
      rm -f -- "$SWAP_TMP"
      SWAP_TMP=""
      warn "/swapfile appeared during setup; leaving it untouched"
      return 0
    fi
    if ! mv -- "$SWAP_TMP" /swapfile; then
      rm -f -- "$SWAP_TMP"
      SWAP_TMP=""
      warn "could not install the staged swapfile; continuing without automatic swap"
      return 0
    fi
    SWAP_TMP=""
    created_swap=1
  fi
  if ! swap_is_active && ! swapon /swapfile; then
    if [ "$created_swap" -eq 1 ] && ! swap_is_active; then
      rm -f -- /swapfile || warn "inactive /swapfile could not be removed"
    fi
    warn "host refused swapon (common on LXC/OpenVZ); continuing without automatic swap"
    return 0
  fi
  if ! grep -Eq '^[[:space:]]*/swapfile[[:space:]]+none[[:space:]]+swap([[:space:]]|$)' /etc/fstab; then
    printf '/swapfile none swap sw 0 0\n' >> /etc/fstab \
      || warn "swap is active but could not be persisted in /etc/fstab"
  fi
  swap_total_kb="$(awk '/SwapTotal:/{print $2; exit}' /proc/meminfo 2>/dev/null || printf 0)"
  [[ "$swap_total_kb" =~ ^[0-9]+$ ]] || swap_total_kb=0
  if (( swap_total_kb >= 1000000 )); then
    ok "swap active ($((swap_total_kb / 1024)) MiB)"
  else
    warn "kernel did not report the expected swap capacity; installation will continue"
  fi
}

resolve_installer() {
  local script_dir="" source_path="${BASH_SOURCE[0]:-}" local_installer=""
  # A piped Bash script has no source file. Never treat its current working
  # directory as the trusted repository and execute an arbitrary ./install.sh.
  if [ -n "$source_path" ] && [ -f "$source_path" ] && [ ! -L "$source_path" ]; then
    script_dir="$(cd "$(dirname "$source_path")" 2>/dev/null && pwd -P || true)"
    local_installer="${script_dir}/install.sh"
    if [ -n "$script_dir" ] && [ -f "$local_installer" ] && [ -r "$local_installer" ] \
        && [ ! -L "$local_installer" ]; then
      INSTALLER="$local_installer"
      return 0
    fi
  fi

  INSTALLER_TMP="$(mktemp "${TMPDIR:-/tmp}/zevai-install.XXXXXX")"
  local -a auth_args=()
  if [ -n "${GITHUB_TOKEN:-${GH_TOKEN:-}}" ]; then
    auth_args=(-H "Authorization: Bearer ${GITHUB_TOKEN:-${GH_TOKEN:-}}")
  fi
  curl --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 -fsSL \
    "${auth_args[@]+"${auth_args[@]}"}" \
    "${RAW_BASE}/install.sh" -o "$INSTALLER_TMP"
  bash -n "$INSTALLER_TMP"
  INSTALLER="$INSTALLER_TMP"
}

log "ZevaiRouter VPS bootstrap"
printf '  host=%s user=%s port=%s\n' "$(hostname 2>/dev/null || printf unknown)" "$(id -un)" "$PORT"
ensure_fetch_tools
have systemctl && [ -d /run/systemd/system ] \
  && systemctl show-environment >/dev/null 2>&1 \
  || fail "an operational systemd manager is required; use install.sh for containers or WSL"
ensure_swap

INSTALLER=""
resolve_installer
log "Run the strict universal installer"
PORT="$PORT" \
ZEVAI_VERSION="$VERSION" \
ZEVAI_INSTALL_NODE="$INSTALL_NODE" \
ZEVAI_SKIP_BROWSERS="$SKIP_BROWSERS" \
ZEVAI_SKIP_SERVICE=0 \
ZEVAI_SKIP_RESTART=0 \
ZEVAI_RESTART_MODE=server \
bash "$INSTALLER"

ok "VPS setup completed only after package, service, health, database, and version checks passed"
printf '  Dashboard: http://SERVER_IP:%s/dashboard\n' "$PORT"
printf '  Secrets:   /etc/zevairouter/zevairouter.env (root:root 0600)\n'
printf "  Re-run:    bash -c 'set -Eeuo pipefail; zevai_installer=\"\$(mktemp)\"; zevai_cleanup(){ rm -f -- \"\$zevai_installer\"; }; trap zevai_cleanup EXIT; curl --proto \"=https\" --tlsv1.2 --retry 3 --retry-delay 1 -fsSL %s/vps-setup.sh -o \"\$zevai_installer\"; bash -n \"\$zevai_installer\"; PORT=%s bash \"\$zevai_installer\"'\n" "$RAW_BASE" "$PORT"
