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
  pids=$(pgrep -u "$(id -u)" -f "aether.*(--masque|--wg|--gool|--mim|--tor|--psiphon)" 2>/dev/null || true)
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
  local start_time end_time elapsed_ms trace rc=0
  start_time=$(date +%s%N)
  trace=$(curl -s --connect-timeout 3 -m 5 --max-filesize 65536 -x "socks5h://${addr}" https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null) || rc=$?
  # Zero Trust Gateway TLS inspection can present an organization MITM CA not
  # installed in the host root store (curl exit 60/77). Fall back to plain HTTP
  # trace over the already-encrypted Aether tunnel in that case.
  if [[ ( -z "$trace" || "$trace" != *"warp="* ) && ( "$rc" == "60" || "$rc" == "77" || -n "${TEAM:-}" ) ]]; then
    start_time=$(date +%s%N)
    trace=$(curl -s --connect-timeout 3 -m 5 --max-filesize 65536 -x "socks5h://${addr}" http://www.cloudflare.com/cdn-cgi/trace 2>/dev/null || true)
  fi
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

# Persistent core lifecycle state file to distinguish clean stops from
# unexpected crashes and bind log analysis strictly to the current launch.
CORE_STATE_FILE="$RUN_DIR/core.state"

core_state_write() {
  local intent="$1" pid="${2:-}" launch_line="${3:-0}" err="${4:-}"
  local tmp_st
  tmp_st=$(mktemp "$RUN_DIR/.core.state.XXXXXX" 2>/dev/null || true)
  local body
  body=$(printf 'intent=%s\npid=%s\nts=%s\nlaunch_line=%s\nerror=%s\n' \
    "$intent" "$pid" "$(date +%s)" "${launch_line:-0}" "${err//$'\n'/ }")
  if [[ -n "$tmp_st" ]]; then
    printf '%s\n' "$body" > "$tmp_st"
    chmod 600 "$tmp_st" 2>/dev/null || true
    mv -f "$tmp_st" "$CORE_STATE_FILE" 2>/dev/null || rm -f "$tmp_st"
  else
    printf '%s\n' "$body" > "$CORE_STATE_FILE"
  fi
}

core_state_read() {
  C_INTENT="stopped" C_PID="" C_TS=0 C_LAUNCH_LINE=0 C_ERR=""
  [[ -f "$CORE_STATE_FILE" ]] || return 0
  local line key val
  while IFS= read -r line; do
    key="${line%%=*}"
    val="${line#*=}"
    case "$key" in
      intent)      C_INTENT="$val" ;;
      pid)         C_PID="$val" ;;
      ts)          [[ "$val" =~ ^[0-9]+$ ]] && C_TS="$val" ;;
      launch_line) [[ "$val" =~ ^[0-9]+$ ]] && C_LAUNCH_LINE="$val" ;;
      error)       C_ERR="$val" ;;
    esac
  done < "$CORE_STATE_FILE"
}

# Translate raw technical Core error lines into concise user-facing guidance.
translate_core_error() {
  local raw="${1:-}"
  local clean
  clean=$(printf '%s' "$raw" | sed -E 's/\x1B\[[0-9;]*[mK]//g; s/^\[[^]]+\][[:space:]]*//; s/^(ERROR|WARN)[[:space:]]+[^:]+:[[:space:]]*//i; s/^Error:[[:space:]]*//i')
  clean="${clean#"${clean%%[![:space:]]*}"}"
  clean="${clean%"${clean##*[![:space:]]}"}"
  if [[ -z "$clean" ]]; then
    printf '%s' ""
    return 0
  fi
  case "${clean,,}" in
    *"address already in use"*)
      printf 'Local proxy port is already in use by another process (%s).' "$clean" ;;
    *"needs the psiphon-tunnel-core"*|*"psiphon"*not\ in*)
      printf 'Psiphon helper binary (psiphon-tunnel-core) not found next to Aether or on PATH.' ;;
    *"--handshake-via"*)
      printf '%s' "$clean" ;;
    *"--bind"*not\ an\ address*)
      printf 'Invalid SOCKS5 bind address configured (%s).' "$clean" ;;
    *"certificate"*|*"tls"*verify*|*"unknown issuer"*)
      printf 'TLS certificate verification failed (%s). Check system CA roots or enable --insecure if required.' "$clean" ;;
    *"upstream"*refused*|*"upstream"*silent*|*"upstream"*udp*)
      printf 'Upstream proxy error: %s' "$clean" ;;
    *)
      printf '%s' "$clean" ;;
  esac
}

