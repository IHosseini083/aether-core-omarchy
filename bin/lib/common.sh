# Shared utility helpers for aether-ctl.
# Sourced by bin/aether-ctl; do not execute directly.

json_escape() {
  local s="${1:-}"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

json_str() {
  printf '"%s"' "$(json_escape "${1:-}")"
}

json_bool() {
  if [[ "${1:-0}" == "1" || "${1:-}" == "true" ]]; then
    printf 'true'
  else
    printf 'false'
  fi
}

json_num() {
  if [[ "${1:-}" =~ ^-?[0-9]+$ ]]; then
    printf '%s' "$1"
  else
    printf '%s' "${2:-0}"
  fi
}

# Serialize mutating CLI / watchdog invocations with a bounded advisory lock.
# Uses a nested guard variable so internal re-entrant calls inside the same
# process never deadlock on their own lockfile.
with_lock() {
  local lock_name="$1"
  shift
  local guard_var="_AETHER_LOCK_${lock_name^^}"
  if [[ "${!guard_var:-0}" == "1" ]] || ! command -v flock &>/dev/null; then
    "$@"
    return $?
  fi

  local lock_file="$RUN_DIR/${lock_name}.lock"
  local fd rc=0
  exec {fd}>"$lock_file"
  if ! flock -w 20 "$fd"; then
    exec {fd}>&-
    echo "Error: timed out waiting for ${lock_name} lock." >&2
    return 1
  fi
  printf -v "$guard_var" '1'
  "$@" || rc=$?
  printf -v "$guard_var" '0'
  exec {fd}>&-
  return "$rc"
}

# Normalize a bare IP or CIDR into a valid CIDR prefix (e.g. 1.2.3.4 -> 1.2.3.4/32,
# 2606::1 -> 2606::1/128). Returns 1 if malformed.
normalize_cidr_prefix() {
  local entry="$1"
  if [[ "$entry" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/([0-9]|[12][0-9]|3[0-2])$ ]]; then
    printf '%s' "$entry"
    return 0
  fi
  if [[ "$entry" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    printf '%s/32' "$entry"
    return 0
  fi
  if [[ "$entry" == *:* && "$entry" =~ ^[0-9a-fA-F:]+/([0-9]|[1-9][0-9]|1[01][0-9]|12[0-8])$ ]]; then
    printf '%s' "$entry"
    return 0
  fi
  if [[ "$entry" == *:* && "$entry" =~ ^[0-9a-fA-F:]+$ ]]; then
    printf '%s/128' "$entry"
    return 0
  fi
  return 1
}

# Normalize an IPv4, IPv6, or host:port DNS resolver into a valid Zeptun
# addr.Endpoint string (ip:port or [ipv6]:port). Returns 1 if malformed.
normalize_dns_endpoint() {
  local raw="${1:-}"
  raw="${raw#"${raw%%[![:space:]]*}"}"
  raw="${raw%"${raw##*[![:space:]]}"}"
  [[ -n "$raw" ]] || return 1

  if [[ "$raw" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}:[0-9]{1,5}$ ]]; then
    printf '%s' "$raw"
    return 0
  fi
  if [[ "$raw" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    printf '%s:53' "$raw"
    return 0
  fi
  if [[ "$raw" =~ ^\[[0-9a-fA-F:]+\]:[0-9]{1,5}$ ]]; then
    printf '%s' "$raw"
    return 0
  fi
  if [[ "$raw" == *:* && "$raw" =~ ^[0-9a-fA-F:]+$ ]]; then
    printf '[%s]:53' "$raw"
    return 0
  fi
  return 1
}

# Normalize a Zero Trust team name matching Aether's zerotrust::normalize_team.
# Accepts bare team names ("acme") or full URLs ("https://acme.cloudflareaccess.com/warp").
normalize_team_name() {
  local val="${1:-}"
  val="${val#"${val%%[![:space:]]*}"}"
  val="${val%"${val##*[![:space:]]}"}"
  val="${val,,}"
  [[ -n "$val" ]] || return 1

  val="${val#https://}"
  val="${val#http://}"
  val="${val%%/*}"
  val="${val%.cloudflareaccess.com}"
  val="${val%.}"

  [[ -n "$val" && "$val" =~ ^[a-z0-9_-]+$ ]] || return 1
  printf '%s' "$val"
}

is_version_older() {
  local v1="$1" v2="$2"
  v1="${v1#zeptun }"
  v1="${v1#aether }"
  v1="${v1#v}"
  v1="${v1%% *}"
  v2="${v2#zeptun }"
  v2="${v2#aether }"
  v2="${v2#v}"
  v2="${v2%% *}"

  [[ -n "$v1" && -n "$v2" ]] || return 1
  [[ "$v1" != "$v2" && "$(printf '%s\n%s\n' "$v1" "$v2" | sort -V | head -n1)" == "$v1" ]]
}

has_cap_net_admin() {
  local binary="$1"
  [[ -n "$binary" && -x "$binary" ]] || return 1
  if command -v getcap &>/dev/null; then
    local caps
    caps=$(getcap "$binary" 2>/dev/null || true)
    [[ "$caps" == *"cap_net_admin"* ]] && return 0
  fi
  [[ "$(id -u)" -eq 0 ]] && return 0
  return 1
}

# Grant CAP_NET_ADMIN to a binary without running the plugin as root.
# Tries cached sudo first, then a bounded polkit prompt; fails open with the
# exact manual command.
ensure_cap_net_admin() {
  local binary="$1" label="${2:-Binary}"
  has_cap_net_admin "$binary" && return 0

  echo "$label needs CAP_NET_ADMIN."
  if command -v sudo &>/dev/null && sudo -n setcap cap_net_admin+ep "$binary" 2>/dev/null; then
    echo "Granted CAP_NET_ADMIN to $label via sudo."
  elif command -v pkexec &>/dev/null; then
    echo "Approve the privilege prompt to grant CAP_NET_ADMIN to $label…"
    if timeout 120 pkexec setcap cap_net_admin+ep "$binary" 2>/dev/null; then
      echo "Granted CAP_NET_ADMIN to $label via polkit."
    else
      echo "Capability not granted (prompt dismissed or timed out). Run manually:" >&2
      echo "  sudo setcap cap_net_admin+ep $binary" >&2
      return 1
    fi
  else
    echo "Capability not granted. Run manually:" >&2
    echo "  sudo setcap cap_net_admin+ep $binary" >&2
    return 1
  fi

  has_cap_net_admin "$binary"
}

get_plugin_version() {
  local manifest="$PLUGIN_ROOT/manifest.json"
  if [[ -f "$manifest" ]]; then
    sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$manifest" | head -n1
  else
    echo "2.2.0"
  fi
}

rotate_file_if_needed() {
  local file="$1" max_bytes="${2:-2097152}"
  if [[ -f "$file" ]]; then
    local size
    size=$(stat -c%s "$file" 2>/dev/null || echo 0)
    if (( size > max_bytes )); then
      mv "$file" "${file}.old"
    fi
  fi
}

sanitize_log_args() {
  local entry
  local sanitized=()
  local redact_next=0
  for entry in "$@"; do
    if (( redact_next == 1 )); then
      sanitized+=("[REDACTED]")
      redact_next=0
      continue
    fi
    case "$entry" in
      --access-token|--access-secret|--access-id|--access-email)
        sanitized+=("$entry")
        redact_next=1
        ;;
      --access-token=*|--access-secret=*|--access-id=*|--access-email=*)
        sanitized+=("${entry%%=*}=[REDACTED]")
        ;;
      *)
        sanitized+=("$entry")
        ;;
    esac
  done
  echo "${sanitized[*]}"
}
