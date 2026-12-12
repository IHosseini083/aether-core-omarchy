# Zeptun — optional system-wide TUN routing engine.
# Chain: system traffic -> zeptun TUN -> zeptun SOCKS5 -> Aether egress -> tunnel.

ZEPTUN_NFT_TABLE="omarchy_aether_cgroup"
ZEPTUN_CGROUP_NFT_FILE="$RUN_DIR/cgroup-mark.nft"
ZEPTUN_CGROUP_STATE_FILE="$RUN_DIR/cgroup-mark.state"

zeptun_log() {
  echo "[$(date -Iseconds)] [zeptun] $*" >> "$ZEPTUN_LOG_FILE"
}

# Protocols that run Tor (Arti) or spawn child helper binaries (lyrebird,
# obfs4proxy, psiphon-tunnel-core) which do not inherit Aether's SO_MARK 0xff.
# In v2.5.0, regional --handshake-via (e.g. DE) also spawns psiphon-tunnel-core.
protocol_uses_helpers() {
  case "$PROTOCOL" in
    tor|tor-only|tor-reverse|psiphon|psiphon-only|psiphon-reverse) return 0 ;;
  esac
  if [[ -n "${HANDSHAKE_VIA:-}" && "$HANDSHAKE_VIA" =~ ^[A-Za-z]{2}$ && "${H2:-0}" != "1" ]]; then
    return 0
  fi
  return 1
}

# Render an atomic nftables ruleset that marks every non-loopback packet from
# Aether's cgroup v2 slice (including all child helper processes) with fwmark
# 0xff so kernel policy routing sends them straight to the main table, plus
# postrouting masquerade for any socket that initially bound the TUN source IP.
zeptun_render_cgroup_nft() {
  local level="$1" cg_path="$2"
  [[ "$level" =~ ^[1-9][0-9]*$ ]] || return 1
  [[ "$cg_path" =~ ^[A-Za-z0-9._/@:-]+$ ]] || return 1
  [[ "$ZEPTUN_TUN" =~ ^[A-Za-z0-9._-]+$ ]] || return 1
  [[ "$ZEPTUN_FWMARK" =~ ^(0x[0-9a-fA-F]+|[0-9]+)$ ]] || return 1
  local mark_hex
  mark_hex=$(printf '0x%x' "$ZEPTUN_FWMARK")

  cat <<EOF
table inet ${ZEPTUN_NFT_TABLE}
delete table inet ${ZEPTUN_NFT_TABLE}
table inet ${ZEPTUN_NFT_TABLE} {
  chain output {
    type route hook output priority mangle; policy accept;
    socket cgroupv2 level ${level} "${cg_path}" oifname != "lo" meta mark set ${mark_hex}
  }
  chain postrouting {
    type nat hook postrouting priority srcnat; policy accept;
    meta mark ${mark_hex} oifname != "lo" oifname != "${ZEPTUN_TUN}" ip saddr 172.19.0.0/30 masquerade
    meta mark ${mark_hex} oifname != "lo" oifname != "${ZEPTUN_TUN}" ip6 saddr fdfe:dcba:9876::/126 masquerade
  }
}
EOF
}

zeptun_cgroup_mark_is_active() {
  local pid="${1:-}"
  [[ -f "$ZEPTUN_CGROUP_STATE_FILE" ]] || return 1
  [[ -n "$pid" ]] || pid=$(get_running_pid || true)
  [[ -n "$pid" ]] || return 1

  local info cg_level cg_path
  info=$(aether_cgroup_slice_info "$pid" 2>/dev/null) || return 1
  read -r cg_level cg_path <<< "$info"
  [[ -d "/sys/fs/cgroup/$cg_path" ]] || return 1

  local cur_boot cur_inode
  cur_boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)
  cur_inode=$(stat -c '%i' "/sys/fs/cgroup/$cg_path" 2>/dev/null || true)
  [[ -n "$cur_boot" && -n "$cur_inode" ]] || return 1

  local st_boot="" st_path="" st_inode="" line k v
  while IFS= read -r line; do
    k="${line%%=*}"
    v="${line#*=}"
    case "$k" in
      boot_id) st_boot="$v" ;;
      path)    st_path="$v" ;;
      inode)   st_inode="$v" ;;
    esac
  done < "$ZEPTUN_CGROUP_STATE_FILE"

  [[ "$st_boot" == "$cur_boot" && "$st_path" == "$cg_path" && "$st_inode" == "$cur_inode" ]]
}

