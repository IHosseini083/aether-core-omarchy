# Diagnostics (doctor) and CLI command preview.

cmd_command() {
  local bin
  bin=$(detect_aether_bin 2>/dev/null || echo "aether")
  mapfile -t ARGS < <(build_args "$bin")

  local env_str=""
  [[ -n "$TOR_COUNTRY" ]] && env_str+="AETHER_TOR_COUNTRY=$(printf '%q' "$TOR_COUNTRY") "
  [[ -n "$ACCESS_TOKEN" ]] && env_str+="AETHER_ACCESS_TOKEN='[REDACTED]' "
  [[ -n "$ACCESS_ID" ]] && env_str+="AETHER_ACCESS_CLIENT_ID='[REDACTED]' "
  [[ -n "$ACCESS_SECRET" ]] && env_str+="AETHER_ACCESS_CLIENT_SECRET='[REDACTED]' "
  [[ -n "$ACCESS_EMAIL" ]] && env_str+="AETHER_ACCESS_EMAIL=$(printf '%q' "$ACCESS_EMAIL") "
  if [[ "$TLS_VERIFY" == "0" ]]; then
    env_str+="AETHER_TLS_VERIFY=0 "
  elif [[ "$TLS_VERIFY" == "1" ]]; then
    env_str+="AETHER_TLS_VERIFY=1 "
  fi

  local quoted_args=() arg redact_url_next=0
  for arg in "${ARGS[@]}"; do
    if (( redact_url_next == 1 )); then
      arg="$(redact_url_creds "$arg")"
      redact_url_next=0
    elif [[ "$arg" == "--upstream" || "$arg" == "--handshake-via" ]]; then
      redact_url_next=1
    fi
    quoted_args+=("$(printf '%q' "$arg")")
  done
  echo "${env_str}${bin} ${quoted_args[*]}"
}

find_psiphon_helper() {
  local abin="${1:-}"
  if [[ -n "${PSIPHON_BIN:-}" && -x "$PSIPHON_BIN" ]]; then
    echo "$PSIPHON_BIN"
    return 0
  fi
  if [[ -n "$abin" ]]; then
    local exe_dir
    exe_dir="$(dirname -- "$abin")"
    if [[ -x "$exe_dir/pt/psiphon-tunnel-core" ]]; then
      echo "$exe_dir/pt/psiphon-tunnel-core"
      return 0
    fi
    if [[ -x "$exe_dir/psiphon-tunnel-core" ]]; then
      echo "$exe_dir/psiphon-tunnel-core"
      return 0
    fi
  fi
  local on_path
  on_path=$(command -v psiphon-tunnel-core 2>/dev/null || true)
  if [[ -n "$on_path" && -x "$on_path" ]]; then
    echo "$on_path"
    return 0
  fi
  return 1
}

find_lyrebird_helper() {
  local abin="${1:-}"
  if [[ -n "$abin" ]]; then
    local exe_dir
    exe_dir="$(dirname -- "$abin")"
    if [[ -x "$exe_dir/pt/lyrebird" ]]; then
      echo "$exe_dir/pt/lyrebird"
      return 0
    fi
  fi
  [[ -x "$BIN_DIR/pt/lyrebird" ]] && { echo "$BIN_DIR/pt/lyrebird"; return 0; }
  local on_path
  on_path=$(command -v lyrebird 2>/dev/null || true)
  [[ -n "$on_path" && -x "$on_path" ]] && { echo "$on_path"; return 0; }
  return 1
}

