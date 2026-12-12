# Declarative configuration registry and persistence for aether-ctl.
# Single source of truth for defaults, loading, saving, validation, get/set,
# reset, presets, and export/import.

# Spec format: "key|VAR_NAME|CFG_SUFFIX|type|default|constraint|scope"
#   type:       bool | int | opt_int | enum | string | secret
#   constraint: int -> "min..max", enum -> "a|b|c" (comma-separated: "a,b,c"),
#               empty -> no extra constraint
#   scope:      core | zeptun | egress | sysroute_master | none
readonly -a CONFIG_SPECS=(
  # Core & Engine
  "bin|CUSTOM_BIN|BIN|string||aether_bin|core"
  "protocol|PROTOCOL|PROTOCOL|enum|masque|masque,wg,gool,gool-classic,mim,tor,tor-reverse,tor-only,psiphon,psiphon-reverse,psiphon-only|egress"
  "scan|SCAN|SCAN|enum|balanced|balanced,turbo,verified,thorough,ironclad|core"
  "noize|NOIZE|NOIZE|enum|firewall|firewall,balanced,light,gfw,aggressive,off|core"
  "ip|IP_MODE|IP|enum|v4|v4,v6,dual|core"
  "h2|H2|H2|bool|0||core"
  "handshake_via|HANDSHAKE_VIA|HANDSHAKE_VIA|string||handshake_via_spec|core"
  "nat64|NAT64|NAT64|string|auto|nat64_spec|core"
  "opener|OPENER|OPENER|enum|auto|auto,stun,quic-v2,off|core"
  "quick_reconnect|QUICK_RECONNECT|QUICK_RECONNECT|bool|1||core"
  "mark|MARK|MARK|bool|0||core"
  "no_quic_v2|NO_QUIC_V2|NO_QUIC_V2|bool|0||core"
  "no_data_check|NO_DATA_CHECK|NO_DATA_CHECK|bool|0||core"
  "no_profile_retry|NO_PROFILE_RETRY|NO_PROFILE_RETRY|bool|0||core"
  "keepalive|KEEPALIVE|KEEPALIVE|int|5|0..86400|core"
  "validate_secs|VALIDATE_SECS|VALIDATE_SECS|opt_int|||core"
  "startup_secs|STARTUP_SECS|STARTUP_SECS|opt_int|||core"
  "reconnect_secs|RECONNECT_SECS|RECONNECT_SECS|opt_int|||core"
  "perf|PERF|PERF|enum||,low,medium,high|core"
  "log_level|LOG_LEVEL|LOG_LEVEL|enum|info|error,warn,info,debug,trace|core"
  "stats|STATS|STATS|bool|1||core"
  "stats_secs|STATS_SECS|STATS_SECS|opt_int|||core"
  "extra_args|EXTRA_ARGS|EXTRA_ARGS|string||safe_args|core"

  # Network & Ports
  "bind_host|BIND_HOST|BIND_HOST|string|127.0.0.1|bind_host_spec|egress"
  "socks_port|SOCKS_PORT|SOCKS_PORT|int|1819|1024..65535|egress"
  "http_proxy_port|HTTP_PROXY_PORT|HTTP_PROXY_PORT|int|0|0..65535|core"
  "dns|DNS|DNS|string|||core"
  "upstream|UPSTREAM|UPSTREAM|string||upstream_url|core"
  "routes_file|ROUTES_FILE|ROUTES_FILE|string|||core"
  "route_direct|ROUTE_DIRECT|ROUTE_DIRECT|string|||core"
  "route_block|ROUTE_BLOCK|ROUTE_BLOCK|string|||core"
  "peer|PEER|PEER|string|||core"
  "wg_peer|WG_PEER|WG_PEER|string|||core"
  "gool_peer|GOOL_PEER|GOOL_PEER|string|||core"
  "h2_peer|H2_PEER|H2_PEER|string|||core"
  "wiw_outer|WIW_OUTER|WIW_OUTER|string|||core"
  "wiw_inner|WIW_INNER|WIW_INNER|string|||core"
  "mim_outer|MIM_OUTER|MIM_OUTER|string|||core"
  "mim_inner|MIM_INNER|MIM_INNER|string|||core"
  "exit_loc|EXIT_LOC|EXIT_LOC|string|||core"
  "exit_loc_secs|EXIT_LOC_SECS|EXIT_LOC_SECS|opt_int|||core"

  # TLS 1.3 & Fingerprint Evasion
  "fragment|FRAGMENT|FRAGMENT|bool|0||core"
  "fragment_size|FRAGMENT_SIZE|FRAGMENT_SIZE|string|8-16||core"
  "fragment_delay|FRAGMENT_DELAY|FRAGMENT_DELAY|string|2-10||core"
  "ech|ECH|ECH|string|off|ech_spec|core"
  "ech_dns|ECH_DNS|ECH_DNS|string|||core"
  "ech_domain|ECH_DOMAIN|ECH_DOMAIN|string|||core"
  "tls_verify|TLS_VERIFY|TLS_VERIFY|enum|auto|auto,1,0|core"
  "insecure|INSECURE|INSECURE|bool|0||core"
  "tls_groups|TLS_GROUPS|TLS_GROUPS|string|||core"
  "tls_ciphers|TLS_CIPHERS|TLS_CIPHERS|string|||core"
  "tls13_ciphers|TLS13_CIPHERS|TLS13_CIPHERS|string|||core"
  "tls_key_shares|TLS_KEY_SHARES|TLS_KEY_SHARES|string|||core"
  "tls_sigalgs|TLS_SIGALGS|TLS_SIGALGS|string|||core"
  "enable_grease_sigalgs|ENABLE_GREASE_SIGALGS|ENABLE_GREASE_SIGALGS|bool|0||core"
  "tls_cert_compression|TLS_CERT_COMPRESSION|TLS_CERT_COMPRESSION|string|||core"
  "tls_alps|TLS_ALPS|TLS_ALPS|enum||,new,old|core"
  "tls_trust_anchors|TLS_TRUST_ANCHORS|TLS_TRUST_ANCHORS|string|||core"
  "tls_server_padding|TLS_SERVER_PADDING|TLS_SERVER_PADDING|opt_int||0..65535|core"
  "enable_ech_grease|ENABLE_ECH_GREASE|ENABLE_ECH_GREASE|bool|0||core"
  "disable_ocsp_stapling|DISABLE_OCSP_STAPLING|DISABLE_OCSP_STAPLING|bool|0||core"
  "disable_sct|DISABLE_SCT|DISABLE_SCT|bool|0||core"
  "disable_session_ticket|DISABLE_SESSION_TICKET|DISABLE_SESSION_TICKET|bool|0||core"
  "disable_extension_permutation|DISABLE_EXTENSION_PERMUTATION|DISABLE_EXTENSION_PERMUTATION|bool|0||core"
  "disable_grease|DISABLE_GREASE|DISABLE_GREASE|bool|0||core"
  "api_address|API_ADDRESS|API_ADDRESS|string|||core"
  "api_host|API_HOST|API_HOST|string|||core"
  "api_sni|API_SNI|API_SNI|string|||core"
  "masque_sni|MASQUE_SNI|MASQUE_SNI|string||masque_sni_spec|core"

  # Circumvention (Tor & Psiphon)
  "tor_bind|TOR_BIND|TOR_BIND|string||socket_addr|egress"
  "tor_http|TOR_HTTP|TOR_HTTP|string||socket_addr|core"
  "tor_dir|TOR_DIR|TOR_DIR|string|||core"
  "tor_bridges|TOR_BRIDGES|TOR_BRIDGES|enum||,on,off|core"
  "tor_bridge|TOR_BRIDGE|TOR_BRIDGE|string|||core"
  "tor_bridge_file|TOR_BRIDGE_FILE|TOR_BRIDGE_FILE|string|||core"
  "tor_relays|TOR_RELAYS|TOR_RELAYS|string|auto|tor_relays_spec|core"
  "tor_relay_ports|TOR_RELAY_PORTS|TOR_RELAY_PORTS|enum|web|,web,any|core"
  "tor_pt|TOR_PT|TOR_PT|string|||core"
  "tor_pt_dir|TOR_PT_DIR|TOR_PT_DIR|string|||core"
  "tor_country|TOR_COUNTRY|TOR_COUNTRY|string|||core"
  "psiphon_mode|PSIPHON_MODE|PSIPHON_MODE|enum|auto|auto,cdn,direct|core"
  "psiphon_region|PSIPHON_REGION|PSIPHON_REGION|string|||core"
  "psiphon_bind|PSIPHON_BIND|PSIPHON_BIND|string||socket_addr|egress"
  "psiphon_http|PSIPHON_HTTP|PSIPHON_HTTP|string||socket_addr|core"
  "psiphon_config|PSIPHON_CONFIG|PSIPHON_CONFIG|string|||core"
  "psiphon_cdn_ips|PSIPHON_CDN_IPS|PSIPHON_CDN_IPS|string|||core"
  "psiphon_cdn_sni|PSIPHON_CDN_SNI|PSIPHON_CDN_SNI|string|||core"
  "psiphon_cdn_sets|PSIPHON_CDN_SETS|PSIPHON_CDN_SETS|string|||core"
  "psiphon_server_entries|PSIPHON_SERVER_ENTRIES|PSIPHON_SERVER_ENTRIES|string|||core"
  "psiphon_dir|PSIPHON_DIR|PSIPHON_DIR|string|||core"
  "psiphon_bin|PSIPHON_BIN|PSIPHON_BIN|string|||core"

  # Zero Trust
  "team|TEAM|TEAM|string||team_name|core"
  "gateway|GATEWAY|GATEWAY|bool|0||core"
  "access_id|ACCESS_ID|ACCESS_ID|string|||core"
  "access_secret|ACCESS_SECRET|ACCESS_SECRET|secret|||core"
  "access_token|ACCESS_TOKEN|ACCESS_TOKEN|secret|||core"
  "access_email|ACCESS_EMAIL|ACCESS_EMAIL|string|||core"

  # System Routing (Zeptun TUN)
  "sysroute_enabled|SYSROUTE_ENABLED|SYSROUTE_ENABLED|bool|0||sysroute_master"
  "sysroute_ipv6|SYSROUTE_IPV6|SYSROUTE_IPV6|bool|0||zeptun"
  "sysroute_dns_mode|SYSROUTE_DNS_MODE|SYSROUTE_DNS_MODE|enum|systemd_resolved|systemd_resolved,hijack,off|zeptun"
  "sysroute_dns_servers|SYSROUTE_DNS_SERVERS|SYSROUTE_DNS_SERVERS|string|1.1.1.1, 8.8.8.8||zeptun"
  "sysroute_fake_ip|SYSROUTE_FAKE_IP|SYSROUTE_FAKE_IP|bool|0||zeptun"
  "sysroute_dns_hijack|SYSROUTE_DNS_HIJACK|SYSROUTE_DNS_HIJACK|bool|1||zeptun"
  "sysroute_preset|SYSROUTE_PRESET|SYSROUTE_PRESET|enum|desktop|desktop,mobile,server|zeptun"
  "sysroute_mtu|SYSROUTE_MTU|SYSROUTE_MTU|int|1500|576..65535|zeptun"
  "sysroute_udp_mode|SYSROUTE_UDP_MODE|SYSROUTE_UDP_MODE|enum|udp|udp,tcp,off|zeptun"
  "sysroute_persistent|SYSROUTE_PERSISTENT|SYSROUTE_PERSISTENT|bool|0||zeptun"
  "sysroute_exclude|SYSROUTE_EXCLUDE|SYSROUTE_EXCLUDE|string|||zeptun"
  "sysroute_exclude_uids|SYSROUTE_EXCLUDE_UIDS|SYSROUTE_EXCLUDE_UIDS|string|||zeptun"
  "sysroute_strict_route|SYSROUTE_STRICT_ROUTE|SYSROUTE_STRICT_ROUTE|bool|1||zeptun"
  "sysroute_auto_redirect|SYSROUTE_AUTO_REDIRECT|SYSROUTE_AUTO_REDIRECT|bool|0||zeptun"
  "sysroute_stack_mode|SYSROUTE_STACK_MODE|SYSROUTE_STACK_MODE|enum|userspace|userspace,hybrid,system|zeptun"
  "sysroute_congestion|SYSROUTE_CONGESTION|SYSROUTE_CONGESTION|enum|cubic|cubic,newreno|zeptun"
  "sysroute_tcp_fastopen|SYSROUTE_TCP_FASTOPEN|SYSROUTE_TCP_FASTOPEN|bool|0||zeptun"
  "sysroute_offload|SYSROUTE_OFFLOAD|SYSROUTE_OFFLOAD|bool|1||zeptun"
  "sysroute_io_backend|SYSROUTE_IO_BACKEND|SYSROUTE_IO_BACKEND|enum|auto|auto,io_uring,epoll|zeptun"
  "sysroute_log_level|SYSROUTE_LOG_LEVEL|SYSROUTE_LOG_LEVEL|enum|warn|err,warn,info,debug|zeptun"
  "zeptun_bin|ZEPTUN_BIN|ZEPTUN_BIN|string||zeptun_bin|zeptun"
)