zeptun_install_cgroup_mark() {
  local pid="${1:-}"
  [[ -n "$pid" ]] || pid=$(get_running_pid || true)
  [[ -n "$pid" ]] || return 1

  if zeptun_cgroup_mark_is_active "$pid"; then
    zeptun_log "cgroup v2 loopback isolation already active for current aether.slice"
    return 0
  fi

  if ! command -v nft &>/dev/null; then
    zeptun_log "nft binary not found; cannot install cgroup v2 loopback isolation"
    echo "Warning: nftables (nft) not found; falling back to static IP loop guards." >&2
    return 1
  fi

  local info cg_level cg_path
  if ! info=$(aether_cgroup_slice_info "$pid"); then
    zeptun_log "process $pid is not inside $AETHER_CGROUP_SLICE; skipping cgroup mark"
    return 1
  fi
  read -r cg_level cg_path <<< "$info"
  if [[ ! -d "/sys/fs/cgroup/$cg_path" ]]; then
    zeptun_log "cgroup path /sys/fs/cgroup/$cg_path not found"
    return 1
  fi

  local cur_boot cur_inode tmp_nft
  cur_boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)
  cur_inode=$(stat -c '%i' "/sys/fs/cgroup/$cg_path" 2>/dev/null || true)
  tmp_nft=$(mktemp "$RUN_DIR/.cgroup-mark.nft.XXXXXX")
  zeptun_render_cgroup_nft "$cg_level" "$cg_path" > "$tmp_nft" || {
    rm -f "$tmp_nft"
    return 1
  }
  chmod 600 "$tmp_nft" 2>/dev/null || true
  mv -f "$tmp_nft" "$ZEPTUN_CGROUP_NFT_FILE"

  local applied=0
  if [[ "$(id -u)" -eq 0 ]]; then
    if nft -f "$ZEPTUN_CGROUP_NFT_FILE" 2>/dev/null; then
      applied=1
    fi
  elif command -v sudo &>/dev/null && sudo -n nft -f "$ZEPTUN_CGROUP_NFT_FILE" 2>/dev/null; then
    applied=1
  elif command -v pkexec &>/dev/null; then
    echo "Approve the privilege prompt to enable cgroup v2 loopback isolation for Tor/Psiphon…"
    if timeout 120 pkexec nft -f "$ZEPTUN_CGROUP_NFT_FILE" 2>/dev/null; then
      applied=1
    fi
  fi

  if (( applied != 1 )); then
    zeptun_log "failed to apply cgroup nftables rule ($ZEPTUN_CGROUP_NFT_FILE)"
    echo "Cgroup loopback isolation not applied. To apply manually:" >&2
    echo "  sudo nft -f $ZEPTUN_CGROUP_NFT_FILE" >&2
    return 1
  fi

  local tmp_st
  tmp_st=$(mktemp "$RUN_DIR/.cgroup-mark.state.XXXXXX" 2>/dev/null || true)
  if [[ -n "$tmp_st" ]]; then
    {
      printf 'boot_id=%s\n' "$cur_boot"
      printf 'path=%s\n' "$cg_path"
      printf 'inode=%s\n' "$cur_inode"
    } > "$tmp_st"
    chmod 600 "$tmp_st" 2>/dev/null || true
    mv -f "$tmp_st" "$ZEPTUN_CGROUP_STATE_FILE" 2>/dev/null || rm -f "$tmp_st"
  fi
  zeptun_log "applied cgroup v2 loopback isolation (level $cg_level, $cg_path, inode $cur_inode)"
  return 0
}

zeptun_remove_cgroup_mark() {
  command -v nft &>/dev/null || return 0
  if [[ "$(id -u)" -eq 0 ]]; then
    nft delete table inet "$ZEPTUN_NFT_TABLE" 2>/dev/null || true
    rm -f "$ZEPTUN_CGROUP_STATE_FILE" 2>/dev/null || true
  elif command -v sudo &>/dev/null && sudo -n nft delete table inet "$ZEPTUN_NFT_TABLE" 2>/dev/null; then
    rm -f "$ZEPTUN_CGROUP_STATE_FILE" 2>/dev/null || true
    zeptun_log "removed nftables table inet $ZEPTUN_NFT_TABLE"
  fi
}

zeptun_state_write() {
  local state="$1" pid="${2:-}" retries="${3:-0}" error="${4:-}"
  local tmp_state
  tmp_state=$(mktemp "$RUN_DIR/.zeptun.state.XXXXXX" 2>/dev/null || true)
  if [[ -n "$tmp_state" ]]; then
    {
      printf 'state=%s\n' "$state"
      printf 'pid=%s\n' "$pid"
      printf 'ts=%s\n' "$(date +%s)"
      printf 'retries=%s\n' "$retries"
      printf 'error=%s\n' "$error"
    } > "$tmp_state"
    mv -f "$tmp_state" "$ZEPTUN_STATE_FILE" 2>/dev/null || rm -f "$tmp_state"
  else
    {
      printf 'state=%s\n' "$state"
      printf 'pid=%s\n' "$pid"
      printf 'ts=%s\n' "$(date +%s)"
      printf 'retries=%s\n' "$retries"
      printf 'error=%s\n' "$error"
    } > "$ZEPTUN_STATE_FILE"
  fi
}

zeptun_state_read() {
  Z_STATE="DISABLED" Z_PID="" Z_TS=0 Z_RETRIES=0 Z_ERR=""
  [[ -f "$ZEPTUN_STATE_FILE" ]] || return 0
  local line key val
  while IFS= read -r line; do
    key="${line%%=*}"
    val="${line#*=}"
    case "$key" in
      state)   Z_STATE="$val" ;;
      pid)     Z_PID="$val" ;;
      ts)      [[ "$val" =~ ^[0-9]+$ ]] && Z_TS="$val" ;;
      retries) [[ "$val" =~ ^[0-9]+$ ]] && Z_RETRIES="$val" ;;
      error)   Z_ERR="$val" ;;
    esac
  done < "$ZEPTUN_STATE_FILE"
}

get_zeptun_version() {
  local binary="$1"
  [[ -x "$binary" ]] || return 1
  local ver
  ver=$(timeout 3 "$binary" version 2>/dev/null | head -n1 | awk '{print $1 " " $2}' || true)
  echo "${ver:-Unknown version}"
}

is_zeptun_bin() {
  local candidate="$1"
  [[ -n "$candidate" && -x "$candidate" ]] || return 1
  local out
  out=$(timeout 5 "$candidate" help 2>&1 || true)
  if [[ "${out,,}" == *"auto-route"* || "${out,,}" == *"socks5"* ]]; then
    return 0
  fi
  out=$(timeout 5 "$candidate" --help 2>&1 || true)
  [[ "${out,,}" == *"auto-route"* || "${out,,}" == *"socks5"* ]]
}

