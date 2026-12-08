# Aether core binary discovery, process lifecycle, CLI argument construction,
# status probing, and logs.

is_cluvex_aether() {
  local candidate="$1"
  [[ -n "$candidate" && -f "$candidate" && -x "$candidate" ]] || return 1
  local out
  out=$(timeout 5 "$candidate" --help 2>&1 || true)
  [[ "${out,,}" == *"socks5"* ]]
}

get_binary_version() {
  local binary="$1"
  [[ -x "$binary" ]] || return 1
  local ver
  ver=$(timeout 3 "$binary" --version 2>/dev/null | head -n1 || true)
  echo "${ver:-Unknown version}"
}

discover_all_cores() {
  local candidates=(
    "$CUSTOM_BIN"
    "$BIN_DIR/aether"
    "$HOME/Downloads/Aether/aether"
    "$PLUGIN_ROOT/bin/aether"
    "$HOME/.local/bin/aether"
    "/usr/local/bin/aether"
    "/opt/aether/aether"
  )

  local seen="" cand
  for cand in "${candidates[@]}"; do
    [[ -n "$cand" ]] || continue
    if [[ " $seen " != *" $cand "* ]]; then
      seen="$seen $cand"
      if is_cluvex_aether "$cand"; then
        echo "$cand"
      fi
    fi
  done

  while IFS= read -r cand; do
    [[ -n "$cand" ]] || continue
    if [[ " $seen " != *" $cand "* ]]; then
      seen="$seen $cand"
      if is_cluvex_aether "$cand"; then
        echo "$cand"
      fi
    fi
  done < <(which -a aether 2>/dev/null || true)

  return 0
}

find_all_cores() {
  local cache="$RUN_DIR/cores.cache"
  if [[ -s "$cache" ]]; then
    local mtime now
    mtime=$(stat -c%Y "$cache" 2>/dev/null || echo 0)
    now=$(date +%s)
    if (( now - mtime < 30 )); then
      local cached
      cached=$(grep -v '^[[:space:]]*$' "$cache" 2>/dev/null || true)
      if [[ -n "$cached" ]]; then
        printf '%s\n' "$cached"
        return 0
      fi
    fi
  fi

  local result
  result=$(discover_all_cores || true)
  if [[ -n "$result" ]]; then
    local tmp_cache
    tmp_cache=$(mktemp "$RUN_DIR/.cores.cache.XXXXXX" 2>/dev/null || true)
    if [[ -n "$tmp_cache" ]]; then
      printf '%s\n' "$result" > "$tmp_cache"
      mv -f "$tmp_cache" "$cache" 2>/dev/null || rm -f "$tmp_cache"
    fi
    printf '%s\n' "$result"
  else
    rm -f "$cache" 2>/dev/null || true
  fi
}

detect_aether_bin() {
  if [[ -n "$CUSTOM_BIN" ]] && is_cluvex_aether "$CUSTOM_BIN"; then
    echo "$CUSTOM_BIN"
    return 0
  fi

  local first_found
  first_found=$(find_all_cores | head -n1 || true)
  if [[ -n "$first_found" ]]; then
    echo "$first_found"
    return 0
  fi
  return 1
}

has_systemd_service() {
  systemctl --user list-unit-files aether.service &>/dev/null
}

is_aether_pid() {
  local pid="$1" rec_bin="${2:-}"
  [[ "$pid" =~ ^[0-9]+$ ]] || return 1
  [[ -r "/proc/$pid/cmdline" ]] || return 1
  local cmdline
  cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
  if [[ -n "$rec_bin" ]]; then
    [[ "$cmdline" == *"$rec_bin"* ]] && return 0
  fi
  [[ "$cmdline" == *"aether"* && "$cmdline" =~ (--masque|--wg|--gool|--mim|--tor|--psiphon) ]]
}

get_running_pid() {
  if [[ -f "$PID_FILE" ]]; then
    local pid rec_bin
    pid=$(head -n1 "$PID_FILE" 2>/dev/null || true)
    rec_bin=$(sed -n '2p' "$PID_FILE" 2>/dev/null || true)
    if is_aether_pid "$pid" "$rec_bin"; then
      echo "$pid"
      return 0
    fi
  fi

  local pids p
  pids=$(pgrep -f "aether.*(--masque|--wg|--gool|--mim|--tor|--psiphon)" 2>/dev/null || true)
  if [[ -n "$pids" ]]; then
    while IFS= read -r p; do
      if is_aether_pid "$p"; then
        echo "$p"
        return 0
      fi
    done <<< "$pids"
  fi
  return 1
}

is_running() {
  if has_systemd_service && systemctl --user is-active --quiet aether 2>/dev/null; then
    return 0
  fi
  get_running_pid >/dev/null 2>&1
}