# Resolve legacy key aliases to their canonical config key.
canonical_config_key() {
  case "$1" in
    api_fragment)   echo "fragment" ;;
    enroll_address) echo "api_address" ;;
    sysroute_bin)   echo "zeptun_bin" ;;
    ip_mode)        echo "ip" ;;
    mark_enabled)   echo "mark" ;;
    stats_enabled)  echo "stats" ;;
    *)              echo "$1" ;;
  esac
}

# Look up spec row for a key (or alias); sets SPEC_KEY, SPEC_VAR, SPEC_CFG,
# SPEC_TYPE, SPEC_DEF, SPEC_CONSTR, SPEC_SCOPE.
lookup_config_spec() {
  local want
  want=$(canonical_config_key "$1")
  local row k v c t d r s
  for row in "${CONFIG_SPECS[@]}"; do
    IFS='|' read -r k v c t d r s <<< "$row"
    if [[ "$k" == "$want" ]]; then
      SPEC_KEY="$k"
      SPEC_VAR="$v"
      SPEC_CFG="$c"
      SPEC_TYPE="$t"
      SPEC_DEF="$d"
      SPEC_CONSTR="$r"
      SPEC_SCOPE="$s"
      return 0
    fi
  done
  return 1
}

# Validate and normalize a value according to the currently loaded SPEC_* fields.
# Prints the normalized value on stdout, or returns 1 with an error on stderr.
normalize_config_value() {
  local key="$SPEC_KEY" type="$SPEC_TYPE" constr="$SPEC_CONSTR" val="$1"

  case "$type" in
    bool)
      case "$val" in
        1|true|yes|on|0xff)  printf '1'; return 0 ;;
        0|false|no|off|"")   printf '0'; return 0 ;;
        *)
          echo "Error: $key must be a boolean (0/1, true/false)." >&2
          return 1
          ;;
      esac
      ;;
    int)
      if [[ ! "$val" =~ ^[0-9]+$ ]]; then
        echo "Error: $key must be a non-negative integer." >&2
        return 1
      fi
      if [[ "$constr" == *..* ]]; then
        local min="${constr%%..*}" max="${constr##*..}"
        if (( val < min || val > max )); then
          echo "Error: $key must be an integer between $min and $max." >&2
          return 1
        fi
      fi
      printf '%s' "$val"
      return 0
      ;;
    opt_int)
      if [[ -n "$val" ]]; then
        if [[ ! "$val" =~ ^[0-9]+$ ]]; then
          echo "Error: $key must be an integer or empty." >&2
          return 1
        fi
        if [[ "$constr" == *..* ]]; then
          local min="${constr%%..*}" max="${constr##*..}"
          if (( val < min || val > max )); then
            echo "Error: $key must be between $min and $max." >&2
            return 1
          fi
        fi
      fi
      printf '%s' "$val"
      return 0
      ;;
    enum)
      # Aether v2.5.0: --protocol warp / wireguard now selects WireGuard.
      if [[ "$key" == "protocol" ]]; then
        case "${val,,}" in
          warp|wireguard) val="wg" ;;
          wiw|warp-in-warp) val="gool" ;;
          masque-in-masque) val="mim" ;;
        esac
      fi
      if [[ "$key" == "opener" && ( -z "$val" || "${val,,}" == "none" ) ]]; then
        [[ "${val,,}" == "none" ]] && val="off" || val="auto"
      fi
      local allowed=",${constr},"
      if [[ "$allowed" == *",${val},"* ]]; then
        printf '%s' "$val"
        return 0
      fi
      echo "Error: $key must be one of: ${constr//,/, }." >&2
      return 1
      ;;
    string|secret)
      # Reject embedded NUL or carriage returns; allow newlines only for multi-bridge fields
      if [[ "$key" != "tor_bridge" && "$key" != "tor_pt" && "$val" == *$'\n'* ]]; then
        echo "Error: $key cannot contain newlines." >&2
        return 1
      fi
      case "$constr" in
        aether_bin)
          if [[ -n "$val" ]] && ! is_cluvex_aether "$val"; then
            echo "Error: '$val' is not a valid executable Aether binary." >&2
            return 1
          fi
          ;;
        zeptun_bin)
          if [[ -n "$val" ]] && ! is_zeptun_bin "$val"; then
            echo "Error: '$val' is not a valid zeptun binary." >&2
            return 1
          fi
          ;;
        upstream_url)
          if [[ -n "$val" ]]; then
            if [[ ! "$val" =~ ^(socks5|socks5h|http)://.+:[0-9]+$ ]]; then
              echo "Error: upstream must be a valid URL with scheme (socks5://, socks5h://, http://), host, and non-zero port." >&2
              return 1
            fi
            local u_port="${val##*:}"
            if [[ ! "$u_port" =~ ^[0-9]+$ ]] || (( 10#$u_port < 1 || 10#$u_port > 65535 )); then
              echo "Error: upstream port must be between 1 and 65535." >&2
              return 1
            fi
          fi
          ;;
        handshake_via_spec)
          val="${val#"${val%%[![:space:]]*}"}"
          val="${val%"${val##*[![:space:]]}"}"
          if [[ -n "$val" ]]; then
            if [[ "$val" =~ ^[A-Za-z]{2}$ ]]; then
              val="${val^^}"
            elif [[ "$val" =~ ^(socks5|socks5h|http)://.+:[0-9]+$ ]]; then
              local hv_port="${val##*:}"
              if [[ ! "$hv_port" =~ ^[0-9]+$ ]] || (( 10#$hv_port < 1 || 10#$hv_port > 65535 )); then
                echo "Error: handshake_via proxy port must be between 1 and 65535." >&2
                return 1
              fi
            else
              echo "Error: handshake_via must be a two-letter country code (e.g. DE) or a socks5:// / http:// proxy URL." >&2
              return 1
            fi
          fi
          ;;
        nat64_spec)
          val="${val#"${val%%[![:space:]]*}"}"
          val="${val%"${val##*[![:space:]]}"}"
          if [[ -z "$val" || "${val,,}" == "auto" ]]; then
            val="auto"
          elif [[ "${val,,}" == "off" ]]; then
            val="off"
          else
            if [[ "$val" == ,* || "$val" == *, ]]; then
              echo "Error: nat64 contains an empty entry." >&2
              return 1
            fi
            local -a n64_parts=() n64_norm=()
            local item trimmed upper
            IFS=',' read -r -a n64_parts <<< "$val"
            for item in "${n64_parts[@]}"; do
              trimmed="${item#"${item%%[![:space:]]*}"}"
              trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
              if [[ -z "$trimmed" ]]; then
                echo "Error: nat64 contains an empty entry." >&2
                return 1
              fi
              if [[ "$trimmed" =~ ^[A-Za-z]{2}$ ]]; then
                upper="${trimmed^^}"
                case "$upper" in
                  NL|GB|FI|US) n64_norm+=("$upper") ;;
                  *)
                    echo "Error: Aether v2.5.0 has built-in NAT64 only in NL, GB, FI, US (got '$upper'); specify an IPv6 /96 prefix or use --handshake-via." >&2
                    return 1
                    ;;
                esac
              elif [[ "$trimmed" =~ ^\[?[0-9a-fA-F:]+\]?(/96)?$ && "$trimmed" == *:* ]]; then
                local addr="${trimmed%/96}"
                addr="${addr#\[}"
                addr="${addr%\]}"
                if ! is_valid_ip "$addr"; then
                  echo "Error: nat64 entry '$trimmed' is not a valid IPv6 /96 prefix." >&2
                  return 1
                fi
                n64_norm+=("${addr}/96")
              else
                echo "Error: nat64 must be 'auto', 'off', countries (NL, GB, FI, US), or IPv6 /96 prefixes." >&2
                return 1
              fi
            done
            val=$(IFS=','; echo "${n64_norm[*]}")
          fi
          ;;
        masque_sni_spec)
          val="${val#"${val%%[![:space:]]*}"}"
          val="${val%"${val##*[![:space:]]}"}"
          if [[ -z "$val" || "${val,,}" == "auto" ]]; then
            [[ "${val,,}" == "auto" ]] && val="auto"
          else
            if [[ "$val" == ,* || "$val" == *, ]]; then
              echo "Error: masque_sni contains an empty hostname." >&2
              return 1
            fi
            local -a sni_parts=() sni_norm=()
            local piece trimmed
            IFS=',' read -r -a sni_parts <<< "$val"
            for piece in "${sni_parts[@]}"; do
              trimmed="${piece#"${piece%%[![:space:]]*}"}"
              trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
              if [[ -z "$trimmed" ]]; then
                echo "Error: masque_sni contains an empty hostname." >&2
                return 1
              fi
              if [[ "${trimmed,,}" == "auto" ]]; then
                echo "Error: masque_sni cannot mix 'auto' with explicit hostnames; 'auto' stands alone." >&2
                return 1
              fi
              if [[ ! "$trimmed" =~ ^[A-Za-z0-9.-]+$ || "$trimmed" == .* || "$trimmed" == *. || "$trimmed" == *..* ]]; then
                echo "Error: masque_sni entry '$trimmed' is not a valid hostname." >&2
                return 1
              fi
              sni_norm+=("$trimmed")
            done
            val=$(IFS=','; echo "${sni_norm[*]}")
          fi
          ;;
        bind_host_spec)
          val="${val#"${val%%[![:space:]]*}"}"
          val="${val%"${val##*[![:space:]]}"}"
          [[ -z "$val" ]] && val="127.0.0.1"
          val="${val#\[}"
          val="${val%\]}"
          if ! is_valid_ip "$val"; then
            echo "Error: bind_host must be a valid IPv4 or IPv6 address (e.g. 127.0.0.1, 0.0.0.0, ::1)." >&2
            return 1
          fi
          ;;
        socket_addr)
          val="${val#"${val%%[![:space:]]*}"}"
          val="${val%"${val##*[![:space:]]}"}"
          if [[ -n "$val" ]] && ! is_valid_socket_addr "$val"; then
            echo "Error: $key must be a valid ip:port or [ipv6]:port address (e.g. 127.0.0.1:1820)." >&2
            return 1
          fi
          ;;
        ech_spec)
          if [[ -z "$val" || "$val" == "off" || "$val" == "auto" ]]; then
            [[ -z "$val" ]] && val="off"
          elif [[ ! "$val" =~ ^[A-Za-z0-9+/=_-]+$ ]]; then
            echo "Error: ech must be 'off', 'auto', or a base64 ECH config." >&2
            return 1
          fi
          ;;
        tor_relays_spec)
          if [[ -z "$val" || "$val" == "auto" || "$val" == "only" || "$val" == "off" ]]; then
            :
          elif [[ "$val" =~ ^[0-9]+$ ]] && (( val >= 1 && val <= 10000 )); then
            :
          else
            echo "Error: tor_relays must be auto, only, off, or a count (1-10000)." >&2
            return 1
          fi
          ;;
        safe_args)
          if [[ "$val" == *'$('* || "$val" == *'`'* || "$val" == *';'* || "$val" == *'|'* || "$val" == *'&'* ]]; then
            echo "Error: extra_args contains disallowed shell metacharacters." >&2
            return 1
          fi
          ;;
        team_name)
          if [[ -n "$val" ]]; then
            local norm_team
            if ! norm_team=$(normalize_team_name "$val"); then
              echo "Error: team must be a valid Cloudflare Zero Trust team name (letters, numbers, hyphens, underscores)." >&2
              return 1
            fi
            val="$norm_team"
          fi
          ;;
      esac
      printf '%s' "$val"
      return 0
      ;;
  esac
}

load_config() {
  # Clear any previous AETHER_CFG_* values before sourcing so resets work cleanly.
  local row k v c t d r s
  for row in "${CONFIG_SPECS[@]}"; do
    IFS='|' read -r k v c t d r s <<< "$row"
    unset "AETHER_CFG_${c}" 2>/dev/null || true
  done
  unset AETHER_CFG_ENROLL_ADDRESS AETHER_CFG_API_FRAGMENT 2>/dev/null || true

  if [[ -f "$CONFIG_FILE" ]]; then
    # shellcheck source=/dev/null
    source "$CONFIG_FILE"
  fi

  # Migrate legacy 1.x / 2.3 / 2.4 keys
  if [[ -n "${AETHER_CFG_ENROLL_ADDRESS:-}" && -z "${AETHER_CFG_API_ADDRESS:-}" ]]; then
    AETHER_CFG_API_ADDRESS="$AETHER_CFG_ENROLL_ADDRESS"
  fi
  if [[ "${AETHER_CFG_API_FRAGMENT:-0}" == "1" && "${AETHER_CFG_FRAGMENT:-0}" == "0" ]]; then
    AETHER_CFG_FRAGMENT="1"
  fi
  # Aether v2.5.0: --protocol warp now means WireGuard, not MASQUE.
  if [[ "${AETHER_CFG_PROTOCOL:-}" == "warp" || "${AETHER_CFG_PROTOCOL:-}" == "wireguard" ]]; then
    AETHER_CFG_PROTOCOL="wg"
  fi
  if [[ "${AETHER_CFG_OPENER:-}" == "none" ]]; then
    AETHER_CFG_OPENER="off"
  fi

  for row in "${CONFIG_SPECS[@]}"; do
    IFS='|' read -r k v c t d r s <<< "$row"
    local cfg_var="AETHER_CFG_${c}"
    local raw="${!cfg_var:-$d}"

    # Normalize corrupted values from legacy config files
    case "$t" in
      int)
        [[ "$raw" =~ ^[0-9]+$ ]] || raw="$d"
        ;;
      bool)
        case "$raw" in
          1|true|yes|on|0xff) raw="1" ;;
          *)                  raw="0" ;;
        esac
        ;;
    esac
    printf -v "$v" '%s' "$raw"
  done
}