zeptun_discover_bin() {
  local candidates=(
    "$ZEPTUN_BIN"
    "$BIN_DIR/zeptun"
    "$HOME/.local/bin/zeptun"
    "/usr/local/bin/zeptun"
  )
  local seen="" cand
  for cand in "${candidates[@]}"; do
    [[ -n "$cand" ]] || continue
    [[ " $seen " != *" $cand "* ]] || continue
    seen="$seen $cand"
    if is_zeptun_bin "$cand"; then
      echo "$cand"
      return 0
    fi
  done
  while IFS= read -r cand; do
    [[ -n "$cand" ]] || continue
    [[ " $seen " != *" $cand "* ]] || continue
    seen="$seen $cand"
    if is_zeptun_bin "$cand"; then
      echo "$cand"
      return 0
    fi
  done < <(which -a zeptun 2>/dev/null || true)
  return 1
}

zeptun_discover_bin_cached() {
  local cache="$RUN_DIR/zeptun.cache"
  if [[ -f "$cache" ]]; then
    local mtime now
    mtime=$(stat -c%Y "$cache" 2>/dev/null || echo 0)
    now=$(date +%s)
    if (( now - mtime < 60 )); then
      local cached
      cached=$(cat "$cache" 2>/dev/null || true)
      [[ -z "$cached" ]] && return 1
      if [[ -x "$cached" ]]; then
        echo "$cached"
        return 0
      fi
    fi
  fi
  local result tmp_cache
  tmp_cache=$(mktemp "$RUN_DIR/.zeptun.cache.XXXXXX" 2>/dev/null || true)
  if ! result=$(zeptun_discover_bin); then
    if [[ -n "$tmp_cache" ]]; then
      printf '' > "$tmp_cache"
      mv -f "$tmp_cache" "$cache" 2>/dev/null || rm -f "$tmp_cache"
    fi
    return 1
  fi
  if [[ -n "$tmp_cache" ]]; then
    printf '%s' "$result" > "$tmp_cache"
    mv -f "$tmp_cache" "$cache" 2>/dev/null || rm -f "$tmp_cache"
  fi
  printf '%s' "$result"
}

zeptun_ensure_cap() {
  ensure_cap_net_admin "$1" "Zeptun"
}

is_zeptun_pid() {
  local pid="$1" rec_bin="${2:-}"
  [[ "$pid" =~ ^[0-9]+$ ]] || return 1
  [[ -r "/proc/$pid/cmdline" ]] || return 1
  local cmdline
  cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
  if [[ -n "$rec_bin" ]]; then
    [[ "$cmdline" == *"$rec_bin"* ]] && return 0
  fi
  [[ "$cmdline" == *"zeptun"* && ( "$cmdline" == *"$ZEPTUN_CONF"* || "$cmdline" == *"--auto-route"* || "$cmdline" == *"$ZEPTUN_TUN"* ) ]]
}

zeptun_get_pid() {
  if [[ -f "$ZEPTUN_PID_FILE" ]]; then
    local pid rec_bin
    pid=$(head -n1 "$ZEPTUN_PID_FILE" 2>/dev/null || true)
    rec_bin=$(sed -n '2p' "$ZEPTUN_PID_FILE" 2>/dev/null || true)
    if is_zeptun_pid "$pid" "$rec_bin"; then
      echo "$pid"
      return 0
    fi
  fi
  local pids p
  pids=$(pgrep -u "$(id -u)" -f "zeptun.*(zeptun\.toml|${ZEPTUN_TUN}|--auto-route)" 2>/dev/null || true)
  while IFS= read -r p; do
    if is_zeptun_pid "$p"; then
      echo "$p"
      return 0
    fi
  done <<< "$pids"
  return 1
}

zeptun_cleanup_network() {
  zeptun_remove_cgroup_mark
  if command -v resolvectl &>/dev/null; then
    resolvectl revert "$ZEPTUN_TUN" 2>/dev/null || true
    resolvectl flush-caches 2>/dev/null || true
  fi
  if command -v ip &>/dev/null; then
    while ip rule del lookup "$ZEPTUN_TABLE" 2>/dev/null; do
      zeptun_log "removed stale policy rule for table $ZEPTUN_TABLE"
    done
    if ip link show "$ZEPTUN_TUN" &>/dev/null; then
      ip link del "$ZEPTUN_TUN" 2>/dev/null || true
      zeptun_log "removed stale interface $ZEPTUN_TUN"
    fi
  fi
}

zeptun_kill_pid() {
  local pid="$1"
  kill -INT "$pid" 2>/dev/null || true
  for _ in {1..40}; do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 0.1
  done
  kill -TERM "$pid" 2>/dev/null || true
  for _ in {1..20}; do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 0.1
  done
  kill -KILL "$pid" 2>/dev/null || true
}

zeptun_teardown() {
  local pid
  pid=$(zeptun_get_pid || true)
  [[ -n "$pid" ]] && zeptun_kill_pid "$pid"
  rm -f "$ZEPTUN_PID_FILE"
  zeptun_cleanup_network
}