probe_trace() {
  local addr="${1:-127.0.0.1:${SOCKS_PORT}}"
  [[ "$addr" == *:* ]] || addr="127.0.0.1:${addr}"
  local start_time end_time elapsed_ms trace
  start_time=$(date +%s%N)
  trace=$(curl -s --connect-timeout 2 -m 3 -x "socks5h://${addr}" https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null || true)
  end_time=$(date +%s%N)

  if [[ -z "$trace" || "$trace" != *"warp="* ]]; then
    return 1
  fi

  elapsed_ms=$(( (end_time - start_time) / 1000000 ))
  echo "$trace"
  echo "latency_ms=$elapsed_ms"
}

# Read or refresh cached trace result so background/fast polls don't spam
# Cloudflare every 4s while keeping interactive status responsive.
TRACE_CACHE_FILE="$RUN_DIR/trace.cache"

invalidate_trace_cache() {
  rm -f "$TRACE_CACHE_FILE" 2>/dev/null || true
}

probe_status_connection() {
  local mode="${1:-full}" # full | fast | fresh
  local egress kind
  egress=$(tun_egress_addr)
  kind=$(tun_egress_kind)

  PROBE_CONNECTED="false"
  PROBE_IP=""
  PROBE_COLO=""
  PROBE_LOC=""
  PROBE_WARP=""
  PROBE_LATENCY=0

  local now mtime ttl=8
  [[ "$mode" == "fast" ]] && ttl=30
  now=$(date +%s)

  if [[ "$mode" != "fresh" && -f "$TRACE_CACHE_FILE" ]]; then
    mtime=$(stat -c%Y "$TRACE_CACHE_FILE" 2>/dev/null || echo 0)
    if (( now - mtime < ttl )); then
      local c_proto="" c_conn="false" c_ip="" c_colo="" c_loc="" c_warp="" c_lat="0"
      local line k v
      while IFS= read -r line; do
        k="${line%%=*}"
        v="${line#*=}"
        case "$k" in
          proto)      c_proto="$v" ;;
          connected)  c_conn="$v" ;;
          ip)         c_ip="$v" ;;
          colo)       c_colo="$v" ;;
          loc)        c_loc="$v" ;;
          warp)       c_warp="$v" ;;
          latency_ms) c_lat="$v" ;;
        esac
      done < "$TRACE_CACHE_FILE"
      if [[ "$c_proto" == "$PROTOCOL" ]]; then
        PROBE_CONNECTED="$c_conn"
        PROBE_IP="$c_ip"
        PROBE_COLO="$c_colo"
        PROBE_LOC="$c_loc"
        PROBE_WARP="$c_warp"
        PROBE_LATENCY="$c_lat"
        return 0
      fi
    fi
  fi

  # In fast mode with no fresh cache, check if local SOCKS port is bound without
  # making an external HTTPS request when panel is closed.
  if [[ "$mode" == "fast" ]]; then
    local port="${egress##*:}"
    if command -v ss &>/dev/null && ss -tln 2>/dev/null | grep -q ":${port}[[:space:]]"; then
      PROBE_CONNECTED="true"
    fi
    return 0
  fi

  local trace_output
  if trace_output=$(probe_trace "$egress"); then
    PROBE_CONNECTED="true"
    PROBE_IP=$(awk -F= '$1=="ip"{print $2}' <<< "$trace_output")
    PROBE_COLO=$(awk -F= '$1=="colo"{print $2}' <<< "$trace_output")
    PROBE_LOC=$(awk -F= '$1=="loc"{print $2}' <<< "$trace_output")
    PROBE_WARP=$(awk -F= '$1=="warp"{print $2}' <<< "$trace_output")
    PROBE_LATENCY=$(awk -F= '$1=="latency_ms"{print $2}' <<< "$trace_output")
  elif [[ "$kind" != "warp" ]]; then
    # Tor / Psiphon exits are sometimes blocked by Cloudflare trace; fall back
    # to a lightweight 204 probe through the egress endpoint.
    local start_time end_time code
    start_time=$(date +%s%N)
    code=$(curl -s -o /dev/null -w '%{http_code}' --connect-timeout 2 -m 4 -x "socks5h://${egress}" https://www.gstatic.com/generate_204 2>/dev/null || true)
    end_time=$(date +%s%N)
    if [[ "$code" == "204" || "$code" == "200" ]]; then
      PROBE_CONNECTED="true"
      PROBE_COLO="${kind^^}"
      PROBE_LATENCY=$(( (end_time - start_time) / 1000000 ))
    fi
  fi

  {
    printf 'proto=%s\n' "$PROTOCOL"
    printf 'connected=%s\n' "$PROBE_CONNECTED"
    printf 'ip=%s\n' "$PROBE_IP"
    printf 'colo=%s\n' "$PROBE_COLO"
    printf 'loc=%s\n' "$PROBE_LOC"
    printf 'warp=%s\n' "$PROBE_WARP"
    printf 'latency_ms=%s\n' "$PROBE_LATENCY"
  } > "$TRACE_CACHE_FILE"
}