save_config() {
  local tmp_file
  tmp_file=$(mktemp "$CONFIG_DIR/.config.env.XXXXXX")
  {
    local row k v c t d r s
    for row in "${CONFIG_SPECS[@]}"; do
      IFS='|' read -r k v c t d r s <<< "$row"
      printf 'AETHER_CFG_%s=%q\n' "$c" "${!v:-}"
    done
  } > "$tmp_file"
  chmod 600 "$tmp_file" 2>/dev/null || true
  mv -f "$tmp_file" "$CONFIG_FILE"

  # Invalidate discovery caches after config writes.
  rm -f "$RUN_DIR/cores.cache" "$RUN_DIR/zeptun.cache" 2>/dev/null || true
}

reset_key() {
  if ! lookup_config_spec "$1"; then
    echo "Unknown configuration key: $1" >&2
    return 1
  fi
  printf -v "$SPEC_VAR" '%s' "$SPEC_DEF"
}

cmd_get_config() {
  local key="${1:-}"
  if [[ -z "$key" ]]; then
    cmd_status
    return 0
  fi
  if ! lookup_config_spec "$key"; then
    echo "Unknown configuration key: $key" >&2
    return 1
  fi
  local cur="${!SPEC_VAR:-}"
  if [[ "$SPEC_TYPE" == "secret" ]]; then
    [[ -n "$cur" ]] && echo "[REDACTED]" || true
  else
    echo "$cur"
  fi
}