# Stop the running Zeptun process & network policy WITHOUT mutating SYSROUTE_ENABLED.
# Used internally for restarts, config reloads, and protocol switches.
zeptun_stop_engine() {
  zeptun_state_read
  if [[ "$Z_STATE" != "RUNNING" && "$Z_STATE" != "STARTING" && "$Z_STATE" != "STOPPING" ]]; then
    zeptun_teardown
    zeptun_state_write "STOPPED" "" "$Z_RETRIES" ""
    return 0
  fi
  zeptun_state_write "STOPPING" "$Z_PID" "$Z_RETRIES" ""
  zeptun_log "stopping engine"
  zeptun_teardown
  zeptun_state_write "STOPPED" "" "$Z_RETRIES" ""
}

tun_egress_addr() {
  local addr
  case "$PROTOCOL" in
    tor)     addr="${TOR_BIND:-127.0.0.1:1820}" ;;
    psiphon) addr="${PSIPHON_BIND:-127.0.0.1:1821}" ;;
    *)       addr="$(format_socket_addr "${BIND_HOST:-127.0.0.1}" "${SOCKS_PORT:-1819}")" ;;
  esac
  [[ "$addr" == *:* ]] || addr="127.0.0.1:${addr}"
  dialable_addr "$addr"
}

tun_egress_kind() {
  case "$PROTOCOL" in
    tor|tor-only)         printf 'tor' ;;
    psiphon|psiphon-only) printf 'psiphon' ;;
    *)                    printf 'warp' ;;
  esac
}

probe_egress() {
  local addr="${1:-127.0.0.1:${SOCKS_PORT}}"
  local kind="${2:-warp}"
  local trace
  trace=$(curl -s --connect-timeout 2 -m 4 --max-filesize 65536 -x "socks5h://${addr}" https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null || true)
  if [[ "$trace" == *"warp="* ]]; then
    case "$kind" in
      warp) [[ "$trace" == *"warp=on"* || "$trace" == *"warp=plus"* ]] && return 0 ;;
      *)    [[ "$trace" == *"warp=off"* ]] && return 0 ;;
    esac
    return 1
  fi
  [[ "$kind" == "warp" ]] && return 1
  local code
  code=$(curl -s -o /dev/null -w '%{http_code}' --connect-timeout 2 -m 5 -x "socks5h://${addr}" https://www.gstatic.com/generate_204 2>/dev/null || true)
  [[ "$code" == "204" || "$code" == "200" ]]
}

e2e_system_check() {
  local kind="${1:-warp}"
  local trace
  trace=$(curl -s --connect-timeout 3 -m 6 --max-filesize 65536 https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null || true)
  if [[ "$trace" == *"warp="* ]]; then
    case "$kind" in
      warp) [[ "$trace" == *"warp=on"* || "$trace" == *"warp=plus"* ]] && return 0 ;;
      *)    [[ "$trace" == *"warp=off"* ]] && return 0 ;;
    esac
    return 1
  fi
  [[ "$kind" == "warp" ]] && return 1
  local code
  code=$(curl -s -o /dev/null -w '%{http_code}' --connect-timeout 3 -m 6 https://www.gstatic.com/generate_204 2>/dev/null || true)
  [[ "$code" == "204" ]]
}

zeptun_loop_guards() {
  local excludes=()
  local aether_pid line ip
  aether_pid=$(get_running_pid || true)
  if [[ -n "$aether_pid" ]] && command -v ss &>/dev/null; then
    local -a guard_pids=("$aether_pid")
    local child subchild pt_pid
    while IFS= read -r child; do
      [[ -n "$child" ]] && guard_pids+=("$child")
      while IFS= read -r subchild; do
        [[ -n "$subchild" ]] && guard_pids+=("$subchild")
      done < <(pgrep -P "$child" 2>/dev/null || true)
    done < <(pgrep -P "$aether_pid" 2>/dev/null || true)
    while IFS= read -r pt_pid; do
      [[ -n "$pt_pid" ]] && guard_pids+=("$pt_pid")
    done < <(pgrep -u "$(id -u)" -f "lyrebird|psiphon-tunnel-core" 2>/dev/null || true)

    local pid_list
    pid_list=$(IFS='|'; echo "${guard_pids[*]}")
    while IFS= read -r line; do
      ip=$(awk '{print $5}' <<< "$line" | sed 's/:[0-9]*$//; s/^\[//; s/\]$//')
      [[ "$ip" =~ ^[0-9a-fA-F:.]+$ ]] || continue
      case "$ip" in
        127.*|0.0.0.0|::1|::) continue ;;
      esac
      [[ " ${excludes[*]:-} " == *" $ip "* ]] || excludes+=("$ip")
    done < <(timeout 2 ss -tnp state established 2>/dev/null | grep -E "pid=(${pid_list})[^0-9]" || true)
  fi
  printf '%s\n' "${excludes[@]:-}"
}