build_args() {
  local bin="$1"
  local args=()

  case "$PROTOCOL" in
    masque)
      args+=("--masque")
      if [[ "$H2" == "1" ]]; then
        args+=("--h2")
        [[ -n "$H2_PEER" ]] && args+=("--h2-peer" "$H2_PEER")
      else
        [[ "$NO_QUIC_V2" == "1" ]] && args+=("--no-quic-v2")
      fi
      if [[ -n "$ECH" && "$ECH" != "off" ]]; then
        args+=("--ech" "$ECH")
        [[ -n "$ECH_DNS" ]] && args+=("--ech-dns" "$ECH_DNS")
        [[ -n "$ECH_DOMAIN" ]] && args+=("--ech-domain" "$ECH_DOMAIN")
      fi
      [[ -n "$VALIDATE_SECS" ]] && args+=("--validate-secs" "$VALIDATE_SECS")
      [[ -n "$STARTUP_SECS" ]] && args+=("--startup-secs" "$STARTUP_SECS")
      [[ -n "$RECONNECT_SECS" ]] && args+=("--reconnect-secs" "$RECONNECT_SECS")
      ;;
    wg)
      args+=("--wg")
      [[ -n "$KEEPALIVE" && "$KEEPALIVE" != "5" ]] && args+=("--keepalive" "$KEEPALIVE")
      [[ -n "$WG_PEER" ]] && args+=("--wg-peer" "$WG_PEER")
      [[ "$NO_PROFILE_RETRY" == "1" ]] && args+=("--no-profile-retry")
      ;;
    gool)
      args+=("--gool")
      [[ -n "$GOOL_PEER" ]] && args+=("--gool-peer" "$GOOL_PEER")
      [[ -n "$WIW_OUTER" ]] && args+=("--wiw-outer" "$WIW_OUTER")
      [[ -n "$WIW_INNER" ]] && args+=("--wiw-inner" "$WIW_INNER")
      ;;
    gool-classic)
      args+=("--gool-classic")
      [[ -n "$WIW_OUTER" ]] && args+=("--wiw-outer" "$WIW_OUTER")
      [[ -n "$WIW_INNER" ]] && args+=("--wiw-inner" "$WIW_INNER")
      ;;
    mim)
      args+=("--mim")
      [[ "$H2" == "1" ]] && args+=("--h2")
      [[ -n "$MIM_OUTER" ]] && args+=("--mim-outer" "$MIM_OUTER")
      [[ -n "$MIM_INNER" ]] && args+=("--mim-inner" "$MIM_INNER")
      ;;
    tor)             args+=("--masque" "--tor") ;;
    tor-reverse)     args+=("--tor-reverse") ;;
    tor-only)        args+=("--tor-only") ;;
    psiphon)         args+=("--masque" "--psiphon") ;;
    psiphon-reverse) args+=("--psiphon-reverse") ;;
    psiphon-only)    args+=("--psiphon-only") ;;
    *)               args+=("--masque") ;;
  esac

  [[ -n "$SCAN" ]] && args+=("--scan" "$SCAN")
  [[ -n "$NOIZE" ]] && args+=("--noize" "$NOIZE")

  case "$IP_MODE" in
    v4)   args+=("-4") ;;
    v6)   args+=("-6") ;;
    dual) args+=("--dual") ;;
  esac

  [[ -n "$PEER" ]] && args+=("--peer" "$PEER")
  args+=("--bind" "127.0.0.1:${SOCKS_PORT}")
  [[ "$HTTP_PROXY_PORT" != "0" && -n "$HTTP_PROXY_PORT" ]] && args+=("--http-proxy" "127.0.0.1:${HTTP_PROXY_PORT}")
  [[ -n "$UPSTREAM" ]] && args+=("--upstream" "$UPSTREAM")
  [[ "$NO_DATA_CHECK" == "1" ]] && args+=("--no-data-check")
  [[ -n "$DNS" ]] && args+=("--dns" "$DNS")
  [[ -n "$TEAM" ]] && args+=("--team" "$TEAM")
  [[ "$GATEWAY" == "1" ]] && args+=("--gateway")
  [[ -n "$ROUTE_BLOCK" ]] && args+=("--route-block" "$ROUTE_BLOCK")
  [[ -n "$ROUTE_DIRECT" ]] && args+=("--route-direct" "$ROUTE_DIRECT")
  [[ -n "$ROUTES_FILE" ]] && args+=("--routes" "$ROUTES_FILE")

  if [[ "$PROTOCOL" == tor* ]]; then
    [[ -n "$TOR_BIND" ]] && args+=("--tor-bind" "$TOR_BIND")
    [[ -n "$TOR_HTTP" ]] && args+=("--tor-http" "$TOR_HTTP")
    [[ -n "$TOR_DIR" ]] && args+=("--tor-dir" "$TOR_DIR")
    if [[ "$TOR_BRIDGES" == "on" ]]; then
      args+=("--tor-bridges")
    elif [[ "$TOR_BRIDGES" == "off" ]]; then
      args+=("--no-tor-bridges")
    fi
    [[ -n "$TOR_BRIDGE" ]] && args+=("--tor-bridge" "$TOR_BRIDGE")
    [[ -n "$TOR_BRIDGE_FILE" ]] && args+=("--tor-bridge-file" "$TOR_BRIDGE_FILE")
    [[ -n "$TOR_RELAYS" ]] && args+=("--tor-relays" "$TOR_RELAYS")
    [[ -n "$TOR_RELAY_PORTS" ]] && args+=("--tor-relay-ports" "$TOR_RELAY_PORTS")
    [[ -n "$TOR_PT" ]] && args+=("--tor-pt" "$TOR_PT")
    [[ -n "$TOR_PT_DIR" ]] && args+=("--tor-pt-dir" "$TOR_PT_DIR")
  fi

  if [[ "$PROTOCOL" == psiphon* ]]; then
    [[ -n "$PSIPHON_MODE" ]] && args+=("--psiphon-mode" "$PSIPHON_MODE")
    [[ -n "$PSIPHON_REGION" ]] && args+=("--psiphon-region" "$PSIPHON_REGION")
    [[ -n "$PSIPHON_BIND" ]] && args+=("--psiphon-bind" "$PSIPHON_BIND")
    [[ -n "$PSIPHON_HTTP" ]] && args+=("--psiphon-http" "$PSIPHON_HTTP")
    [[ -n "$PSIPHON_CONFIG" ]] && args+=("--psiphon-config" "$PSIPHON_CONFIG")
    [[ -n "$PSIPHON_CDN_IPS" ]] && args+=("--psiphon-cdn-ips" "$PSIPHON_CDN_IPS")
    [[ -n "$PSIPHON_CDN_SNI" ]] && args+=("--psiphon-cdn-sni" "$PSIPHON_CDN_SNI")
    [[ -n "$PSIPHON_CDN_SETS" ]] && args+=("--psiphon-cdn-sets" "$PSIPHON_CDN_SETS")
    [[ -n "$PSIPHON_SERVER_ENTRIES" ]] && args+=("--psiphon-server-entries" "$PSIPHON_SERVER_ENTRIES")
    [[ -n "$PSIPHON_DIR" ]] && args+=("--psiphon-dir" "$PSIPHON_DIR")
    [[ -n "$PSIPHON_BIN" ]] && args+=("--psiphon-bin" "$PSIPHON_BIN")
  fi

  if [[ -n "$EXIT_LOC" ]]; then
    args+=("--exit-loc" "$EXIT_LOC")
    [[ -n "$EXIT_LOC_SECS" ]] && args+=("--exit-loc-secs" "$EXIT_LOC_SECS")
  fi

  if [[ "$STATS" == "1" ]]; then
    args+=("--stats" "--stats-secs" "${STATS_SECS:-15}")
  fi

  if [[ "$FRAGMENT" == "1" ]]; then
    args+=("--fragment")
    [[ -n "$FRAGMENT_SIZE" && "$FRAGMENT_SIZE" != "8-16" ]] && args+=("--fragment-size" "$FRAGMENT_SIZE")
    [[ -n "$FRAGMENT_DELAY" && "$FRAGMENT_DELAY" != "2-10" ]] && args+=("--fragment-delay" "$FRAGMENT_DELAY")
  fi

  [[ -n "$API_ADDRESS" ]] && args+=("--api-address" "$API_ADDRESS")
  [[ -n "$API_HOST" ]] && args+=("--api-host" "$API_HOST")
  [[ -n "$API_SNI" ]] && args+=("--api-sni" "$API_SNI")
  [[ -n "$MASQUE_SNI" ]] && args+=("--masque-sni" "$MASQUE_SNI")

  [[ "$TLS_VERIFY" == "1" ]] && args+=("--tls-verify")
  [[ -n "$TLS_CIPHERS" ]] && args+=("--tls-ciphers" "$TLS_CIPHERS")
  [[ -n "$TLS13_CIPHERS" ]] && args+=("--tls13-ciphers" "$TLS13_CIPHERS")
  [[ -n "$TLS_GROUPS" ]] && args+=("--tls-groups" "$TLS_GROUPS")
  [[ -n "$TLS_KEY_SHARES" ]] && args+=("--tls-key-shares" "$TLS_KEY_SHARES")
  [[ -n "$TLS_SIGALGS" ]] && args+=("--tls-sigalgs" "$TLS_SIGALGS")
  [[ "$ENABLE_GREASE_SIGALGS" == "1" ]] && args+=("--enable-grease-sigalgs")
  [[ -n "$TLS_CERT_COMPRESSION" ]] && args+=("--tls-cert-compression" "$TLS_CERT_COMPRESSION")
  [[ -n "$TLS_ALPS" ]] && args+=("--tls-alps" "$TLS_ALPS")
  [[ -n "$TLS_TRUST_ANCHORS" ]] && args+=("--tls-trust-anchors" "$TLS_TRUST_ANCHORS")
  [[ -n "$TLS_SERVER_PADDING" ]] && args+=("--tls-server-padding" "$TLS_SERVER_PADDING")
  [[ "$ENABLE_ECH_GREASE" == "1" ]] && args+=("--enable-ech-grease")
  [[ "$DISABLE_OCSP_STAPLING" == "1" ]] && args+=("--disable-ocsp-stapling")
  [[ "$DISABLE_SCT" == "1" ]] && args+=("--disable-sct")
  [[ "$DISABLE_SESSION_TICKET" == "1" ]] && args+=("--disable-session-ticket")
  [[ "$DISABLE_EXTENSION_PERMUTATION" == "1" ]] && args+=("--disable-extension-permutation")
  [[ "$DISABLE_GREASE" == "1" ]] && args+=("--disable-grease")
  [[ -n "$PERF" ]] && args+=("--perf" "$PERF")

  if [[ "$MARK" == "1" || "$MARK" == "0xff" ]]; then
    if has_cap_net_admin "$bin"; then
      args+=("--mark" "0xff")
    else
      echo "[$(date -Iseconds)] [plugin] --mark requested but lacking CAP_NET_ADMIN; omitting" >> "$LOG_FILE"
    fi
  fi

  if [[ "$QUICK_RECONNECT" == "1" ]]; then
    args+=("--quick-reconnect")
  else
    args+=("--no-quick-reconnect")
  fi

  [[ -n "$LOG_LEVEL" ]] && args+=("--log-level" "$LOG_LEVEL")

  if [[ -n "$EXTRA_ARGS" ]]; then
    # shellcheck disable=SC2206
    local extra=($EXTRA_ARGS)
    args+=("${extra[@]}")
  fi

  printf '%s\n' "${args[@]}"
}