# Apply side effects after one or more config keys have been updated & saved.
# Arguments: restart_core (0|1), restart_zeptun (0|1), restart_egress (0|1),
#            sysroute_master_changed (""|"0"|"1"), summary_msg
apply_config_side_effects() {
  local need_core="$1" need_zeptun="$2" need_egress="$3" master_val="$4" summary="$5"

  if [[ "$master_val" == "0" ]]; then
    zeptun_state_read
    if [[ "$Z_STATE" == "RUNNING" || "$Z_STATE" == "STARTING" || "$Z_STATE" == "STOPPING" ]]; then
      zeptun_stop_engine
    fi
    echo "$summary"
    return 0
  fi

  if [[ "$master_val" == "1" ]]; then
    zeptun_state_read
    if [[ "$Z_STATE" != "RUNNING" && "$Z_STATE" != "STARTING" ]]; then
      zeptun_spawn_async_start
      echo "${summary}; starting system routing…"
      return 0
    fi
  fi

  if (( need_egress == 1 || need_core == 1 )); then
    local was_routing=0
    zeptun_state_read
    [[ "$Z_STATE" == "RUNNING" || "$Z_STATE" == "STARTING" ]] && was_routing=1

    if is_running; then
      cmd_restart_internal "$was_routing"
      if [[ "$SYSROUTE_ENABLED" == "1" && "$was_routing" == "1" ]] && is_running; then
        zeptun_spawn_async_start
        echo "${summary} (restarted tunnel & system routing)"
      else
        echo "${summary} (restarted tunnel)"
      fi
      return 0
    fi
  fi

  if (( need_zeptun == 1 )); then
    zeptun_state_read
    if [[ "$Z_STATE" == "RUNNING" ]]; then
      zeptun_stop_engine
      zeptun_spawn_async_start
      echo "${summary} (system routing restarted)"
      return 0
    fi
  fi

  echo "$summary"
}