zeptun_write_conf() {
  local socks_server egress_kind
  socks_server=$(tun_egress_addr)
  egress_kind=$(tun_egress_kind)
  local v6="$SYSROUTE_IPV6" dns_mode="$SYSROUTE_DNS_MODE" udp_mode="${SYSROUTE_UDP_MODE:-udp}"
  local preset="${SYSROUTE_PRESET:-desktop}" mtu="${SYSROUTE_MTU:-1500}"
  local socks_udp="true"

  # Tor and Psiphon SOCKS5 servers only support TCP CONNECT (no UDP ASSOCIATE
  # and no Zeptun UDP-over-TCP framing). Disable SOCKS5 UDP cleanly for those
  # egress kinds unless explicitly overridden, or when sysroute_udp_mode=off.
  if [[ "$udp_mode" == "off" ]]; then
    socks_udp="false"
    udp_mode="udp"
  elif [[ "$egress_kind" == "tor" || "$egress_kind" == "psiphon" ]]; then
    socks_udp="false"
    udp_mode="udp"
  fi

  local address
  if [[ "$v6" == "1" ]]; then
    address='address = ["172.19.0.1/30", "fdfe:dcba:9876::1/126"]'
  else
    address='address = ["172.19.0.1/30"]'
  fi

  local dns_upstream="" first_dns normalized_dns=""
  first_dns=$(echo "$SYSROUTE_DNS_SERVERS" | tr ',' ' ' | awk '{print $1}')
  if [[ -n "$first_dns" ]] && normalized_dns=$(normalize_dns_endpoint "$first_dns"); then
    dns_upstream="upstream = \"${normalized_dns}\""
  elif [[ -n "$first_dns" ]]; then
    zeptun_log "ignored malformed DNS server: $first_dns"
  fi

  local fake_ip_val="false" hijack_val="false" strict_val="false"
  local auto_redirect_val="false" tcp_fastopen_val="false" offload_val="true"
  local resolved_val="false"
  [[ "$SYSROUTE_FAKE_IP" == "1" ]] && fake_ip_val="true"
  # Tor and Psiphon SOCKS5 egress only carries TCP (no UDP ASSOCIATE), so
  # enable Fake-IP DNS automatically unless DNS is explicitly disabled.
  if [[ "$egress_kind" == "tor" || "$egress_kind" == "psiphon" ]] && [[ "$dns_mode" != "off" && "$fake_ip_val" != "true" ]]; then
    fake_ip_val="true"
    zeptun_log "auto-enabled Fake-IP DNS for TCP-only $egress_kind egress"
  fi
  [[ "$SYSROUTE_DNS_HIJACK" == "1" || "$dns_mode" == "hijack" ]] && hijack_val="true"
  [[ "$SYSROUTE_STRICT_ROUTE" == "1" ]] && strict_val="true"
  [[ "$SYSROUTE_AUTO_REDIRECT" == "1" ]] && auto_redirect_val="true"
  [[ "$SYSROUTE_TCP_FASTOPEN" == "1" ]] && tcp_fastopen_val="true"
  [[ "$SYSROUTE_OFFLOAD" == "0" ]] && offload_val="false"
  [[ "$dns_mode" == "systemd_resolved" ]] && resolved_val="true"

  local dns_block
  case "$dns_mode" in
    off)
      dns_block=$'fake_ip = false\nhijack = false\nsystemd_resolved = false'
      ;;
    *)
      dns_block="fake_ip = ${fake_ip_val}"$'\n'"hijack = ${hijack_val}"
      [[ -n "$dns_upstream" ]] && dns_block+=$'\n'"$dns_upstream"
      dns_block+=$'\n'"systemd_resolved = ${resolved_val}"
      ;;
  esac

  local -a excludes=(
    "10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "127.0.0.0/8"
    "169.254.0.0/16" "224.0.0.0/4" "255.255.255.255/32"
    "fc00::/7" "fe80::/10" "ff00::/8" "::1/128"
  )
  local entry norm_entry
  if [[ -n "$SYSROUTE_EXCLUDE" ]]; then
    local -a user_excludes=()
    IFS=', ' read -r -a user_excludes <<< "$SYSROUTE_EXCLUDE"
    for entry in "${user_excludes[@]}"; do
      [[ -n "$entry" ]] || continue
      if norm_entry=$(normalize_cidr_prefix "$entry"); then
        [[ " ${excludes[*]} " == *" $norm_entry "* ]] || excludes+=("$norm_entry")
      else
        zeptun_log "ignored malformed exclusion: $entry"
      fi
    done
  fi
  while IFS= read -r entry; do
    [[ -n "$entry" ]] || continue
    if norm_entry=$(normalize_cidr_prefix "$entry"); then
      [[ " ${excludes[*]} " == *" $norm_entry "* ]] || excludes+=("$norm_entry")
    fi
  done < <(zeptun_loop_guards)

  local exclude_lines=""
  for entry in "${excludes[@]}"; do
    [[ -n "$exclude_lines" ]] && exclude_lines+=", "
    exclude_lines+="\"$entry\""
  done

  local uid_block=""
  if [[ -n "$SYSROUTE_EXCLUDE_UIDS" ]]; then
    local -a uids=() raw_uids=()
    IFS=', ' read -r -a raw_uids <<< "$SYSROUTE_EXCLUDE_UIDS"
    for entry in "${raw_uids[@]}"; do
      [[ -n "$entry" ]] || continue
      if [[ "$entry" =~ ^[0-9]+(-[0-9]+)?$ ]]; then
        uids+=("\"$entry\"")
      else
        zeptun_log "ignored malformed UID exclusion: $entry"
      fi
    done
    if (( ${#uids[@]} > 0 )); then
      uid_block="exclude_uid = [$(IFS=', '; echo "${uids[*]}")]"
    fi
  fi

  local tmp_conf
  tmp_conf=$(mktemp "$RUN_DIR/.zeptun.toml.XXXXXX")
  cat > "$tmp_conf" <<EOF
preset = "$preset"
log_level = "${SYSROUTE_LOG_LEVEL:-warn}"
stats_interval_s = 0

[tun]
name = "$ZEPTUN_TUN"
mtu = $mtu
offload = $offload_val
$address

[stack]
mode = "${SYSROUTE_STACK_MODE:-userspace}"
congestion = "${SYSROUTE_CONGESTION:-cubic}"
udp = true

[handler]
kind = "socks5"
tcp_fastopen = $tcp_fastopen_val

[handler.socks5]
server = "$socks_server"
udp = $socks_udp
udp_mode = "$udp_mode"

[route]
auto_route = true
table = $ZEPTUN_TABLE
fwmark = $ZEPTUN_FWMARK
strict = $strict_val
auto_redirect = $auto_redirect_val
exclude = [$exclude_lines]
$uid_block

[io]
backend = "${SYSROUTE_IO_BACKEND:-auto}"
monitor_network = true

[dns]
$dns_block
EOF
  chmod 600 "$tmp_conf" 2>/dev/null || true
  mv -f "$tmp_conf" "$ZEPTUN_CONF"
}

zeptun_spawn_async_start() {
  local log="$DATA_DIR/zeptun-spawn.log"
  (
    close_inherited_lock_fds
    exec setsid "$CTL_BIN" system-route start
  ) >> "$log" 2>&1 < /dev/null &
  disown 2>/dev/null || true
}

zeptun_backoff_secs() {
  case "$1" in
    0) echo 2 ;;
    1) echo 4 ;;
    *) echo 8 ;;
  esac
}