setup_core_env() {
  if [[ -n "$TOR_COUNTRY" ]]; then export AETHER_TOR_COUNTRY="$TOR_COUNTRY"; else unset AETHER_TOR_COUNTRY 2>/dev/null || true; fi
  if [[ -n "$ACCESS_TOKEN" ]]; then export AETHER_ACCESS_TOKEN="$ACCESS_TOKEN"; else unset AETHER_ACCESS_TOKEN 2>/dev/null || true; fi
  if [[ -n "$ACCESS_ID" ]]; then export AETHER_ACCESS_CLIENT_ID="$ACCESS_ID"; else unset AETHER_ACCESS_CLIENT_ID 2>/dev/null || true; fi
  if [[ -n "$ACCESS_SECRET" ]]; then export AETHER_ACCESS_CLIENT_SECRET="$ACCESS_SECRET"; else unset AETHER_ACCESS_CLIENT_SECRET 2>/dev/null || true; fi
  if [[ -n "$ACCESS_EMAIL" ]]; then export AETHER_ACCESS_EMAIL="$ACCESS_EMAIL"; else unset AETHER_ACCESS_EMAIL 2>/dev/null || true; fi

  if [[ "$TLS_VERIFY" == "0" ]]; then
    export AETHER_TLS_VERIFY="0"
  elif [[ "$TLS_VERIFY" == "1" ]]; then
    export AETHER_TLS_VERIFY="1"
  else
    unset AETHER_TLS_VERIFY 2>/dev/null || true
  fi
}