# Validate cross-option combinations matching Aether Core v2.5.0 rules so
# incompatible configurations are rejected with actionable messages before
# saving or launching the Core.
validate_config_combination() {
  local bind_addr
  bind_addr=$(format_socket_addr "${BIND_HOST:-127.0.0.1}" "${SOCKS_PORT:-1819}")
  if ! is_valid_socket_addr "$bind_addr"; then
    echo "Error: invalid SOCKS5 bind address '${bind_addr}'." >&2
    return 1
  fi

  if [[ -n "${HANDSHAKE_VIA:-}" ]]; then
    if [[ "$H2" == "1" ]]; then
      echo "Error: handshake_via requires HTTP/3 (QUIC) and cannot be combined with MASQUE HTTP/2 (--h2). Disable HTTP/2 or clear handshake_via." >&2
      return 1
    fi
    case "$PROTOCOL" in
      masque|gool|mim|tor|psiphon) ;;
      *)
        echo "Error: handshake_via requires an HTTP/3 MASQUE outer hop (masque, gool, mim, tor, or psiphon), not '${PROTOCOL}'." >&2
        return 1
        ;;
    esac
    if [[ "$IP_MODE" == "v6" ]]; then
      echo "Error: handshake_via requires IPv4 gateways and cannot be used with IPv6-only mode (-6)." >&2
      return 1
    fi
    if [[ "$HANDSHAKE_VIA" == *"://"* && -n "${UPSTREAM:-}" ]]; then
      echo "Error: handshake_via with a proxy URL cannot be combined with an upstream proxy (--upstream)." >&2
      return 1
    fi
    if [[ -n "${PEER:-}" && "$PEER" == \[*\]* ]]; then
      echo "Error: handshake_via requires an IPv4 gateway; peer '${PEER}' is IPv6." >&2
      return 1
    fi
    if [[ -n "${MIM_OUTER:-}" && "$MIM_OUTER" == \[*\]* ]]; then
      echo "Error: handshake_via requires an IPv4 gateway; mim_outer '${MIM_OUTER}' is IPv6." >&2
      return 1
    fi
  fi

  return 0
}