# Analyze the current launch slice of aether.log in one pass to derive
# authoritative tunnel lifecycle phase, milestones, peer, v2.5.0 metadata,
# live traffic stats, and error telemetry.
analyze_core_session() {
  local proto="${1:-$PROTOCOL}"
  local no_dc="${2:-$NO_DATA_CHECK}"
  local launch_line="${3:-0}"

  LOG_HAS_DATA="false"
  LOG_PHASE="starting"
  LOG_TUNNEL_UP="false"
  LOG_DETAIL="Starting Aether core..."
  LOG_ERROR=""
  LOG_PEER=""
  LOG_OPENER=""
  LOG_SNI=""
  LOG_NAT64=""
  LOG_TRAFFIC_UP=""
  LOG_TRAFFIC_DOWN=""
  LOG_UPTIME=""

  [[ -f "$LOG_FILE" ]] || return 0

  local start_line=1
  local last_launch
  last_launch=$(grep -n "\[plugin\] Launching\|\[plugin\] Executing" "$LOG_FILE" 2>/dev/null | tail -n 1 | cut -d: -f1 || true)
  if [[ -n "$last_launch" && "$last_launch" =~ ^[0-9]+$ ]]; then
    start_line="$last_launch"
  elif [[ "$launch_line" =~ ^[0-9]+$ && "$launch_line" -gt 1 ]]; then
    local total_lines
    total_lines=$(wc -l < "$LOG_FILE" 2>/dev/null || echo 0)
    if (( launch_line <= total_lines )); then
      start_line="$launch_line"
    fi
  fi

  local parsed
  parsed=$(tail -n +"$start_line" "$LOG_FILE" 2>/dev/null | awk -v proto="$proto" -v nodc="$no_dc" '
    function strip_ansi(s) {
      gsub(/\033\[[0-9;]*[mK]/, "", s)
      return s
    }
    BEGIN {
      has_data = 0
      phase = "starting"
      tunnel_up = 0
      detail = "Starting Aether core..."
      err = ""
      peer = ""
      opener = ""
      sni = ""
      nat64 = ""
      up = ""
      down = ""
      uptime = ""
      needs_inner = (proto == "gool" || proto == "gool-classic" || proto == "mim")
      needs_tor = (proto == "tor" || proto == "tor-only")
      needs_psiphon = (proto == "psiphon" || proto == "psiphon-only")
      is_reverse = (proto == "tor-reverse" || proto == "psiphon-reverse")
    }
    {
      line = strip_ansi($0)
      if (line == "" || index(line, "[plugin] Launching") > 0 || index(line, "[plugin] Executing") > 0) next
      has_data = 1
      low = tolower(line)

      # Live traffic counters ([=] up X down Y uptime Z)
      if (index(line, "[=] up ") > 0 || index(line, "aether::stats") > 0) {
        if (match(line, /up [0-9.]+ [A-Za-z]+/)) {
          up = substr(line, RSTART + 3, RLENGTH - 3)
        }
        if (match(line, /down [0-9.]+ [A-Za-z]+/)) {
          down = substr(line, RSTART + 5, RLENGTH - 5)
        }
        if (match(line, /uptime ([0-9]+d )?[0-9:]+/)) {
          uptime = substr(line, RSTART + 7, RLENGTH - 7)
        }
        next
      }

      # Extract peer / opener / NAT64 / SNI metadata
      if (match(line, /using cloudflare edge [0-9a-fA-F.:\[\]]+/)) {
        peer = substr(line, RSTART + 22, RLENGTH - 22)
      } else if (match(line, /using forced peer [0-9a-fA-F.:\[\]]+/)) {
        peer = substr(line, RSTART + 18, RLENGTH - 18)
      } else if (match(line, /MASQUE transport: [^ ]+ \([^)]+\) to [0-9a-fA-F.:\[\]]+/)) {
        seg = substr(line, RSTART, RLENGTH)
        sub(/^.* to /, "", seg)
        peer = seg
      } else if (match(line, /moved to this line, [^ ]+ -> [0-9a-fA-F.:\[\]]+/)) {
        seg = substr(line, RSTART, RLENGTH)
        sub(/^.*-> /, "", seg)
        peer = seg
      }

      if (match(line, /behind the [a-z0-9+-]+ opener/)) {
        opener = substr(line, RSTART + 11, RLENGTH - 18)
      }
      if (match(line, /wireguard to [^ ]+ \([A-Z][A-Z]\)/)) {
        nat64 = substr(line, RSTART + 13, RLENGTH - 13)
      }

      # Fatal / Error lines
      if (line ~ /^Error:/ || low ~ /\[error\]|listener cannot continue|cannot continue|failed to start|address already in use|bad listen|not an address|stopped before it was ready|unknown option/) {
        err = line
        if (tunnel_up == 0) {
          phase = "failed"
          detail = line
        }
        next
      }

      # Reconnecting / Tunnel Lost / HTTP 400 / Exit Rejected
      if (low ~ /reconnecting|tunnel closed|tunnel ended|lost its tunnel|exit location changed|exit location .* rejected|trying again in|rescanning shortly|no usable .* found|refused connect-ip with status 400|status 400/) {
        tunnel_up = 0
        phase = "reconnecting"
        if (low ~ /400/) {
          detail = "HTTP/2 400 response; reconnecting..."
        } else if (low ~ /exit location/) {
          detail = "Exit country rejected; cycling gateway..."
        } else if (low ~ /lost its tunnel/) {
          detail = "Psiphon lost tunnel; reconnecting..."
        } else if (low ~ /no usable|rescanning/) {
          detail = "No usable gateway; rescanning..."
        } else {
          detail = "Tunnel interrupted; reconnecting..."
        }
        next
      }

      # Initializing stages
      if (low ~ /aether v[0-9]|identity ready|registering|enrolling|ech config|ech off|bootstrapping tor|starting psiphon|waiting for the tunnel|tunnel will be dialled through/) {
        if (tunnel_up == 0) {
          if (low ~ /bootstrapping tor/) {
            phase = "handshaking"
            detail = "Bootstrapping Tor circuit..."
          } else if (low ~ /\[handoff\] starting psiphon/) {
            phase = "handshaking"
            detail = "Starting Psiphon handoff helper..."
          } else if (low ~ /starting psiphon/) {
            phase = "handshaking"
            detail = "Starting Psiphon tunnel..."
          } else {
            phase = "initializing"
            detail = "Initializing identity and transport..."
          }
        }
        next
      }

      # Scanning stages
      if (low ~ /verifying cached|verifying the endpoint|retrying last known-good|scanning|candidate ok|wg candidate ok|found .* endpoints|reached target of|finalizing selection|scan deadline/) {
        if (tunnel_up == 0) {
          phase = "scanning"
          if (low ~ /verifying cached|retrying last known-good/) {
            detail = "Verifying cached gateway..."
          } else if (low ~ /candidate ok/) {
            detail = "Scanning gateways (candidates responding)..."
          } else {
            detail = "Scanning Cloudflare gateways..."
          }
        }
        next
      }

      # Handshaking / Validating stages
      if (low ~ /using cloudflare edge|using forced peer|masque transport:|establishing outer|establishing inner|validating masque|validating wireguard|connecting tcp|quic handshake|connect-ip request|wireguard to .* rides inside|\[handoff\] psiphon|trying a way out|psiphon reached a server/) {
        if (tunnel_up == 0) {
          phase = "handshaking"
          if (low ~ /\[handoff\] quic handshake done/) {
            detail = "Handoff QUIC complete; migrating to direct line..."
          } else if (low ~ /\[handoff\]/) {
            detail = "Performing remote QUIC handoff..."
          } else if (low ~ /validating/) {
            detail = "Validating tunnel data plane..."
          } else if (low ~ /establishing inner|rides inside/) {
            detail = "Establishing inner tunnel hop..."
          } else if (low ~ /psiphon reached a server/) {
            detail = "Psiphon server reached; finalizing..."
          } else if (peer != "") {
            detail = "Handshaking with " peer "..."
          } else {
            detail = "Establishing tunnel handshake..."
          }
        }
        next
      }

      # Established milestones (protocol-aware so multi-hop never reports ready prematurely)
      if (low ~ /gool ready:/) {
        tunnel_up = 1
        phase = "established"
        detail = "Gool tunnel established"
        err = ""
        next
      }
      if (low ~ /masque-in-masque ready:/) {
        tunnel_up = 1
        phase = "established"
        detail = "MIM tunnel established"
        err = ""
        next
      }
      if (low ~ /tor is ready/) {
        if (is_reverse) {
          phase = "scanning"
          detail = "Tor carrier ready; dialing WARP..."
        } else {
          tunnel_up = 1
          phase = "established"
          detail = "Tor tunnel ready"
          err = ""
        }
        next
      }
      if (low ~ /psiphon is ready/) {
        if (is_reverse) {
          phase = "scanning"
          detail = "Psiphon carrier ready; dialing WARP..."
        } else {
          tunnel_up = 1
          phase = "established"
          detail = "Psiphon tunnel ready"
          err = ""
        }
        next
      }
      if (low ~ /\[handoff\] moved to this line/) {
        if (!needs_inner && !needs_tor && !needs_psiphon) {
          tunnel_up = 1
          phase = "established"
          detail = "Handoff complete; direct line active"
          err = ""
        } else {
          phase = "handshaking"
          detail = "Outer handoff active; starting inner hop..."
        }
        next
      }
      if (low ~ /masque tunnel validated|\[h2\] tunnel validated|wireguard tunnel validated/) {
        if (!needs_inner && !needs_tor && !needs_psiphon) {
          tunnel_up = 1
          phase = "established"
          detail = "Tunnel data plane validated"
          err = ""
        } else if (needs_tor) {
          phase = "handshaking"
          detail = "WARP up; bootstrapping Tor..."
        } else if (needs_psiphon) {
          phase = "handshaking"
          detail = "WARP up; starting Psiphon..."
        } else {
          phase = "handshaking"
          detail = "Outer tunnel up; establishing inner hop..."
        }
        next
      }
      if (nodc == "1" && low ~ /connect-ip status: 200/) {
        if (!needs_inner && !needs_tor && !needs_psiphon) {
          tunnel_up = 1
          phase = "established"
          detail = "Tunnel connected (data check skipped)"
          err = ""
        }
        next
      }
    }
    END {
      printf "has_data=%s\n", (has_data ? "true" : "false")
      printf "phase=%s\n", phase
      printf "tunnel_up=%s\n", (tunnel_up ? "true" : "false")
      printf "detail=%s\n", detail
      printf "error=%s\n", err
      printf "peer=%s\n", peer
      printf "opener=%s\n", opener
      printf "sni=%s\n", sni
      printf "nat64=%s\n", nat64
      printf "up=%s\n", up
      printf "down=%s\n", down
      printf "uptime=%s\n", uptime
    }
  ')

  local line k v
  while IFS= read -r line; do
    k="${line%%=*}"
    v="${line#*=}"
    case "$k" in
      has_data)  LOG_HAS_DATA="$v" ;;
      phase)     LOG_PHASE="$v" ;;
      tunnel_up) LOG_TUNNEL_UP="$v" ;;
      detail)    LOG_DETAIL="$v" ;;
      error)     LOG_ERROR="$v" ;;
      peer)      LOG_PEER="$v" ;;
      opener)    LOG_OPENER="$v" ;;
      sni)       LOG_SNI="$v" ;;
      nat64)     LOG_NAT64="$v" ;;
      up)        LOG_TRAFFIC_UP="$v" ;;
      down)      LOG_TRAFFIC_DOWN="$v" ;;
      uptime)    LOG_UPTIME="$v" ;;
    esac
  done <<< "$parsed"
}