cmd_start() {
  if is_running; then
    echo "Aether is already running."
    return 0
  fi

  local bin
  bin=$(detect_aether_bin) || {
    echo "Aether core not found. Download core or specify custom binary path." >&2
    return 1
  }

  rotate_file_if_needed "$LOG_FILE"
  invalidate_trace_cache

  mapfile -t ARGS < <(build_args "$bin")
  echo "[$(date -Iseconds)] [plugin] Launching $bin $(sanitize_log_args "${ARGS[@]}")" >> "$LOG_FILE"

  setup_core_env
  cd "$RUN_DIR"
  setsid "$bin" "${ARGS[@]}" </dev/null >>"$LOG_FILE" 2>&1 &
  local pid=$!
  printf '%s\n%s\n' "$pid" "$bin" > "$PID_FILE"
  disown "$pid" 2>/dev/null || true

  sleep 0.6
  if ! kill -0 "$pid" 2>/dev/null; then
    local err
    err=$(tail -n 6 "$LOG_FILE" 2>/dev/null | grep -iE "error|denied|failed|cannot" | head -n1 || true)
    [[ -z "$err" ]] && err=$(tail -n 2 "$LOG_FILE" 2>/dev/null | head -n1 || true)
    rm -f "$PID_FILE"
    echo "Failed to start: ${err:-process terminated immediately}" >&2
    return 1
  fi

  echo "Started Aether (PID $pid)."
}