cmd_set_config() {
  local key="${1:-}"
  local raw_val="${2:-}"
  [[ -n "$key" ]] || { echo "Key required" >&2; return 1; }

  if ! lookup_config_spec "$key"; then
    echo "Unknown config key: $key" >&2
    return 1
  fi

  local val prev_val="${!SPEC_VAR:-}"
  val=$(normalize_config_value "$raw_val") || return 1
  printf -v "$SPEC_VAR" '%s' "$val"

  if ! validate_config_combination; then
    printf -v "$SPEC_VAR" '%s' "$prev_val"
    return 1
  fi

  if [[ "$SPEC_KEY" == "zeptun_bin" ]]; then
    rm -f "$RUN_DIR/zeptun.cache" 2>/dev/null || true
  fi

  save_config

  local display_val="$val"
  if [[ "$SPEC_TYPE" == "secret" && -n "$val" ]]; then
    display_val="[REDACTED]"
  elif [[ "$SPEC_KEY" == "upstream" || "$SPEC_KEY" == "handshake_via" ]]; then
    display_val="$(redact_url_creds "$val")"
  fi

  local need_core=0 need_zeptun=0 need_egress=0 master_val=""
  case "$SPEC_SCOPE" in
    core)            need_core=1 ;;
    zeptun)          need_zeptun=1 ;;
    egress)          need_egress=1 ;;
    sysroute_master) master_val="$val" ;;
  esac

  apply_config_side_effects "$need_core" "$need_zeptun" "$need_egress" "$master_val" "Updated ${SPEC_KEY}=${display_val}"
}

