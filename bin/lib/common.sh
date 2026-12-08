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
    echo "2.1.0"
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