# Stop Aether. Pass "--keep-sysroute" during restarts so SYSROUTE_ENABLED stays
# intact for subsequent auto-restart of Zeptun.
cmd_stop() {
  local keep_sysroute=0
  [[ "${1:-}" == "--keep-sysroute" ]] && keep_sysroute=1

  invalidate_trace_cache

  zeptun_state_read
  if [[ "$Z_STATE" == "RUNNING" || "$Z_STATE" == "STARTING" || "$Z_STATE" == "STOPPING" ]]; then
    if (( keep_sysroute == 1 )); then
      zeptun_stop_engine
    else
      zeptun_stop_engine
      if [[ "$SYSROUTE_PERSISTENT" != "1" ]]; then
        SYSROUTE_ENABLED="0"
        save_config
      fi
    fi
  fi

  if has_systemd_service && systemctl --user is-active --quiet aether 2>/dev/null; then
    systemctl --user stop aether
    rm -f "$PID_FILE"
    echo "Stopped Aether."
    return 0
  fi

  local pid
  pid=$(get_running_pid || true)
  if [[ -n "$pid" ]]; then
    kill -INT "$pid" 2>/dev/null || true
    for _ in {1..15}; do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.05
    done
    if kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null || true
      sleep 0.2
    fi
    if kill -0 "$pid" 2>/dev/null; then
      kill -KILL "$pid" 2>/dev/null || true
    fi
  fi

  rm -f "$PID_FILE"

  local rogue
  rogue=$(pgrep -f "aether.*(--masque|--wg|--gool|--mim|--tor|--psiphon)" 2>/dev/null || true)
  if [[ -n "$rogue" ]]; then
    kill -KILL "$rogue" 2>/dev/null || true
  fi

  echo "Stopped Aether."
}

cmd_restart_internal() {
  local keep_sysroute="${1:-1}"
  if (( keep_sysroute == 1 )); then
    cmd_stop --keep-sysroute >/dev/null
  else
    cmd_stop >/dev/null
  fi
  sleep 0.2
  cmd_start
}

cmd_restart() {
  local was_routing=0
  zeptun_state_read
  [[ "$Z_STATE" == "RUNNING" || "$Z_STATE" == "STARTING" ]] && was_routing=1
  cmd_restart_internal 1
  if [[ "$SYSROUTE_ENABLED" == "1" && "$was_routing" == "1" ]] && is_running; then
    zeptun_spawn_async_start
  fi
}

cmd_toggle() {
  if is_running; then
    cmd_stop
  else
    cmd_start
  fi
}

cmd_foreground() {
  local bin
  bin=$(detect_aether_bin) || {
    echo "Aether core not found. Download core or specify custom binary path." >&2
    return 1
  }
  rotate_file_if_needed "$LOG_FILE"
  mapfile -t ARGS < <(build_args "$bin")
  echo "[$(date -Iseconds)] [plugin] Executing $bin $(sanitize_log_args "${ARGS[@]}")" >> "$LOG_FILE"
  setup_core_env
  cd "$RUN_DIR"
  exec "$bin" "${ARGS[@]}"
}

cmd_logs() {
  local lines="${1:-100}"
  [[ "$lines" =~ ^[0-9]+$ ]] || lines=100
  if [[ -f "$LOG_FILE" ]]; then
    tail -n "$lines" "$LOG_FILE"
  else
    echo "No log entries yet."
  fi
}

cmd_clear_logs() {
  [[ -f "$LOG_FILE" ]] && truncate -s 0 "$LOG_FILE"
  echo "Logs cleared."
}