# Atomically apply multiple key=value pairs with a single save and at most one restart.
cmd_set_many() {
  if (( $# == 0 )); then
    echo "Usage: aether-ctl set-many key=val [key2=val2 ...]" >&2
    return 1
  fi

  local need_core=0 need_zeptun=0 need_egress=0 master_val=""
  local updated_keys=()
  local pair key raw_val val

  # First pass: validate every pair before mutating anything.
  local -a validated_vars=() validated_vals=() prev_vals=()
  for pair in "$@"; do
    if [[ "$pair" != *=* ]]; then
      echo "Error: expected key=value pair, got '$pair'." >&2
      return 1
    fi
    key="${pair%%=*}"
    raw_val="${pair#*=}"
    if ! lookup_config_spec "$key"; then
      echo "Unknown config key: $key" >&2
      return 1
    fi
    val=$(normalize_config_value "$raw_val") || return 1
    validated_vars+=("$SPEC_VAR")
    validated_vals+=("$val")
    prev_vals+=("${!SPEC_VAR:-}")
    updated_keys+=("$SPEC_KEY")
    case "$SPEC_SCOPE" in
      core)            need_core=1 ;;
      zeptun)          need_zeptun=1 ;;
      egress)          need_egress=1 ;;
      sysroute_master) master_val="$val" ;;
    esac
  done

  # Second pass: stage values, run cross-option validation, rollback on error.
  local i
  for (( i = 0; i < ${#validated_vars[@]}; i++ )); do
    printf -v "${validated_vars[$i]}" '%s' "${validated_vals[$i]}"
  done
  if ! validate_config_combination; then
    for (( i = 0; i < ${#validated_vars[@]}; i++ )); do
      printf -v "${validated_vars[$i]}" '%s' "${prev_vals[$i]}"
    done
    return 1
  fi
  save_config

  local joined
  joined=$(IFS=', '; echo "${updated_keys[*]}")
  apply_config_side_effects "$need_core" "$need_zeptun" "$need_egress" "$master_val" "Updated ${joined}"
}

cmd_set_protocol() {
  local proto="${1:-masque}"
  local h2="${2:-0}"
  # If switching to a mode incompatible with handshake_via, clear handshake_via
  # only when explicitly incompatible? No — never silently discard settings;
  # let validate_config_combination fail with a clear explanation unless H2/proto matches!
  cmd_set_many "protocol=${proto}" "h2=${h2}"
}

cmd_reset_config() {
  local target="${1:-all}"
  if [[ "$target" == "all" || -z "$target" ]]; then
    local keep_bin="$CUSTOM_BIN" keep_zbin="$ZEPTUN_BIN"
    rm -f "$CONFIG_FILE"
    load_config
    CUSTOM_BIN="$keep_bin"
    ZEPTUN_BIN="$keep_zbin"
    save_config
    if is_running; then
      cmd_restart >/dev/null
    fi
    echo "All configuration options reset to defaults (binary paths preserved)."
  else
    reset_key "$target" || return 1
    save_config
    local need_core=0 need_zeptun=0 need_egress=0 master_val=""
    case "$SPEC_SCOPE" in
      core)            need_core=1 ;;
      zeptun)          need_zeptun=1 ;;
      egress)          need_egress=1 ;;
      sysroute_master) master_val="$SPEC_DEF" ;;
    esac
    apply_config_side_effects "$need_core" "$need_zeptun" "$need_egress" "$master_val" "Reset '${SPEC_KEY}' to default"
  fi
}

cmd_apply_preset() {
  local p="${1:-default}"
  case "$p" in
    default)
      cmd_set_many \
        "protocol=masque" "h2=0" "handshake_via=" "opener=auto" "nat64=auto" \
        "scan=balanced" "noize=firewall" \
        "fragment=0" "fragment_size=8-16" "fragment_delay=2-10" \
        "ech=off" "ip=v4" "insecure=0" >/dev/null
      ;;
    stealth)
      cmd_set_many \
        "protocol=masque" "h2=1" "handshake_via=" "scan=balanced" "noize=firewall" \
        "fragment=1" "fragment_size=8-16" "fragment_delay=2-10" \
        "ech=auto" "enable_ech_grease=1" >/dev/null
      ;;
    speed)
      cmd_set_many \
        "protocol=masque" "h2=0" "scan=turbo" "noize=light" "opener=auto" \
        "fragment=0" "sysroute_udp_mode=udp" "sysroute_congestion=cubic" >/dev/null
      ;;
    tor_multihop)
      cmd_set_many \
        "protocol=tor" "tor_relays=auto" "tor_relay_ports=web" "tor_bridges=" >/dev/null
      ;;
    psiphon_bypass)
      cmd_set_many \
        "protocol=psiphon" "psiphon_mode=auto" "psiphon_region=" >/dev/null
      ;;
    *)
      echo "Unknown preset: $p (supported: default, stealth, speed, tor_multihop, psiphon_bypass)" >&2
      return 1
      ;;
  esac
  echo "Applied preset '${p}'."
}