probe_status_connection() {
  local mode="${1:-full}" # full | fast | fresh
  local cur_pid="${2:-}"
  local egress kind
  egress=$(tun_egress_addr)
  kind=$(tun_egress_kind)

  PROBE_CONNECTED="false"
  PROBE_VERIFIED="false"
  PROBE_FAILED="false"
  PROBE_IP=""
  PROBE_COLO=""
  PROBE_LOC=""
  PROBE_WARP=""
  PROBE_LATENCY=0

  local now mtime ttl=10
  [[ "$mode" == "fast" ]] && ttl=30
  now=$(date +%s)

  if [[ "$mode" != "fresh" && -f "$TRACE_CACHE_FILE" ]]; then
    mtime=$(stat -c%Y "$TRACE_CACHE_FILE" 2>/dev/null || echo 0)
    if (( now - mtime < ttl )); then
      local c_pid="" c_proto="" c_conn="false" c_ip="" c_colo="" c_loc="" c_warp="" c_lat="0"
      local line k v
      while IFS= read -r line; do
        k="${line%%=*}"
        v="${line#*=}"
        case "$k" in
          pid)        c_pid="$v" ;;
          proto)      c_proto="$v" ;;
          connected)  c_conn="$v" ;;
          ip)         c_ip="$v" ;;
          colo)       c_colo="$v" ;;
          loc)        c_loc="$v" ;;
          warp)       c_warp="$v" ;;
          latency_ms) c_lat="$v" ;;
        esac
      done < "$TRACE_CACHE_FILE"
      # Only reuse cache for the exact same running process & protocol!
      if [[ "$c_proto" == "$PROTOCOL" && -n "$cur_pid" && "$c_pid" == "$cur_pid" ]]; then
        PROBE_CONNECTED="$c_conn"
        PROBE_VERIFIED="$c_conn"
        [[ "$c_conn" != "true" ]] && PROBE_FAILED="true"
        PROBE_IP="$c_ip"
        PROBE_COLO="$c_colo"
        PROBE_LOC="$c_loc"
        PROBE_WARP="$c_warp"
        PROBE_LATENCY="$c_lat"
        return 0
      fi
    fi
  fi

  # Never treat a bound local SOCKS socket (ss -tln) as connected: Aether binds
  # its SOCKS listener at startup before scanning or handshaking. Perform an
  # actual end-to-end probe through the egress endpoint.
  local trace_output
  if trace_output=$(probe_trace "$egress"); then
    PROBE_CONNECTED="true"
    PROBE_VERIFIED="true"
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
      PROBE_VERIFIED="true"
      PROBE_COLO="${kind^^}"
      PROBE_LATENCY=$(( (end_time - start_time) / 1000000 ))
    else
      PROBE_FAILED="true"
    fi
  else
    PROBE_FAILED="true"
  fi

  local tmp_trace
  tmp_trace=$(mktemp "$RUN_DIR/.trace.cache.XXXXXX" 2>/dev/null || true)
  if [[ -n "$tmp_trace" ]]; then
    {
      printf 'pid=%s\n' "$cur_pid"
      printf 'proto=%s\n' "$PROTOCOL"
      printf 'connected=%s\n' "$PROBE_CONNECTED"
      printf 'ip=%s\n' "$PROBE_IP"
      printf 'colo=%s\n' "$PROBE_COLO"
      printf 'loc=%s\n' "$PROBE_LOC"
      printf 'warp=%s\n' "$PROBE_WARP"
      printf 'latency_ms=%s\n' "$PROBE_LATENCY"
    } > "$tmp_trace"
    mv -f "$tmp_trace" "$TRACE_CACHE_FILE" 2>/dev/null || rm -f "$tmp_trace"
  fi
}