zeptun_watchdog() {
  zeptun_state_read

  if [[ "$SYSROUTE_ENABLED" != "1" && "$Z_STATE" != "DISABLED" && "$Z_STATE" != "FAILED" ]]; then
    zeptun_teardown
    zeptun_state_write "DISABLED"
    return 0
  fi
  [[ "$SYSROUTE_ENABLED" == "1" ]] || return 0

  local now
  now=$(date +%s)

  case "$Z_STATE" in
    RUNNING)
      local pid
      pid=$(zeptun_get_pid || true)
      if [[ -z "$pid" ]]; then
        zeptun_log "engine died (recorded pid ${Z_PID:-unknown}); cleaning up"
        zeptun_cleanup_network
        rm -f "$ZEPTUN_PID_FILE"
        local retries=$(( Z_RETRIES + 1 ))
        if (( retries <= 3 )); then
          zeptun_state_write "STOPPED" "" "$retries" "engine crashed; retry $retries/3"
        else
          zeptun_state_write "FAILED" "" "$retries" "engine crashed; retry limit reached"
        fi
      fi
      ;;
    STARTING)
      if (( now - Z_TS > 45 )); then
        zeptun_log "startup exceeded 45s; tearing down"
        zeptun_teardown
        zeptun_state_write "FAILED" "" "$Z_RETRIES" "startup timed out"
      fi
      ;;
    STOPPING)
      if (( now - Z_TS > 15 )); then
        zeptun_log "stop exceeded 15s; forcing teardown"
        zeptun_teardown
        zeptun_state_write "STOPPED" "" "$Z_RETRIES" ""
      fi
      ;;
    STOPPED)
      if [[ "$SYSROUTE_PERSISTENT" == "1" ]] && is_running; then
        zeptun_spawn_async_start
      fi
      ;;
    FAILED)
      if [[ "$SYSROUTE_PERSISTENT" == "1" && "$Z_RETRIES" -lt 3 ]]; then
        local backoff
        backoff=$(zeptun_backoff_secs "$Z_RETRIES")
        if (( now - Z_TS >= backoff )); then
          zeptun_spawn_async_start
        fi
      fi
      ;;
  esac
}