cmd_doctor() {
  local format="${1:-text}"
  local abin="" aver="" acap="no" arun="no" apid=""
  abin=$(detect_aether_bin 2>/dev/null || true)
  if [[ -n "$abin" && -x "$abin" ]]; then
    aver=$(get_binary_version "$abin")
    has_cap_net_admin "$abin" && acap="yes"
  fi
  if is_running; then
    arun="yes"
    apid=$(get_running_pid || true)
  fi

  zeptun_state_read
  local zbin="" zver="" zcap="no" zrun="no" zpid="" zstate="$Z_STATE"
  zbin=$(zeptun_discover_bin 2>/dev/null || true)
  if [[ -n "$zbin" && -x "$zbin" ]]; then
    zver=$(get_zeptun_version "$zbin")
    has_cap_net_admin "$zbin" && zcap="yes"
  fi
  if [[ "$Z_STATE" == "RUNNING" ]]; then
    zrun="yes"
    zpid=$(zeptun_get_pid || true)
  fi

  local pt_lyrebird="not found" pt_psiphon="not found" found_pt=""
  if found_pt=$(find_lyrebird_helper "$abin" 2>/dev/null); then
    pt_lyrebird="ok ($found_pt)"
  fi
  if found_pt=$(find_psiphon_helper "$abin" 2>/dev/null); then
    pt_psiphon="ok ($found_pt)"
  fi

  core_state_read
  analyze_core_session "$PROTOCOL" "$NO_DATA_CHECK" "${C_LAUNCH_LINE:-0}"
  local doc_conn_state="disconnected"
  if [[ "$arun" == "yes" ]]; then
    if [[ "$LOG_TUNNEL_UP" == "true" ]]; then
      doc_conn_state="established"
    else
      doc_conn_state="$LOG_PHASE"
    fi
  elif [[ "$C_INTENT" == "running" || "$C_INTENT" == "failed" ]]; then
    doc_conn_state="failed"
  fi

  local socks_listen="free"
  if command -v ss &>/dev/null && ss -tln 2>/dev/null | grep -q ":${SOCKS_PORT}[[:space:]]"; then
    socks_listen="bound"
  fi

  local tun_dev="absent"
  if command -v ip &>/dev/null && ip link show dev "$ZEPTUN_TUN" &>/dev/null; then
    tun_dev="active"
  fi

  local eg_kind eg_addr in_cgroup="no" cgroup_iso="no" nft_avail="no" zt_enrolled="no"
  eg_kind=$(tun_egress_kind)
  eg_addr=$(tun_egress_addr)
  command -v nft &>/dev/null && nft_avail="yes"
  if [[ -n "$TEAM" ]] && is_team_enrolled "$TEAM"; then
    zt_enrolled="yes"
  fi
  if [[ -n "$apid" ]] && aether_cgroup_slice_info "$apid" >/dev/null 2>&1; then
    in_cgroup="yes"
    zeptun_cgroup_mark_is_active "$apid" && cgroup_iso="yes"
  fi

  local egress_loop_warning=""
  if [[ "$SYSROUTE_ENABLED" == "1" ]] && protocol_uses_helpers; then
    if [[ "$cgroup_iso" == "yes" ]]; then
      if [[ "$eg_kind" != "warp" ]]; then
        egress_loop_warning="Cgroup v2 loopback isolation active ($AETHER_CGROUP_SLICE). $eg_kind egress carries TCP only (Fake-IP DNS enabled)."
      fi
    else
      egress_loop_warning="Notice: $PROTOCOL helper processes do not inherit SO_MARK 0xff. Restart system routing with nftables available to enable cgroup v2 loopback isolation."
    fi
  fi

  local probe_res="not checked"
  if [[ "$arun" == "yes" ]]; then
    if probe_egress "$eg_addr" "$eg_kind"; then
      probe_res="success"
      doc_conn_state="connected"
    else
      probe_res="failed"
      [[ "$doc_conn_state" == "established" ]] && doc_conn_state="degraded"
    fi
  fi

  local bind_addr
  bind_addr=$(format_socket_addr "${BIND_HOST:-127.0.0.1}" "${SOCKS_PORT:-1819}")

  if [[ "$format" == "--json" || "$format" == "json" ]]; then
    cat <<EOF
{
  "aether": {
    "binary": $(json_str "$abin"),
    "version": $(json_str "$aver"),
    "pinned_version": $(json_str "$AETHER_CORE_VERSION"),
    "cap_net_admin": $( [[ "$acap" == "yes" ]] && echo true || echo false ),
    "running": $( [[ "$arun" == "yes" ]] && echo true || echo false ),
    "connection_state": $(json_str "$doc_conn_state"),
    "tunnel_established": $( [[ "$LOG_TUNNEL_UP" == "true" || "$probe_res" == "success" ]] && echo true || echo false ),
    "connectivity_verified": $( [[ "$probe_res" == "success" ]] && echo true || echo false ),
    "active_peer": $(json_str "$LOG_PEER"),
    "pid": $(json_str "$apid"),
    "in_cgroup": $( [[ "$in_cgroup" == "yes" ]] && echo true || echo false ),
    "bind_addr": $(json_str "$bind_addr"),
    "socks_port": $(json_num "$SOCKS_PORT" 1819),
    "socks_port_status": $(json_str "$socks_listen")
  },
  "zeptun": {
    "binary": $(json_str "$zbin"),
    "version": $(json_str "$zver"),
    "pinned_version": $(json_str "$ZEPTUN_VERSION"),
    "cap_net_admin": $( [[ "$zcap" == "yes" ]] && echo true || echo false ),
    "running": $( [[ "$zrun" == "yes" ]] && echo true || echo false ),
    "state": $(json_str "$zstate"),
    "pid": $(json_str "$zpid"),
    "tun_device": $(json_str "$tun_dev"),
    "cgroup_isolation": $( [[ "$cgroup_iso" == "yes" ]] && echo true || echo false ),
    "nft_available": $( [[ "$nft_avail" == "yes" ]] && echo true || echo false )
  },
  "helpers": {
    "lyrebird": $(json_str "$pt_lyrebird"),
    "psiphon_tunnel_core": $(json_str "$pt_psiphon")
  },
  "routing": {
    "protocol": $(json_str "$PROTOCOL"),
    "egress_kind": $(json_str "$eg_kind"),
    "egress_addr": $(json_str "$eg_addr"),
    "team": $(json_str "$TEAM"),
    "team_enrolled": $( [[ "$zt_enrolled" == "yes" ]] && echo true || echo false ),
    "warning": $(json_str "$egress_loop_warning"),
    "probe": $(json_str "$probe_res")
  }
}
EOF
    return 0
  fi

  echo "=== Aether System Doctor ==="
  echo "Aether Core:"
  echo "  Binary:        ${abin:-Not found}"
  echo "  Version:       ${aver:-N/A} (Pinned: ${AETHER_CORE_VERSION})"
  echo "  CAP_NET_ADMIN: $acap"
  echo "  Running:       $arun (PID: ${apid:-none}, Cgroup: $in_cgroup)"
  echo "  SOCKS5 Port:   ${SOCKS_PORT} ($socks_listen)"
  echo ""
  echo "Zeptun Engine:"
  echo "  Binary:        ${zbin:-Not found}"
  echo "  Version:       ${zver:-N/A} (Pinned: ${ZEPTUN_VERSION})"
  echo "  CAP_NET_ADMIN: $zcap"
  echo "  State:         $zstate (Running: $zrun, Device: $tun_dev)"
  echo "  Cgroup Guard:  $cgroup_iso (nftables: $nft_avail)"
  echo ""
  echo "Pluggable Transport Helpers:"
  echo "  Lyrebird:      $pt_lyrebird"
  echo "  Psiphon Core:  $pt_psiphon"
  echo ""
  echo "Routing & Egress:"
  echo "  Protocol:      $PROTOCOL"
  echo "  Egress Type:   $eg_kind ($eg_addr)"
  if [[ -n "$TEAM" ]]; then
    echo "  Zero Trust:    $TEAM (enrolled: $zt_enrolled)"
  fi
  echo "  Egress Probe:  $probe_res"
  if [[ -n "$egress_loop_warning" ]]; then
    echo ""
    echo "[!] WARNING: $egress_loop_warning"
  fi
  echo "============================"
}