build_args() {
  local bin="$1"
  local args=()
  local uses_masque=0 uses_wg=0

  case "$PROTOCOL" in
    masque)
      args+=("--masque")
      uses_masque=1
      ;;
    wg)
      args+=("--wg")
      uses_wg=1
      [[ -n "$WG_PEER" ]] && args+=("--wg-peer" "$WG_PEER")
      [[ "$NO_PROFILE_RETRY" == "1" ]] && args+=("--no-profile-retry")
      ;;
    gool)
      args+=("--gool")
      uses_masque=1
      uses_wg=1
      [[ -n "$GOOL_PEER" ]] && args+=("--gool-peer" "$GOOL_PEER")
      [[ -n "${NAT64:-}" && "${NAT64}" != "auto" ]] && args+=("--nat64" "$NAT64")
      [[ -n "$WIW_OUTER" ]] && args+=("--wiw-outer" "$WIW_OUTER")
      [[ -n "$WIW_INNER" ]] && args+=("--wiw-inner" "$WIW_INNER")
      ;;
    gool-classic)
      args+=("--gool-classic")
      uses_wg=1
      [[ -n "$WIW_OUTER" ]] && args+=("--wiw-outer" "$WIW_OUTER")
      [[ -n "$WIW_INNER" ]] && args+=("--wiw-inner" "$WIW_INNER")
      ;;
    mim)
      args+=("--mim")
      uses_masque=1
      [[ -n "$MIM_OUTER" ]] && args+=("--mim-outer" "$MIM_OUTER")
      [[ -n "$MIM_INNER" ]] && args+=("--mim-inner" "$MIM_INNER")
      ;;
    tor)
      args+=("--masque" "--tor")
      uses_masque=1
      ;;
    tor-reverse)     args+=("--tor-reverse") ;;
    tor-only)        args+=("--tor-only") ;;
    psiphon)
      args+=("--masque" "--psiphon")
      uses_masque=1
      ;;
    psiphon-reverse) args+=("--psiphon-reverse") ;;
    psiphon-only)    args+=("--psiphon-only") ;;
    *)
      args+=("--masque")
      uses_masque=1
      ;;
  esac

  # MASQUE transport options apply to every MASQUE-backed carrier (masque, gool,
  # mim, tor, psiphon).
  if (( uses_masque == 1 )); then
    if [[ "$H2" == "1" ]]; then
      args+=("--h2")
      [[ -n "$H2_PEER" ]] && args+=("--h2-peer" "$H2_PEER")
    else
      if [[ -n "${OPENER:-}" && "${OPENER}" != "auto" ]]; then
        args+=("--opener" "$OPENER")
      elif [[ "$NO_QUIC_V2" == "1" ]]; then
        args+=("--no-quic-v2")
      fi
      [[ -n "${HANDSHAKE_VIA:-}" ]] && args+=("--handshake-via" "$HANDSHAKE_VIA")
    fi
    [[ -n "$STARTUP_SECS" ]] && args+=("--startup-secs" "$STARTUP_SECS")
  fi

  if (( uses_wg == 1 )); then
    [[ -n "$KEEPALIVE" && "$KEEPALIVE" != "5" ]] && args+=("--keepalive" "$KEEPALIVE")
  fi

  if (( uses_masque == 1 || uses_wg == 1 )); then
    [[ -n "$VALIDATE_SECS" ]] && args+=("--validate-secs" "$VALIDATE_SECS")
    [[ -n "$RECONNECT_SECS" ]] && args+=("--reconnect-secs" "$RECONNECT_SECS")
  fi

  # ECH applies to both MASQUE handshakes and WARP API calls across all transports.
  if [[ -n "$ECH" && "$ECH" != "off" ]]; then
    args+=("--ech" "$ECH")
    [[ -n "$ECH_DNS" ]] && args+=("--ech-dns" "$ECH_DNS")
    [[ -n "$ECH_DOMAIN" ]] && args+=("--ech-domain" "$ECH_DOMAIN")
  fi

  [[ -n "$SCAN" ]] && args+=("--scan" "$SCAN")
  [[ -n "$NOIZE" ]] && args+=("--noize" "$NOIZE")

  case "$IP_MODE" in
    v4)   args+=("-4") ;;
    v6)   args+=("-6") ;;
    dual) args+=("--dual") ;;
  esac

  [[ -n "$PEER" ]] && args+=("--peer" "$PEER")
  local bind_addr
  bind_addr=$(format_socket_addr "${BIND_HOST:-127.0.0.1}" "${SOCKS_PORT:-1819}")
  args+=("--bind" "$bind_addr")
  if [[ "$HTTP_PROXY_PORT" != "0" && -n "$HTTP_PROXY_PORT" ]]; then
    args+=("--http-proxy" "$(format_socket_addr "${BIND_HOST:-127.0.0.1}" "$HTTP_PROXY_PORT")")
  fi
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
    if [[ -n "$TOR_BRIDGE" ]]; then
      local br_line
      while IFS= read -r br_line; do
        br_line="${br_line#"${br_line%%[![:space:]]*}"}"
        br_line="${br_line%"${br_line##*[![:space:]]}"}"
        [[ -n "$br_line" ]] && args+=("--tor-bridge" "$br_line")
      done < <(printf '%s\n' "$TOR_BRIDGE" | tr ';' '\n')
    fi
    [[ -n "$TOR_BRIDGE_FILE" ]] && args+=("--tor-bridge-file" "$TOR_BRIDGE_FILE")
    [[ -n "$TOR_RELAYS" ]] && args+=("--tor-relays" "$TOR_RELAYS")
    [[ -n "$TOR_RELAY_PORTS" ]] && args+=("--tor-relay-ports" "$TOR_RELAY_PORTS")
    if [[ -n "$TOR_PT" ]]; then
      local pt_entry
      while IFS= read -r pt_entry; do
        pt_entry="${pt_entry#"${pt_entry%%[![:space:]]*}"}"
        pt_entry="${pt_entry%"${pt_entry##*[![:space:]]}"}"
        [[ -n "$pt_entry" ]] && args+=("--tor-pt" "$pt_entry")
      done < <(printf '%s\n' "$TOR_PT" | tr ';' '\n')
    fi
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
  [[ -n "$MASQUE_SNI" && "$MASQUE_SNI" != "auto" ]] && args+=("--masque-sni" "$MASQUE_SNI")

  [[ "$TLS_VERIFY" == "1" ]] && args+=("--tls-verify")
  [[ "${INSECURE:-0}" == "1" ]] && args+=("--insecure")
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
    local -a extra=()
    set -f
    read -r -a extra <<< "$EXTRA_ARGS"
    set +f
    (( ${#extra[@]} > 0 )) && args+=("${extra[@]}")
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

AETHER_CGROUP_SLICE="aether.slice"

can_use_systemd_user_scope() {
  [[ "${AETHER_DISABLE_CGROUP_SCOPE:-0}" != "1" ]] || return 1
  command -v systemd-run &>/dev/null || return 1
  command -v systemctl &>/dev/null || return 1
  [[ -d /sys/fs/cgroup ]] || return 1
  local state
  state=$(systemctl --user is-system-running 2>/dev/null || true)
  [[ "$state" == "running" || "$state" == "degraded" || "$state" == "starting" ]]
}

# Parse /proc/<pid>/cgroup content and extract "<level> <relative_path>" for
# the aether.slice ancestor in unified cgroup v2 hierarchy.
parse_aether_cgroup_slice() {
  local content="${1:-}"
  local line path slice_path level
  while IFS= read -r line; do
    [[ "$line" == 0::* ]] || continue
    path="${line#0::}"
    path="${path#/}"
    [[ -n "$path" ]] || continue
    if [[ "$path" == *"/${AETHER_CGROUP_SLICE}"/* ]]; then
      slice_path="${path%%"/${AETHER_CGROUP_SLICE}"/*}/${AETHER_CGROUP_SLICE}"
    elif [[ "$path" == *"/${AETHER_CGROUP_SLICE}" ]]; then
      slice_path="$path"
    elif [[ "$path" == "${AETHER_CGROUP_SLICE}" || "$path" == "${AETHER_CGROUP_SLICE}"/* ]]; then
      slice_path="$AETHER_CGROUP_SLICE"
    else
      continue
    fi
    [[ "$slice_path" =~ ^[A-Za-z0-9._/@:-]+$ ]] || return 1
    local IFS='/'
    local -a parts=()
    read -r -a parts <<< "$slice_path"
    level="${#parts[@]}"
    (( level >= 1 )) || return 1
    printf '%s %s\n' "$level" "$slice_path"
    return 0
  done <<< "$content"
  return 1
}

aether_cgroup_slice_info() {
  local pid="${1:-}"
  [[ "$pid" =~ ^[0-9]+$ && -r "/proc/$pid/cgroup" ]] || return 1
  local content
  content=$(cat "/proc/$pid/cgroup" 2>/dev/null || true)
  [[ -n "$content" ]] || return 1
  parse_aether_cgroup_slice "$content"
}

# List enrolled Zero Trust teams by scanning $RUN_DIR/aether-team-*.toml
# (matching Aether's enrolled_teams() convention).
list_enrolled_teams() {
  local f base team
  local -a teams=()
  for f in "$RUN_DIR"/aether-team-*.toml; do
    [[ -s "$f" ]] || continue
    base="${f##*/}"
    team="${base#aether-team-}"
    team="${team%.toml}"
    [[ -n "$team" ]] || continue
    case "$team" in
      *-secondary|*-lastconn|*-gool) continue ;;
    esac
    teams+=("$team")
  done
  if (( ${#teams[@]} > 0 )); then
    printf '%s\n' "${teams[@]}" | sort -u
  fi
}

is_team_enrolled() {
  local raw="${1:-}" norm
  norm=$(normalize_team_name "$raw" 2>/dev/null) || return 1
  [[ -s "$RUN_DIR/aether-team-${norm}.toml" ]]
}

cmd_teams() {
  list_enrolled_teams
}

# Interactive / pipe-friendly Zero Trust device enrollment using Aether's
# `--register masque` flow (handles email OTP via stdin/stdout marker, browser
# JWT token, or headless service token).
cmd_enroll() {
  local req_team="$TEAM"
  local method=""
  local email="$ACCESS_EMAIL"
  local token="${AETHER_ENROLL_TOKEN:-$ACCESS_TOKEN}"
  local client_id="${AETHER_ENROLL_CLIENT_ID:-$ACCESS_ID}"
  local client_secret="${AETHER_ENROLL_SECRET:-$ACCESS_SECRET}"
  local force=0
  local explicit_token=0 explicit_service=0 explicit_email=0

  while (( $# > 0 )); do
    case "$1" in
      --team)          req_team="${2:-}"; shift 2 ;;
      --method)        method="${2:-}"; shift 2 ;;
      --email)         email="${2:-}"; explicit_email=1; shift 2 ;;
      --token)         token="${2:-}"; explicit_token=1; shift 2 ;;
      --client-id)     client_id="${2:-}"; explicit_service=1; shift 2 ;;
      --client-secret) client_secret="${2:-}"; explicit_service=1; shift 2 ;;
      --force)         force=1; shift ;;
      *)
        echo "Unknown enroll option: $1" >&2
        return 1
        ;;
    esac
  done
  [[ -n "${AETHER_ENROLL_TOKEN:-}" ]] && explicit_token=1
  [[ -n "${AETHER_ENROLL_SECRET:-}" ]] && explicit_service=1

  local norm_team
  if ! norm_team=$(normalize_team_name "$req_team"); then
    echo "Error: a valid Zero Trust team name is required (e.g. my-org from my-org.cloudflareaccess.com)." >&2
    return 1
  fi

  local bin
  bin=$(detect_aether_bin) || {
    echo "Aether core not found. Download core or specify custom binary path." >&2
    return 1
  }

  local team_file="$RUN_DIR/aether-team-${norm_team}.toml"
  if (( force == 1 )); then
    rm -f "$team_file" \
      "$RUN_DIR/aether-team-${norm_team}-secondary.toml" \
      "$RUN_DIR/aether-team-${norm_team}-gool.toml" \
      "$RUN_DIR/aether-team-${norm_team}-lastconn.toml" 2>/dev/null || true
  elif [[ -s "$team_file" ]]; then
    _select_enrolled_team() {
      load_config
      TEAM="$norm_team"
      save_config
    }
    with_lock ctl _select_enrolled_team
    echo "Zero Trust team '${norm_team}' is already enrolled."
    return 0
  fi

  # Infer method if not specified explicitly
  if [[ -z "$method" ]]; then
    if [[ -n "$token" ]]; then
      method="token"
    elif [[ -n "$client_id" && -n "$client_secret" ]]; then
      method="service"
    elif [[ -n "$email" ]]; then
      method="email"
    else
      echo "Error: specify an enrollment method (--email, --token, or --client-id + --client-secret)." >&2
      return 1
    fi
  fi

  unset AETHER_ACCESS_TOKEN AETHER_ACCESS_CLIENT_ID AETHER_ACCESS_CLIENT_SECRET AETHER_ACCESS_EMAIL 2>/dev/null || true
  case "$method" in
    email)
      if [[ -z "$email" || "$email" != *@*.* ]]; then
        echo "Error: a valid work email address is required for one-time code sign-in." >&2
        return 1
      fi
      export AETHER_ACCESS_EMAIL="$email"
      ;;
    token)
      if [[ -z "$token" ]]; then
        echo "Error: paste the JWT token obtained from https://${norm_team}.cloudflareaccess.com/warp." >&2
        return 1
      fi
      export AETHER_ACCESS_TOKEN="$token"
      ;;
    service)
      if [[ -z "$client_id" || -z "$client_secret" ]]; then
        echo "Error: both Client ID and Client Secret are required for service token enrollment." >&2
        return 1
      fi
      export AETHER_ACCESS_CLIENT_ID="$client_id"
      export AETHER_ACCESS_CLIENT_SECRET="$client_secret"
      ;;
    *)
      echo "Error: unknown enrollment method '$method' (use email, token, or service)." >&2
      return 1
      ;;
  esac

  if [[ "$TLS_VERIFY" == "0" ]]; then
    export AETHER_TLS_VERIFY="0"
  elif [[ "$TLS_VERIFY" == "1" ]]; then
    export AETHER_TLS_VERIFY="1"
  else
    unset AETHER_TLS_VERIFY 2>/dev/null || true
  fi

  local -a enroll_args=("--team" "$norm_team" "--register" "masque")
  [[ "$PROTOCOL" == "tor-reverse" ]] && enroll_args+=("--tor-reverse")
  [[ "$PROTOCOL" == "psiphon-reverse" ]] && enroll_args+=("--psiphon-reverse")
  [[ -n "$UPSTREAM" ]] && enroll_args+=("--upstream" "$UPSTREAM")
  [[ -n "$API_ADDRESS" ]] && enroll_args+=("--api-address" "$API_ADDRESS")
  [[ -n "$API_HOST" ]] && enroll_args+=("--api-host" "$API_HOST")
  [[ -n "$API_SNI" ]] && enroll_args+=("--api-sni" "$API_SNI")
  if [[ -n "$ECH" && "$ECH" != "off" ]]; then
    enroll_args+=("--ech" "$ECH")
    [[ -n "$ECH_DNS" ]] && enroll_args+=("--ech-dns" "$ECH_DNS")
    [[ -n "$ECH_DOMAIN" ]] && enroll_args+=("--ech-domain" "$ECH_DOMAIN")
  fi
  if [[ "$FRAGMENT" == "1" ]]; then
    enroll_args+=("--fragment")
    [[ -n "$FRAGMENT_SIZE" && "$FRAGMENT_SIZE" != "8-16" ]] && enroll_args+=("--fragment-size" "$FRAGMENT_SIZE")
    [[ -n "$FRAGMENT_DELAY" && "$FRAGMENT_DELAY" != "2-10" ]] && enroll_args+=("--fragment-delay" "$FRAGMENT_DELAY")
  fi
  [[ "$TLS_VERIFY" == "1" ]] && enroll_args+=("--tls-verify")
  [[ "${INSECURE:-0}" == "1" ]] && enroll_args+=("--insecure")
  [[ -n "$LOG_LEVEL" ]] && enroll_args+=("--log-level" "$LOG_LEVEL")

  echo "[$(date -Iseconds)] [plugin] Enrolling Zero Trust team '$norm_team' via $method" >> "$LOG_FILE"

  cd "$RUN_DIR"
  local rc=0
  "$bin" "${enroll_args[@]}" || rc=$?
  if (( rc != 0 )); then
    return "$rc"
  fi

  if [[ ! -s "$team_file" ]]; then
    echo "Error: enrollment finished without creating ${team_file}." >&2
    return 1
  fi

  # Reload latest config under lock and persist the enrolled team selection.
  _persist_enrolled_team() {
    load_config
    TEAM="$norm_team"
    if [[ "$method" == "email" && ( "$explicit_email" == "1" || -z "$ACCESS_EMAIL" ) ]]; then
      ACCESS_EMAIL="$email"
    elif [[ "$method" == "service" && "$explicit_service" == "1" ]]; then
      ACCESS_ID="$client_id"
      ACCESS_SECRET="$client_secret"
    elif [[ "$method" == "token" && "$explicit_token" == "1" ]]; then
      # Clear one-time enrolment JWT now that the permanent device identity is saved.
      ACCESS_TOKEN=""
    fi
    save_config
  }
  with_lock ctl _persist_enrolled_team

  echo "Enrolled into Zero Trust organization '${norm_team}'."
  if is_running; then
    with_lock ctl cmd_restart >/dev/null 2>&1 || true
  fi
}

