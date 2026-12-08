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

  local quoted_args=() arg
  for arg in "${ARGS[@]}"; do
    quoted_args+=("$(printf '%q' "$arg")")
  done
  echo "${env_str}${bin} ${quoted_args[*]}"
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

  local pt_lyrebird="not found" pt_psiphon="not found"
  [[ -x "$BIN_DIR/pt/lyrebird" ]] && pt_lyrebird="ok ($BIN_DIR/pt/lyrebird)"
  [[ -x "$BIN_DIR/pt/psiphon-tunnel-core" ]] && pt_psiphon="ok ($BIN_DIR/pt/psiphon-tunnel-core)"

  local socks_listen="free"
  if command -v ss &>/dev/null && ss -tln 2>/dev/null | grep -q ":${SOCKS_PORT}[[:space:]]"; then
    socks_listen="bound"
  fi

  local tun_dev="absent"
  if command -v ip &>/dev/null && ip link show dev "$ZEPTUN_TUN" &>/dev/null; then
    tun_dev="active"
  fi

  local eg_kind eg_addr
  eg_kind=$(tun_egress_kind)
  eg_addr=$(tun_egress_addr)

  local egress_loop_warning=""
  if [[ "$SYSROUTE_ENABLED" == "1" && "$eg_kind" != "warp" ]]; then
    egress_loop_warning="Notice: $eg_kind transports only support TCP. Pluggable transport helpers (lyrebird/psiphon) do not inherit SO_MARK 0xff across exec. Fake-IP DNS and helper UID exclusion are recommended."
  fi

  local probe_res="not checked"
  if [[ "$arun" == "yes" ]]; then
    if probe_egress "$eg_addr" "$eg_kind"; then
      probe_res="success"
    else
      probe_res="failed"
    fi
  fi

  if [[ "$format" == "--json" || "$format" == "json" ]]; then
    cat <<EOF
{
  "aether": {
    "binary": $(json_str "$abin"),
    "version": $(json_str "$aver"),
    "pinned_version": $(json_str "$AETHER_CORE_VERSION"),
    "cap_net_admin": $( [[ "$acap" == "yes" ]] && echo true || echo false ),
    "running": $( [[ "$arun" == "yes" ]] && echo true || echo false ),
    "pid": $(json_str "$apid"),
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
    "tun_device": $(json_str "$tun_dev")
  },
  "helpers": {
    "lyrebird": $(json_str "$pt_lyrebird"),
    "psiphon_tunnel_core": $(json_str "$pt_psiphon")
  },
  "routing": {
    "protocol": $(json_str "$PROTOCOL"),
    "egress_kind": $(json_str "$eg_kind"),
    "egress_addr": $(json_str "$eg_addr"),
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
  echo "  Running:       $arun (PID: ${apid:-none})"
  echo "  SOCKS5 Port:   ${SOCKS_PORT} ($socks_listen)"
  echo ""
  echo "Zeptun Engine:"
  echo "  Binary:        ${zbin:-Not found}"
  echo "  Version:       ${zver:-N/A} (Pinned: ${ZEPTUN_VERSION})"
  echo "  CAP_NET_ADMIN: $zcap"
  echo "  State:         $zstate (Running: $zrun, Device: $tun_dev)"
  echo ""
  echo "Pluggable Transport Helpers:"
  echo "  Lyrebird:      $pt_lyrebird"
  echo "  Psiphon Core:  $pt_psiphon"
  echo ""
  echo "Routing & Egress:"
  echo "  Protocol:      $PROTOCOL"
  echo "  Egress Type:   $eg_kind ($eg_addr)"
  echo "  Egress Probe:  $probe_res"
  if [[ -n "$egress_loop_warning" ]]; then
    echo ""
    echo "[!] WARNING: $egress_loop_warning"
  fi
  echo "============================"
}