cmd_clear_cache() {
  rm -f "$RUN_DIR"/*lastconn* "$RUN_DIR"/*secondary* "$TRACE_CACHE_FILE"
  echo "Connection cache cleared."
}

cmd_status() {
  local mode="full"
  case "${1:-}" in
    --fast)  mode="fast" ;;
    --fresh) mode="fresh" ;;
  esac

  zeptun_watchdog
  zeptun_state_read

  local bin="" installed="false" bin_version="" has_cap="false" core_update="false"
  bin=$(detect_aether_bin || true)
  if [[ -n "$bin" ]]; then
    installed="true"
    bin_version=$(get_binary_version "$bin")
    has_cap_net_admin "$bin" && has_cap="true"
    if [[ "$bin" == "$BIN_DIR/aether" ]] && is_version_older "$bin_version" "$AETHER_CORE_VERSION"; then
      core_update="true"
    fi
  fi

  local running="false" pid=""
  if is_running; then
    running="true"
    pid=$(get_running_pid || true)
  fi

  PROBE_CONNECTED="false"
  PROBE_IP=""
  PROBE_COLO=""
  PROBE_LOC=""
  PROBE_WARP=""
  PROBE_LATENCY=0
  if [[ "$running" == "true" ]]; then
    probe_status_connection "$mode"
  fi

  local traffic_up="" traffic_down="" uptime=""
  if [[ "$running" == "true" ]]; then
    traffic_up="0 B"
    traffic_down="0 B"
    if [[ -n "$pid" ]]; then
      local ps_etime
      ps_etime=$(ps -p "$pid" -o etime= 2>/dev/null | tr -d ' ' || true)
      [[ -n "$ps_etime" ]] && uptime="$ps_etime"
    fi
    if [[ -f "$LOG_FILE" ]]; then
      local last_launch last_stat=""
      last_launch=$(grep -n "\[plugin\] Launching" "$LOG_FILE" 2>/dev/null | tail -n 1 | cut -d: -f1 || true)
      if [[ -n "$last_launch" ]]; then
        last_stat=$(tail -n +"$last_launch" "$LOG_FILE" 2>/dev/null | grep -a "aether::stats" | tail -n 1 || true)
      else
        last_stat=$(grep -a "aether::stats" "$LOG_FILE" 2>/dev/null | tail -n 1 || true)
      fi
      if [[ -n "$last_stat" ]]; then
        local u_val d_val up_s
        u_val=$(sed -n 's/.*up \([0-9.]* [A-Za-z]*\) down.*/\1/p' <<< "$last_stat")
        d_val=$(sed -n 's/.*down \([0-9.]* [A-Za-z]*\) uptime.*/\1/p' <<< "$last_stat")
        up_s=$(sed -n 's/.*uptime \([0-9:]*\).*/\1/p' <<< "$last_stat")
        [[ -n "$u_val" ]] && traffic_up="$u_val"
        [[ -n "$d_val" ]] && traffic_down="$d_val"
        [[ -n "$up_s" ]] && uptime="$up_s"
      fi
    fi
  fi

  local cores_json="[]"
  local core_list=() c
  while IFS= read -r c; do
    [[ -n "$c" ]] || continue
    core_list+=("\"$(json_escape "$c")\"")
  done < <(find_all_cores)
  if (( ${#core_list[@]} > 0 )); then
    cores_json="[ $(IFS=,; echo "${core_list[*]}") ]"
  fi

  local zbin="" zcap="false" zpid="" zstate="$Z_STATE" zversion="" zupdate="false" zuptime=0
  zbin=$(zeptun_discover_bin_cached || true)
  [[ -n "$zbin" ]] && has_cap_net_admin "$zbin" && zcap="true"
  zpid=$(zeptun_get_pid || true)
  if [[ "$SYSROUTE_ENABLED" != "1" && "$zstate" != "FAILED" && "$zstate" != "STOPPING" ]]; then
    zstate="DISABLED"
    Z_ERR=""
  fi
  local znow
  znow=$(date +%s)
  [[ "$zstate" == "RUNNING" && "$Z_TS" -gt 0 ]] && zuptime=$(( znow - Z_TS ))
  [[ "$zstate" != "RUNNING" ]] && zpid=""
  if [[ -n "$zbin" ]]; then
    zversion=$(get_zeptun_version "$zbin")
    if [[ "$zbin" == "$BIN_DIR/zeptun" ]] && is_version_older "$zversion" "$ZEPTUN_VERSION"; then
      zupdate="true"
    fi
  fi

  local plug_version egress_kind egress_addr tor_psiphon_warning=""
  plug_version=$(get_plugin_version)
  egress_kind=$(tun_egress_kind)
  egress_addr=$(tun_egress_addr)
  if [[ "$SYSROUTE_ENABLED" == "1" && "$egress_kind" != "warp" ]]; then
    tor_psiphon_warning="Tor/Psiphon egress carries TCP only. Pluggable transport helpers do not inherit SO_MARK across exec. Enable Fake-IP and TCP UDP mode to avoid loops."
  fi

  # Emit JSON cleanly: runtime fields + all config specs from registry.
  printf '{\n'
  printf '  "plugin_version": %s,\n' "$(json_str "$plug_version")"
  printf '  "installed": %s,\n' "$installed"
  printf '  "binary": %s,\n' "$(json_str "$bin")"
  printf '  "binary_version": %s,\n' "$(json_str "$bin_version")"
  printf '  "core_pinned_version": %s,\n' "$(json_str "$AETHER_CORE_VERSION")"
  printf '  "core_update_available": %s,\n' "$core_update"
  printf '  "has_cap_net_admin": %s,\n' "$has_cap"
  printf '  "running": %s,\n' "$running"
  printf '  "pid": %s,\n' "$(json_str "$pid")"
  printf '  "connected": %s,\n' "$PROBE_CONNECTED"
  printf '  "ip": %s,\n' "$(json_str "$PROBE_IP")"
  printf '  "colo": %s,\n' "$(json_str "$PROBE_COLO")"
  printf '  "loc": %s,\n' "$(json_str "$PROBE_LOC")"
  printf '  "warp": %s,\n' "$(json_str "$PROBE_WARP")"
  printf '  "latency_ms": %s,\n' "$(json_num "$PROBE_LATENCY" 0)"
  printf '  "traffic_up": %s,\n' "$(json_str "$traffic_up")"
  printf '  "traffic_down": %s,\n' "$(json_str "$traffic_down")"
  printf '  "uptime": %s,\n' "$(json_str "$uptime")"
  printf '  "proxy_port": %s,\n' "$(json_num "$SOCKS_PORT" 1819)"
  printf '  "ip_mode": %s,\n' "$(json_str "$IP_MODE")"
  printf '  "mark_enabled": %s,\n' "$(json_bool "$MARK")"
  printf '  "stats_enabled": %s,\n' "$(json_bool "$STATS")"
  printf '  "api_fragment": %s,\n' "$(json_bool "$FRAGMENT")"
  printf '  "enroll_address": %s,\n' "$(json_str "$API_ADDRESS")"
  printf '  "has_access_id": %s,\n' "$( [[ -n "$ACCESS_ID" ]] && echo true || echo false )"
  printf '  "has_access_secret": %s,\n' "$( [[ -n "$ACCESS_SECRET" ]] && echo true || echo false )"
  printf '  "has_access_token": %s,\n' "$( [[ -n "$ACCESS_TOKEN" ]] && echo true || echo false )"
  printf '  "zeptun_state": %s,\n' "$(json_str "$zstate")"
  printf '  "zeptun_available": %s,\n' "$( [[ -n "$zbin" ]] && echo true || echo false )"
  printf '  "zeptun_binary": %s,\n' "$(json_str "$zbin")"
  printf '  "zeptun_version": %s,\n' "$(json_str "$zversion")"
  printf '  "zeptun_pinned_version": %s,\n' "$(json_str "$ZEPTUN_VERSION")"
  printf '  "zeptun_update_available": %s,\n' "$zupdate"
  printf '  "zeptun_pid": %s,\n' "$(json_str "$zpid")"
  printf '  "zeptun_tun": %s,\n' "$(json_str "$ZEPTUN_TUN")"
  printf '  "zeptun_has_cap_net_admin": %s,\n' "$zcap"
  printf '  "zeptun_retries": %s,\n' "$(json_num "$Z_RETRIES" 0)"
  printf '  "zeptun_uptime_s": %s,\n' "$(json_num "$zuptime" 0)"
  printf '  "zeptun_error": %s,\n' "$(json_str "$Z_ERR")"
  printf '  "sysroute_egress": %s,\n' "$(json_str "$egress_addr")"
  printf '  "sysroute_egress_kind": %s,\n' "$(json_str "$egress_kind")"
  printf '  "sysroute_tor_psiphon_warning": %s,\n' "$(json_str "$tor_psiphon_warning")"

  # Emit every registry key automatically (secrets always redacted to "").
  local row k v c t d r s val
  for row in "${CONFIG_SPECS[@]}"; do
    IFS='|' read -r k v c t d r s <<< "$row"
    # Skip keys whose JSON names are emitted above as aliases or special names
    case "$k" in
      bin|ip|mark|stats) continue ;;
    esac
    val="${!v:-}"
    case "$t" in
      bool)   printf '  "%s": %s,\n' "$k" "$(json_bool "$val")" ;;
      int)    printf '  "%s": %s,\n' "$k" "$(json_num "$val" "${d:-0}")" ;;
      secret) printf '  "%s": "",\n' "$k" ;;
      *)      printf '  "%s": %s,\n' "$k" "$(json_str "$val")" ;;
    esac
  done

  printf '  "discovered_cores": %s\n' "$cores_json"
  printf '}\n'
}