cmd_unenroll() {
  local req_team="${1:-$TEAM}"
  local norm_team
  if ! norm_team=$(normalize_team_name "$req_team"); then
    echo "Error: specify a valid Zero Trust team name to remove." >&2
    return 1
  fi

  rm -f \
    "$RUN_DIR/aether-team-${norm_team}.toml" \
    "$RUN_DIR/aether-team-${norm_team}-secondary.toml" \
    "$RUN_DIR/aether-team-${norm_team}-gool.toml" \
    "$RUN_DIR/aether-team-${norm_team}-lastconn.toml" 2>/dev/null || true

  if [[ "$TEAM" == "$norm_team" ]]; then
    TEAM=""
    save_config
    if is_running; then
      cmd_restart >/dev/null 2>&1 || true
    fi
  fi
  echo "Removed Zero Trust enrollment for '${norm_team}'."
}

cmd_start() {
  if is_running; then
    echo "Aether is already running."
    return 0
  fi

  if ! validate_config_combination; then
    return 1
  fi

  if [[ -n "$TEAM" ]] && ! is_team_enrolled "$TEAM"; then
    if [[ -z "$ACCESS_TOKEN" && ( -z "$ACCESS_ID" || -z "$ACCESS_SECRET" ) ]]; then
      echo "Zero Trust team '${TEAM}' is not enrolled yet. Open Settings → Zero Trust to complete email code sign-in (or run: aether-ctl enroll)." >&2
      return 1
    fi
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
  local launch_line=1
  launch_line=$(wc -l < "$LOG_FILE" 2>/dev/null || echo 1)

  setup_core_env
  cd "$RUN_DIR"
  if can_use_systemd_user_scope; then
    (
      close_inherited_lock_fds
      exec setsid systemd-run --user --scope --slice="$AETHER_CGROUP_SLICE" --quiet -- "$bin" "${ARGS[@]}"
    ) </dev/null >>"$LOG_FILE" 2>&1 &
  else
    (
      close_inherited_lock_fds
      exec setsid "$bin" "${ARGS[@]}"
    ) </dev/null >>"$LOG_FILE" 2>&1 &
  fi
  local pid=$!
  printf '%s\n%s\n' "$pid" "$bin" > "$PID_FILE"
  core_state_write "running" "$pid" "$launch_line" ""
  disown "$pid" 2>/dev/null || true

  sleep 0.6
  if ! kill -0 "$pid" 2>/dev/null; then
    local err raw_err
    raw_err=$(tail -n +"$launch_line" "$LOG_FILE" 2>/dev/null | grep -iE "error|denied|failed|cannot|unknown option|not an address|not in" | tail -n1 || true)
    [[ -z "$raw_err" ]] && raw_err=$(tail -n 2 "$LOG_FILE" 2>/dev/null | tail -n1 || true)
    err=$(translate_core_error "$raw_err")
    rm -f "$PID_FILE"
    core_state_write "failed" "" "$launch_line" "${err:-process terminated immediately}"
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

  core_state_read
  core_state_write "stopping" "${C_PID:-}" "${C_LAUNCH_LINE:-0}" ""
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
    core_state_write "stopped" "" "" ""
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

  local rogue rpid
  rogue=$(pgrep -u "$(id -u)" -f "aether.*(--masque|--wg|--gool|--mim|--tor|--psiphon)" 2>/dev/null || true)
  if [[ -n "$rogue" ]]; then
    while IFS= read -r rpid; do
      if is_aether_pid "$rpid"; then
        kill -KILL "$rpid" 2>/dev/null || true
      fi
    done <<< "$rogue"
  fi

  core_state_write "stopped" "" "" ""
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
  (( lines < 1 )) && lines=1
  (( lines > 1000 )) && lines=1000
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

  core_state_read
  analyze_core_session "$PROTOCOL" "$NO_DATA_CHECK" "${C_LAUNCH_LINE:-0}"

  local conn_state="disconnected" state_detail="" conn_error=""
  local tunnel_established="false" connectivity_verified="false"
  PROBE_CONNECTED="false"
  PROBE_VERIFIED="false"
  PROBE_FAILED="false"
  PROBE_IP=""
  PROBE_COLO=""
  PROBE_LOC=""
  PROBE_WARP=""
  PROBE_LATENCY=0

  if [[ "$running" == "true" ]]; then
    # Synchronize core.state if an external process (e.g. systemd) is running
    if [[ "$C_INTENT" != "running" && "$C_INTENT" != "stopping" ]]; then
      core_state_write "running" "$pid" "${C_LAUNCH_LINE:-0}" ""
    fi

    if [[ "$C_INTENT" == "stopping" ]]; then
      conn_state="stopping"
      state_detail="Stopping Aether core..."
    elif [[ "$LOG_TUNNEL_UP" == "true" ]]; then
      tunnel_established="true"
      probe_status_connection "$mode" "$pid"
      if [[ "$PROBE_VERIFIED" == "true" ]]; then
        connectivity_verified="true"
        conn_state="connected"
        state_detail="${LOG_DETAIL:-Tunnel verified}"
      elif [[ "$PROBE_FAILED" == "true" ]]; then
        conn_state="degraded"
        state_detail="Tunnel established, but egress network probe failed"
      else
        conn_state="verifying"
        state_detail="Tunnel established; verifying connectivity..."
      fi
    elif [[ "$LOG_HAS_DATA" == "false" ]]; then
      # Logs cleared while running or external service without plugin log file:
      # probe directly to determine real connectivity truthfully.
      probe_status_connection "$mode" "$pid"
      if [[ "$PROBE_VERIFIED" == "true" ]]; then
        tunnel_established="true"
        connectivity_verified="true"
        conn_state="connected"
        state_detail="Tunnel verified via egress probe"
      else
        local now_ts
        now_ts=$(date +%s)
        if (( C_TS > 0 && now_ts - C_TS < 12 )); then
          conn_state="starting"
          state_detail="Starting Aether core..."
        else
          conn_state="handshaking"
          state_detail="Waiting for tunnel establishment..."
        fi
      fi
    else
      # Process is alive, logs show active lifecycle stage before tunnel up
      conn_state="$LOG_PHASE"
      [[ "$conn_state" == "established" ]] && conn_state="verifying"
      [[ "$conn_state" == "failed" ]] && conn_state="reconnecting"
      state_detail="$LOG_DETAIL"
      [[ -n "$LOG_ERROR" ]] && conn_error=$(translate_core_error "$LOG_ERROR")
    fi
  else
    # Process is NOT running — clean up stale PID file if present and detect unexpected exits
    rm -f "$PID_FILE" 2>/dev/null || true
    local now_ts
    now_ts=$(date +%s)
    if [[ "$C_INTENT" == "stopping" && $(( now_ts - C_TS )) -lt 15 ]]; then
      conn_state="stopping"
      state_detail="Stopping Aether core..."
    elif [[ "$C_INTENT" == "running" || "$C_INTENT" == "failed" ]]; then
      conn_state="failed"
      local raw_fail="${C_ERR:-$LOG_ERROR}"
      if [[ -n "$raw_fail" ]]; then
        conn_error=$(translate_core_error "$raw_fail")
      else
        conn_error="Aether core exited unexpectedly. Check Core Logs for details."
      fi
      state_detail="$conn_error"
      if [[ "$C_INTENT" == "running" ]]; then
        core_state_write "failed" "" "${C_LAUNCH_LINE:-0}" "$conn_error"
      fi
    else
      conn_state="disconnected"
      state_detail="Disconnected"
    fi
  fi

  local traffic_up="" traffic_down="" uptime=""
  if [[ "$running" == "true" ]]; then
    traffic_up="${LOG_TRAFFIC_UP:-0 B}"
    traffic_down="${LOG_TRAFFIC_DOWN:-0 B}"
    if [[ -n "$LOG_UPTIME" ]]; then
      uptime="$LOG_UPTIME"
    elif [[ -n "$pid" ]]; then
      local ps_etime
      ps_etime=$(ps -p "$pid" -o etime= 2>/dev/null | tr -d ' ' || true)
      [[ -n "$ps_etime" ]] && uptime="$ps_etime"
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

  local teams_json="[]" team_enrolled="false"
  local team_list=() t
  while IFS= read -r t; do
    [[ -n "$t" ]] || continue
    team_list+=("\"$(json_escape "$t")\"")
  done < <(list_enrolled_teams)
  if (( ${#team_list[@]} > 0 )); then
    teams_json="[ $(IFS=,; echo "${team_list[*]}") ]"
  fi
  if [[ -n "$TEAM" ]] && is_team_enrolled "$TEAM"; then
    team_enrolled="true"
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
  local in_cgroup="false" cgroup_iso="false"
  plug_version=$(get_plugin_version)
  egress_kind=$(tun_egress_kind)
  egress_addr=$(tun_egress_addr)
  if [[ -n "$pid" ]] && aether_cgroup_slice_info "$pid" >/dev/null 2>&1; then
    in_cgroup="true"
  fi
  if [[ "$in_cgroup" == "true" ]] && zeptun_cgroup_mark_is_active "$pid"; then
    cgroup_iso="true"
  fi
  if [[ "$SYSROUTE_ENABLED" == "1" ]] && protocol_uses_helpers; then
    if [[ "$cgroup_iso" == "true" ]]; then
      if [[ "$egress_kind" != "warp" ]]; then
        tor_psiphon_warning="Cgroup v2 loopback isolation active for Aether and child helpers. Tor/Psiphon egress carries TCP only (Fake-IP DNS enabled)."
      fi
    else
      tor_psiphon_warning="Tor/Psiphon child helpers do not inherit SO_MARK across exec. Restart system routing to apply cgroup v2 loopback isolation."
    fi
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
  printf '  "process_alive": %s,\n' "$running"
  printf '  "pid": %s,\n' "$(json_str "$pid")"
  printf '  "tunnel_established": %s,\n' "$tunnel_established"
  printf '  "connectivity_verified": %s,\n' "$connectivity_verified"
  printf '  "connection_state": %s,\n' "$(json_str "$conn_state")"
  printf '  "state_detail": %s,\n' "$(json_str "$state_detail")"
  printf '  "connection_error": %s,\n' "$(json_str "$conn_error")"
  printf '  "active_peer": %s,\n' "$(json_str "$LOG_PEER")"
  printf '  "active_opener": %s,\n' "$(json_str "$LOG_OPENER")"
  printf '  "active_nat64": %s,\n' "$(json_str "$LOG_NAT64")"
  printf '  "connected": %s,\n' "$( [[ "$conn_state" == "connected" ]] && echo true || echo false )"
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
  printf '  "team_enrolled": %s,\n' "$team_enrolled"
  printf '  "enrolled_teams": %s,\n' "$teams_json"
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
  printf '  "aether_in_cgroup": %s,\n' "$in_cgroup"
  printf '  "zeptun_cgroup_isolation": %s,\n' "$cgroup_iso"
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