cmd_system_route_start() {
  if [[ "$SYSROUTE_ENABLED" != "1" ]]; then
    SYSROUTE_ENABLED="1"
    save_config
  fi

  zeptun_state_read
  if [[ "$Z_STATE" == "STARTING" || "$Z_STATE" == "RUNNING" ]]; then
    echo "System routing already ${Z_STATE}."
    return 0
  fi

  local zbin
  zbin=$(zeptun_discover_bin_cached) || {
    zeptun_state_write "FAILED" "" "$Z_RETRIES" "zeptun binary not found"
    echo "Zeptun binary not found. Install it (Routing tab) or set zeptun_bin." >&2
    return 1
  }

  if ! is_running; then
    zeptun_state_write "FAILED" "" "$Z_RETRIES" "aether not running"
    echo "Aether is not running. Start the tunnel first." >&2
    return 1
  fi

  local abin
  abin=$(detect_aether_bin) || {
    zeptun_state_write "FAILED" "" "$Z_RETRIES" "aether binary not found"
    return 1
  }
  if ! ensure_cap_net_admin "$abin" "Aether core"; then
    zeptun_state_write "FAILED" "" "$Z_RETRIES" "core lacks CAP_NET_ADMIN"
    return 1
  fi

  local core_needs_restart=0
  if [[ "$MARK" != "1" && "$MARK" != "0xff" ]]; then
    zeptun_log "enabling firewall mark on the core for loop prevention"
    echo "Enabling firewall mark (SO_MARK 0xff) for loop prevention…"
    MARK="1"
    save_config
    core_needs_restart=1
  fi

  if is_running; then
    local apid
    apid=$(get_running_pid || true)
    if [[ -n "$apid" && -r "/proc/$apid/cmdline" ]]; then
      local acmd
      acmd=$(tr '\0' ' ' < "/proc/$apid/cmdline" 2>/dev/null || true)
      [[ "$acmd" != *"--mark"* ]] && core_needs_restart=1
    fi
    if protocol_uses_helpers && can_use_systemd_user_scope && [[ -n "$apid" ]]; then
      if ! aether_cgroup_slice_info "$apid" >/dev/null 2>&1; then
        zeptun_log "restarting core inside $AETHER_CGROUP_SLICE for helper loopback isolation"
        core_needs_restart=1
      fi
    fi
  fi

  if (( core_needs_restart == 1 )) && is_running; then
    cmd_restart_internal 1 >/dev/null
  fi

  local egress kind tries=3 ready=0 i
  egress=$(tun_egress_addr)
  kind=$(tun_egress_kind)
  [[ "$kind" != "warp" ]] && tries=12
  for (( i = 1; i <= tries; i++ )); do
    if probe_egress "$egress" "$kind" >/dev/null 2>&1; then
      ready=1
      break
    fi
    sleep 1
  done
  if (( ready != 1 )); then
    zeptun_state_write "FAILED" "" "$Z_RETRIES" "aether egress SOCKS not ready"
    echo "Aether egress SOCKS endpoint ($egress) is not passing traffic." >&2
    return 1
  fi

  local cgroup_iso_ok=0
  if protocol_uses_helpers; then
    local live_apid
    live_apid=$(get_running_pid || true)
    if [[ -n "$live_apid" ]] && zeptun_install_cgroup_mark "$live_apid"; then
      cgroup_iso_ok=1
    fi
  fi

  if ! zeptun_ensure_cap "$zbin"; then
    zeptun_state_write "FAILED" "" "$Z_RETRIES" "missing CAP_NET_ADMIN"
    return 1
  fi

  rotate_file_if_needed "$ZEPTUN_LOG_FILE"
  zeptun_write_conf

  zeptun_state_write "STARTING"
  zeptun_log "launching $zbin run -c $ZEPTUN_CONF"

  cd "$RUN_DIR"
  (
    close_inherited_lock_fds
    exec "$zbin" run -c "$ZEPTUN_CONF"
  ) </dev/null >>"$ZEPTUN_LOG_FILE" 2>&1 &
  local pid=$!
  printf '%s\n%s\n' "$pid" "$zbin" > "$ZEPTUN_PID_FILE"
  disown "$pid" 2>/dev/null || true

  local up=0
  for i in {1..20}; do
    kill -0 "$pid" 2>/dev/null || { up=0; break; }
    if ip link show "$ZEPTUN_TUN" &>/dev/null; then
      up=1
      break
    fi
    sleep 0.25
  done
  if (( up != 1 )); then
    local err
    err=$(tail -n 6 "$ZEPTUN_LOG_FILE" 2>/dev/null | grep -iE "error|denied|failed|cannot" | head -n1 || true)
    [[ -z "$err" ]] && err=$(tail -n 2 "$ZEPTUN_LOG_FILE" 2>/dev/null | head -n1 || true)
    zeptun_teardown
    zeptun_state_write "FAILED" "" "$Z_RETRIES" "${err:-tun device did not appear}"
    echo "Failed to start system routing: ${err:-tun device did not appear}" >&2
    return 1
  fi

  local rule=0
  for i in {1..8}; do
    if ip rule show 2>/dev/null | grep -q "lookup $ZEPTUN_TABLE\|table $ZEPTUN_TABLE"; then
      rule=1
      break
    fi
    sleep 0.25
  done
  if (( rule != 1 )); then
    zeptun_teardown
    zeptun_state_write "FAILED" "" "$Z_RETRIES" "policy rule for table $ZEPTUN_TABLE missing"
    echo "Failed to start system routing: routing policy was not installed" >&2
    return 1
  fi

  # Zeptun v1.1.3 handles systemd-resolved natively when dns.systemd_resolved = true.
  # Flush caches and apply resolvectl fallback only if zeptun did not attach DNS.
  if [[ "$SYSROUTE_DNS_MODE" == "systemd_resolved" ]] && command -v resolvectl &>/dev/null; then
    if ! resolvectl dns "$ZEPTUN_TUN" 2>/dev/null | grep -qE '[0-9]+\.[0-9]+|:'; then
      local -a dns_list=()
      IFS=', ' read -r -a dns_list <<< "$SYSROUTE_DNS_SERVERS"
      if (( ${#dns_list[@]} > 0 )); then
        resolvectl dns "$ZEPTUN_TUN" "${dns_list[@]}" 2>/dev/null || true
      else
        resolvectl dns "$ZEPTUN_TUN" 1.1.1.1 8.8.8.8 2>/dev/null || true
      fi
      resolvectl domain "$ZEPTUN_TUN" "~." 2>/dev/null || true
      resolvectl default-route "$ZEPTUN_TUN" true 2>/dev/null || true
    fi
    resolvectl flush-caches 2>/dev/null || true
  elif command -v resolvectl &>/dev/null; then
    resolvectl flush-caches 2>/dev/null || true
  fi

  local ok=0
  for i in 1 2 3; do
    if e2e_system_check "$kind"; then
      ok=1
      break
    fi
    sleep 1
  done
  if (( ok != 1 )); then
    zeptun_teardown
    if protocol_uses_helpers && (( cgroup_iso_ok != 1 )); then
      zeptun_state_write "FAILED" "" "$Z_RETRIES" "end-to-end check failed (cgroup isolation inactive)"
      echo "System routing failed end-to-end because Tor/Psiphon helper loopback isolation was not applied. Approve the nftables prompt or run: sudo nft -f $ZEPTUN_CGROUP_NFT_FILE" >&2
    else
      zeptun_state_write "FAILED" "" "$Z_RETRIES" "end-to-end check failed"
      echo "System routing did not pass traffic end-to-end; restored previous network state." >&2
    fi
    return 1
  fi

  zeptun_state_write "RUNNING" "$pid" 0 ""
  zeptun_log "system routing active (pid $pid, tun $ZEPTUN_TUN, table $ZEPTUN_TABLE, egress $kind via $egress)"
  if [[ "$kind" == "warp" ]]; then
    echo "System routing active (tun $ZEPTUN_TUN)."
  else
    echo "System routing active (tun $ZEPTUN_TUN, $kind egress via $egress)."
  fi
}

cmd_system_route_stop() {
  SYSROUTE_ENABLED="0"
  save_config
  zeptun_stop_engine
  echo "System routing stopped."
}

cmd_system_route_restart() {
  zeptun_stop_engine
  sleep 0.3
  cmd_system_route_start
}

cmd_system_route_status() {
  zeptun_watchdog
  zeptun_state_read
  local zstate="$Z_STATE"
  if [[ "$SYSROUTE_ENABLED" != "1" && "$zstate" != "FAILED" && "$zstate" != "STOPPING" ]]; then
    zstate="DISABLED"
    Z_ERR=""
  fi
  local zbin zpid cap="false" zversion="" plug_version now uptime=0 apid="" in_cgroup="false" cgroup_iso="false"
  zbin=$(zeptun_discover_bin_cached || true)
  zpid=$(zeptun_get_pid || true)
  [[ "$zstate" != "RUNNING" ]] && zpid=""
  [[ -n "$zbin" ]] && has_cap_net_admin "$zbin" && cap="true"
  [[ -n "$zbin" ]] && zversion=$(get_zeptun_version "$zbin")
  plug_version=$(get_plugin_version)
  now=$(date +%s)
  [[ "$zstate" == "RUNNING" && "$Z_TS" -gt 0 ]] && uptime=$(( now - Z_TS ))
  apid=$(get_running_pid || true)
  if [[ -n "$apid" ]] && aether_cgroup_slice_info "$apid" >/dev/null 2>&1; then
    in_cgroup="true"
    zeptun_cgroup_mark_is_active "$apid" && cgroup_iso="true"
  fi

  cat <<EOF
{
  "plugin_version": $(json_str "$plug_version"),
  "zeptun_version": $(json_str "$zversion"),
  "zeptun_state": $(json_str "$zstate"),
  "zeptun_available": $( [[ -n "$zbin" ]] && echo true || echo false ),
  "zeptun_binary": $(json_str "$zbin"),
  "zeptun_pid": $(json_str "$zpid"),
  "zeptun_tun": $(json_str "$ZEPTUN_TUN"),
  "zeptun_has_cap_net_admin": $cap,
  "zeptun_retries": $(json_num "$Z_RETRIES" 0),
  "zeptun_uptime_s": $(json_num "$uptime" 0),
  "zeptun_error": $(json_str "$Z_ERR"),
  "aether_in_cgroup": $in_cgroup,
  "zeptun_cgroup_isolation": $cgroup_iso,
  "sysroute_enabled": $(json_bool "$SYSROUTE_ENABLED"),
  "sysroute_ipv6": $(json_bool "$SYSROUTE_IPV6"),
  "sysroute_dns_mode": $(json_str "$SYSROUTE_DNS_MODE"),
  "sysroute_dns_servers": $(json_str "$SYSROUTE_DNS_SERVERS"),
  "sysroute_fake_ip": $(json_bool "$SYSROUTE_FAKE_IP"),
  "sysroute_dns_hijack": $(json_bool "$SYSROUTE_DNS_HIJACK"),
  "sysroute_preset": $(json_str "$SYSROUTE_PRESET"),
  "sysroute_mtu": $(json_num "$SYSROUTE_MTU" 1500),
  "sysroute_udp_mode": $(json_str "$SYSROUTE_UDP_MODE"),
  "sysroute_persistent": $(json_bool "$SYSROUTE_PERSISTENT"),
  "sysroute_exclude": $(json_str "$SYSROUTE_EXCLUDE"),
  "sysroute_exclude_uids": $(json_str "$SYSROUTE_EXCLUDE_UIDS"),
  "sysroute_strict_route": $(json_bool "$SYSROUTE_STRICT_ROUTE"),
  "sysroute_auto_redirect": $(json_bool "$SYSROUTE_AUTO_REDIRECT"),
  "sysroute_stack_mode": $(json_str "$SYSROUTE_STACK_MODE"),
  "sysroute_congestion": $(json_str "$SYSROUTE_CONGESTION"),
  "sysroute_tcp_fastopen": $(json_bool "$SYSROUTE_TCP_FASTOPEN"),
  "sysroute_offload": $(json_bool "$SYSROUTE_OFFLOAD"),
  "sysroute_io_backend": $(json_str "$SYSROUTE_IO_BACKEND"),
  "sysroute_log_level": $(json_str "$SYSROUTE_LOG_LEVEL"),
  "sysroute_egress": $(json_str "$(tun_egress_addr)"),
  "sysroute_egress_kind": $(json_str "$(tun_egress_kind)")
}
EOF
}

cmd_zeptun_logs() {
  local lines="${1:-100}"
  [[ "$lines" =~ ^[0-9]+$ ]] || lines=100
  (( lines < 1 )) && lines=1
  (( lines > 1000 )) && lines=1000
  rotate_file_if_needed "$ZEPTUN_LOG_FILE"
  if [[ -f "$ZEPTUN_LOG_FILE" ]]; then
    tail -n "$lines" "$ZEPTUN_LOG_FILE"
  else
    echo "No zeptun log entries yet."
  fi
}

cmd_zeptun_clear_logs() {
  [[ -f "$ZEPTUN_LOG_FILE" ]] && truncate -s 0 "$ZEPTUN_LOG_FILE"
  echo "Zeptun logs cleared."
}