cmd_export_config() {
  local redact=0 target_file=""
  while (( $# > 0 )); do
    case "$1" in
      --redact-secrets) redact=1; shift ;;
      *)                target_file="$1"; shift ;;
    esac
  done
  target_file="${target_file/#\~/$HOME}"
  save_config >/dev/null

  local content
  if (( redact == 1 )); then
    content=$(sed -E \
      -e 's/^(AETHER_CFG_ACCESS_(SECRET|TOKEN))=.*/\1=""/' \
      -e 's/^(AETHER_CFG_(UPSTREAM|HANDSHAKE_VIA)=.*:\/\/)[^\/@]+@/\1[REDACTED]@/' \
      "$CONFIG_FILE")
  else
    content=$(cat "$CONFIG_FILE")
  fi

  if [[ -n "$target_file" ]]; then
    local target_dir tmp_export
    target_dir="$(dirname -- "$target_file")"
    mkdir -p "$target_dir" 2>/dev/null || true
    tmp_export=$(mktemp "$target_dir/.aether-export.XXXXXX")
    chmod 600 "$tmp_export" 2>/dev/null || true
    printf '%s\n' "$content" > "$tmp_export"
    mv -f "$tmp_export" "$target_file"
    echo "Configuration exported to $target_file"
  else
    printf '%s\n' "$content"
  fi
}

cmd_import_config() {
  local source_file="${1:-}"
  source_file="${source_file/#\~/$HOME}"
  [[ -n "$source_file" ]] || { echo "Usage: aether-ctl import <file>" >&2; return 1; }
  [[ -f "$source_file" ]] || { echo "Error: file '$source_file' not found." >&2; return 1; }

  # Bound file size so huge or special files cannot stall or OOM import.
  local file_size
  file_size=$(stat -c%s "$source_file" 2>/dev/null || echo 999999)
  if (( file_size > 131072 )); then
    echo "Error: import file exceeds 128 KiB limit." >&2
    return 1
  fi

  # Build allowlist of known AETHER_CFG_* suffixes (+ legacy migration keys).
  local known_cfg=" ENROLL_ADDRESS API_FRAGMENT "
  local row k v c t d r s
  for row in "${CONFIG_SPECS[@]}"; do
    IFS='|' read -r k v c t d r s <<< "$row"
    known_cfg+="${c} "
  done

  # Strict inert-shell check: allow only known AETHER_CFG_NAME=value where value
  # is empty, single-quoted, or backslash-escaped plain characters (printf %q).
  local line cfg_name suffix
  local re_name='^AETHER_CFG_[A-Z0-9_]+='
  local re_plain="^([A-Za-z0-9_@%+=:,./^-]|\\\\.)*$"
  local re_quoted="^'[^']*'$"
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
    if [[ ! "$line" =~ $re_name ]]; then
      echo "Error: file contains invalid line: $line" >&2
      return 1
    fi
    cfg_name="${line%%=*}"
    suffix="${cfg_name#AETHER_CFG_}"
    if [[ "$known_cfg" != *" ${suffix} "* ]]; then
      echo "Error: unknown configuration key in import file: $cfg_name" >&2
      return 1
    fi
    local val="${line#*=}"
    if [[ ! "$val" =~ $re_plain && ! "$val" =~ $re_quoted ]]; then
      echo "Error: unsafe or unsupported value in line: $cfg_name" >&2
      return 1
    fi
  done < "$source_file"

  local tmp_cfg backup_cfg=""
  tmp_cfg=$(mktemp "$CONFIG_DIR/.import.XXXXXX")
  chmod 600 "$tmp_cfg" 2>/dev/null || true
  cp "$source_file" "$tmp_cfg"
  if [[ -f "$CONFIG_FILE" ]]; then
    backup_cfg=$(mktemp "$CONFIG_DIR/.backup.XXXXXX")
    chmod 600 "$backup_cfg" 2>/dev/null || true
    cp "$CONFIG_FILE" "$backup_cfg"
  fi
  mv -f "$tmp_cfg" "$CONFIG_FILE"
  load_config
  if ! validate_config_combination; then
    if [[ -n "$backup_cfg" && -f "$backup_cfg" ]]; then
      mv -f "$backup_cfg" "$CONFIG_FILE"
    else
      rm -f "$CONFIG_FILE"
    fi
    load_config
    return 1
  fi
  [[ -n "$backup_cfg" ]] && rm -f "$backup_cfg"
  save_config
  if is_running; then
    cmd_restart >/dev/null
  fi
  echo "Configuration imported from $source_file"
}
