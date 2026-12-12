#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CTL="$REPO_ROOT/bin/aether-ctl"

TMP_ROOT="$(mktemp -d /tmp/aether-ctl-test.XXXXXX)"
trap 'rm -rf "$TMP_ROOT"' EXIT

export XDG_CONFIG_HOME="$TMP_ROOT/config"
export XDG_DATA_HOME="$TMP_ROOT/data"
export HOME="$TMP_ROOT/home"
mkdir -p "$HOME" "$TMP_ROOT/mockbin"

# Create mock Aether & Zeptun binaries
cat > "$TMP_ROOT/mockbin/aether" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --help)    echo "Aether userspace WARP client --bind socks5 proxy" ;;
  --version) echo "aether 2.4.0" ;;
  *)         sleep 30 ;;
esac
EOF
chmod +x "$TMP_ROOT/mockbin/aether"

cat > "$TMP_ROOT/mockbin/zeptun" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  help|--help) echo "zeptun --auto-route socks5" ;;
  version)     echo "zeptun 1.1.3" ;;
  *)           sleep 30 ;;
esac
EOF
chmod +x "$TMP_ROOT/mockbin/zeptun"

PASS=0
FAIL=0

assert_eq() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name" >&2
    echo "  expected: '$expected'" >&2
    echo "  actual:   '$actual'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local name="$1" needle="$2" haystack="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL: $name" >&2
    echo "  expected substring: '$needle'" >&2
    echo "  in:                 '$haystack'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_fails() {
  local name="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "FAIL: $name (expected non-zero exit)" >&2
    FAIL=$((FAIL + 1))
  else
    PASS=$((PASS + 1))
  fi
}

# 1. Status JSON structure and defaults
STATUS_JSON="$("$CTL" status --fast)"
assert_eq "status valid json" "masque" "$(jq -r '.protocol' <<< "$STATUS_JSON")"
assert_eq "status default scan" "balanced" "$(jq -r '.scan' <<< "$STATUS_JSON")"
assert_eq "status default noize" "firewall" "$(jq -r '.noize' <<< "$STATUS_JSON")"
assert_eq "status default stats_enabled" "true" "$(jq -r '.stats_enabled' <<< "$STATUS_JSON")"
assert_eq "status default tor_relays" "auto" "$(jq -r '.tor_relays' <<< "$STATUS_JSON")"
assert_eq "status default tor_relay_ports" "web" "$(jq -r '.tor_relay_ports' <<< "$STATUS_JSON")"

# 2. Regression tests for enum 'on'/'off' NOT being mangled into 1/0
"$CTL" set noize off >/dev/null
assert_eq "noize=off preserved" "off" "$("$CTL" get noize)"

"$CTL" set ech auto >/dev/null
assert_eq "ech=auto set" "auto" "$("$CTL" get ech)"
"$CTL" set ech off >/dev/null
assert_eq "ech=off preserved" "off" "$("$CTL" get ech)"

"$CTL" set tor_bridges on >/dev/null
assert_eq "tor_bridges=on preserved" "on" "$("$CTL" get tor_bridges)"
"$CTL" set tor_bridges off >/dev/null
assert_eq "tor_bridges=off preserved" "off" "$("$CTL" get tor_bridges)"

"$CTL" set tor_relays off >/dev/null
assert_eq "tor_relays=off preserved" "off" "$("$CTL" get tor_relays)"

"$CTL" set sysroute_dns_mode off >/dev/null
assert_eq "sysroute_dns_mode=off preserved" "off" "$("$CTL" get sysroute_dns_mode)"

# 3. Boolean normalization still works on bool keys
"$CTL" set h2 true >/dev/null
assert_eq "h2 true -> 1" "1" "$("$CTL" get h2)"
"$CTL" set h2 off >/dev/null
assert_eq "h2 off -> 0" "0" "$("$CTL" get h2)"

# 4. Validation rejects invalid values
assert_fails "invalid socks_port low" "$CTL" set socks_port 80
assert_fails "invalid socks_port text" "$CTL" set socks_port abc
assert_fails "invalid upstream zero port" "$CTL" set upstream "socks5://127.0.0.1:0"
assert_fails "invalid sysroute_mtu" "$CTL" set sysroute_mtu 100
assert_fails "invalid enum value" "$CTL" set scan nonexistent

# 5. Atomic set-many
"$CTL" set-many sysroute_fake_ip=1 sysroute_udp_mode=tcp >/dev/null
assert_eq "set-many fake_ip" "1" "$("$CTL" get sysroute_fake_ip)"
assert_eq "set-many udp_mode" "tcp" "$("$CTL" get sysroute_udp_mode)"

# set-many rolls back (no partial write) if one pair fails validation
assert_fails "set-many invalid second arg" "$CTL" set-many scan=turbo socks_port=12
assert_eq "set-many atomic rollback" "balanced" "$("$CTL" get scan)"

# 6. Previously missing keys work in get/set/reset
"$CTL" set psiphon_server_entries "/tmp/entries.dat" >/dev/null
assert_eq "psiphon_server_entries get" "/tmp/entries.dat" "$("$CTL" get psiphon_server_entries)"
"$CTL" reset psiphon_server_entries >/dev/null
assert_eq "psiphon_server_entries reset" "" "$("$CTL" get psiphon_server_entries)"

# 7. Secret handling: redacted in get, status, and command preview
"$CTL" set access_secret "super-secret-value" >/dev/null
assert_eq "secret redacted in get" "[REDACTED]" "$("$CTL" get access_secret)"
STATUS_WITH_SEC="$("$CTL" status --fast)"
assert_eq "secret empty in status" "" "$(jq -r '.access_secret' <<< "$STATUS_WITH_SEC")"
assert_eq "has_access_secret true" "true" "$(jq -r '.has_access_secret' <<< "$STATUS_WITH_SEC")"
CMD_PREVIEW="$("$CTL" command)"
assert_contains "secret redacted in command" "AETHER_ACCESS_CLIENT_SECRET='[REDACTED]'" "$CMD_PREVIEW"

# 8. Command generation checks (ech=off must NOT emit --ech)
"$CTL" preset stealth >/dev/null
STEALTH_CMD="$("$CTL" command)"
assert_contains "stealth has --h2" "--h2" "$STEALTH_CMD"
assert_contains "stealth has --fragment" "--fragment" "$STEALTH_CMD"
assert_contains "stealth has --ech auto" "--ech auto" "$STEALTH_CMD"

"$CTL" preset default >/dev/null
DEFAULT_CMD="$("$CTL" command)"
if [[ "$DEFAULT_CMD" == *"--ech"* ]]; then
  echo "FAIL: default command should not include --ech: $DEFAULT_CMD" >&2
  FAIL=$((FAIL + 1))
else
  PASS=$((PASS + 1))
fi

# 9. Export & safe Import (rejects command substitution injection)
EXPORT_FILE="$TMP_ROOT/backup.env"
"$CTL" export "$EXPORT_FILE" >/dev/null
assert_eq "export exists" "0" "$(test -f "$EXPORT_FILE"; echo $?)"

MALICIOUS_FILE="$TMP_ROOT/evil.env"
printf 'AETHER_CFG_SCAN=$(id)\n' > "$MALICIOUS_FILE"
assert_fails "import rejects command substitution" "$CTL" import "$MALICIOUS_FILE"

"$CTL" set scan turbo >/dev/null
"$CTL" import "$EXPORT_FILE" >/dev/null
assert_eq "import restored scan" "balanced" "$("$CTL" get scan)"

# 10. Core discovery, doctor --json, and remove-core (regression test for is_daemon_running crash)
cp "$TMP_ROOT/mockbin/aether" "$TMP_ROOT/mockbin/aether-removable"
"$CTL" set bin "$TMP_ROOT/mockbin/aether-removable" >/dev/null
assert_eq "custom bin set" "$TMP_ROOT/mockbin/aether-removable" "$("$CTL" get bin)"

DOCTOR_JSON="$("$CTL" doctor --json)"
assert_eq "doctor valid json" "$TMP_ROOT/mockbin/aether-removable" "$(jq -r '.aether.binary' <<< "$DOCTOR_JSON")"
assert_eq "doctor protocol" "masque" "$(jq -r '.routing.protocol' <<< "$DOCTOR_JSON")"

"$CTL" remove-core "$TMP_ROOT/mockbin/aether-removable" >/dev/null
assert_eq "remove-core deleted file" "1" "$(test -f "$TMP_ROOT/mockbin/aether-removable"; echo $?)"
assert_eq "remove-core cleared bin" "" "$("$CTL" get bin)"

# 11. Zeptun binary validation & SYSROUTE_ENABLED preserved on protocol switch
"$CTL" set zeptun_bin "$TMP_ROOT/mockbin/zeptun" >/dev/null
assert_eq "zeptun_bin set" "$TMP_ROOT/mockbin/zeptun" "$("$CTL" get zeptun_bin)"
"$CTL" set sysroute_enabled 1 >/dev/null
"$CTL" set-protocol wg 0 >/dev/null
assert_eq "SYSROUTE_ENABLED preserved across set-protocol" "1" "$("$CTL" get sysroute_enabled)"

# 12. Reset all preserves custom bin & zeptun_bin
"$CTL" set bin "$TMP_ROOT/mockbin/aether" >/dev/null
"$CTL" set scan ironclad >/dev/null
"$CTL" reset all >/dev/null
assert_eq "reset all resets scan" "balanced" "$("$CTL" get scan)"
assert_eq "reset all keeps bin" "$TMP_ROOT/mockbin/aether" "$("$CTL" get bin)"
assert_eq "reset all keeps zeptun_bin" "$TMP_ROOT/mockbin/zeptun" "$("$CTL" get zeptun_bin)"

# 13. Regression: unrelated 'aether' theme binary on PATH must NOT break discovery
mkdir -p "$TMP_ROOT/fakepath"
cat > "$TMP_ROOT/fakepath/aether" <<'EOF'
#!/usr/bin/env bash
echo "Aether - Desktop Theme Generator"
EOF
chmod +x "$TMP_ROOT/fakepath/aether"
cp "$TMP_ROOT/mockbin/aether" "$XDG_DATA_HOME/omarchy-aether/bin/aether"
"$CTL" set bin "" >/dev/null
CORES_FOUND="$(PATH="$TMP_ROOT/fakepath:$PATH" "$CTL" cores)"
assert_eq "cores discovers real binary despite unrelated PATH aether" "$XDG_DATA_HOME/omarchy-aether/bin/aether" "$CORES_FOUND"
PATH_STATUS="$(PATH="$TMP_ROOT/fakepath:$PATH" "$CTL" status --fast)"
assert_eq "status installed=true with unrelated PATH aether" "true" "$(jq -r '.installed' <<< "$PATH_STATUS")"
assert_eq "status discovered_cores populated" "1" "$(jq -r '.discovered_cores | length' <<< "$PATH_STATUS")"

# 14. Aether v2.4.0 compliance: ECH base64 + multi-transport flags + repeatable tor-bridge + numeric tor_relays
"$CTL" set ech "AEX+DQBBmgAgACQ=" >/dev/null
assert_eq "ech accepts base64 config" "AEX+DQBBmgAgACQ=" "$("$CTL" get ech)"
"$CTL" set-many protocol=gool h2=1 keepalive=10 validate_secs=8 >/dev/null
GOOL_CMD="$("$CTL" command)"
assert_contains "gool emits --h2" "--h2" "$GOOL_CMD"
assert_contains "gool emits --ech" "--ech AEX" "$GOOL_CMD"
assert_contains "gool emits --keepalive" "--keepalive 10" "$GOOL_CMD"
assert_contains "gool emits --validate-secs" "--validate-secs 8" "$GOOL_CMD"

"$CTL" set-many protocol=tor tor_relays=80 "tor_bridge=obfs4 1.2.3.4:443 A; obfs4 5.6.7.8:443 B" >/dev/null
assert_eq "tor_relays accepts count" "80" "$("$CTL" get tor_relays)"
TOR_CMD="$("$CTL" command)"
assert_contains "tor emits first bridge" "--tor-bridge obfs4\\ 1.2.3.4:443\\ A" "$TOR_CMD"
assert_contains "tor emits second bridge" "--tor-bridge obfs4\\ 5.6.7.8:443\\ B" "$TOR_CMD"
assert_fails "tor_relays rejects zero" "$CTL" set tor_relays 0
assert_fails "tls_server_padding rejects >65535" "$CTL" set tls_server_padding 70000

# 15. Security hardening: extra_args rejects shell metacharacters, import rejects unknown keys & >128KiB, export --redact-secrets
assert_fails "extra_args rejects command substitution" "$CTL" set extra_args '--verbose $(id)'
assert_fails "extra_args rejects semicolon" "$CTL" set extra_args '--verbose; id'

UNKNOWN_IMPORT="$TMP_ROOT/unknown.env"
printf 'AETHER_CFG_UNKNOWN_KEY=1\n' > "$UNKNOWN_IMPORT"
assert_fails "import rejects unknown AETHER_CFG key" "$CTL" import "$UNKNOWN_IMPORT"

HUGE_IMPORT="$TMP_ROOT/huge.env"
dd if=/dev/zero bs=1024 count=140 2>/dev/null | tr '\0' 'a' > "$HUGE_IMPORT"
assert_fails "import rejects >128KiB file" "$CTL" import "$HUGE_IMPORT"

"$CTL" set access_secret "top-secret-123" >/dev/null
REDACTED_EXPORT="$TMP_ROOT/redacted.env"
"$CTL" export --redact-secrets "$REDACTED_EXPORT" >/dev/null
if grep -q "top-secret-123" "$REDACTED_EXPORT"; then
  echo "FAIL: export --redact-secrets leaked secret" >&2
  FAIL=$((FAIL + 1))
else
  PASS=$((PASS + 1))
fi

# 16. Zeptun v1.1.3 TOML compliance: CIDR normalization, IPv6 DNS endpoint, native systemd_resolved, Tor UDP disabled
ZEPTUN_TOML_CHECK="$(bash -c '
  set -euo pipefail
  PLUGIN_ROOT="'"$REPO_ROOT"'"
  RUN_DIR="'"$TMP_ROOT"'/zrun"
  DATA_DIR="'"$TMP_ROOT"'/zdata"
  CONFIG_DIR="'"$TMP_ROOT"'/zcfg"
  BIN_DIR="'"$TMP_ROOT"'/zbin"
  mkdir -p "$RUN_DIR" "$DATA_DIR" "$CONFIG_DIR" "$BIN_DIR"
  CONFIG_FILE="$CONFIG_DIR/config.env"
  PID_FILE="$CONFIG_DIR/aether.pid"
  LOG_FILE="$DATA_DIR/aether.log"
  ZEPTUN_PID_FILE="$CONFIG_DIR/zeptun.pid"
  ZEPTUN_LOG_FILE="$DATA_DIR/zeptun.log"
  ZEPTUN_STATE_FILE="$RUN_DIR/zeptun.state"
  ZEPTUN_CONF="$RUN_DIR/zeptun.toml"
  ZEPTUN_TUN="zeptun0"
  ZEPTUN_TABLE=8891
  ZEPTUN_FWMARK=255
  source "$PLUGIN_ROOT/bin/lib/common.sh"
  source "$PLUGIN_ROOT/bin/lib/config.sh"
  source "$PLUGIN_ROOT/bin/lib/core.sh"
  source "$PLUGIN_ROOT/bin/lib/zeptun.sh"
  load_config
  PROTOCOL="tor"
  SYSROUTE_EXCLUDE="1.2.3.4, 2606:4700::1"
  SYSROUTE_DNS_SERVERS="2606:4700:4700::1111"
  SYSROUTE_DNS_MODE="systemd_resolved"
  zeptun_write_conf
  cat "$ZEPTUN_CONF"
')"
assert_contains "zeptun normalizes bare IPv4 exclude to /32" '"1.2.3.4/32"' "$ZEPTUN_TOML_CHECK"
assert_contains "zeptun normalizes bare IPv6 exclude to /128" '"2606:4700::1/128"' "$ZEPTUN_TOML_CHECK"
assert_contains "zeptun formats IPv6 DNS upstream with brackets" 'upstream = "[2606:4700:4700::1111]:53"' "$ZEPTUN_TOML_CHECK"
assert_contains "zeptun enables native systemd_resolved" 'systemd_resolved = true' "$ZEPTUN_TOML_CHECK"
assert_contains "zeptun disables SOCKS5 UDP for Tor egress" 'udp = false' "$ZEPTUN_TOML_CHECK"
assert_contains "zeptun auto-enables Fake-IP for TCP-only Tor egress" 'fake_ip = true' "$ZEPTUN_TOML_CHECK"

# 17. Cgroup v2 loopback isolation: slice parsing, nftables ruleset rendering, helper detection, reverse-mode UDP retention
CGROUP_TEST_OUT="$(bash -c '
  set -euo pipefail
  PLUGIN_ROOT="'"$REPO_ROOT"'"
  RUN_DIR="'"$TMP_ROOT"'/cgrun"
  DATA_DIR="'"$TMP_ROOT"'/cgdata"
  CONFIG_DIR="'"$TMP_ROOT"'/cgcfg"
  BIN_DIR="'"$TMP_ROOT"'/cgbin"
  mkdir -p "$RUN_DIR" "$DATA_DIR" "$CONFIG_DIR" "$BIN_DIR"
  CONFIG_FILE="$CONFIG_DIR/config.env"
  PID_FILE="$CONFIG_DIR/aether.pid"
  LOG_FILE="$DATA_DIR/aether.log"
  ZEPTUN_PID_FILE="$CONFIG_DIR/zeptun.pid"
  ZEPTUN_LOG_FILE="$DATA_DIR/zeptun.log"
  ZEPTUN_STATE_FILE="$RUN_DIR/zeptun.state"
  ZEPTUN_CONF="$RUN_DIR/zeptun.toml"
  ZEPTUN_TUN="zeptun0"
  ZEPTUN_TABLE=8891
  ZEPTUN_FWMARK=255
  source "$PLUGIN_ROOT/bin/lib/common.sh"
  source "$PLUGIN_ROOT/bin/lib/config.sh"
  source "$PLUGIN_ROOT/bin/lib/core.sh"
  source "$PLUGIN_ROOT/bin/lib/zeptun.sh"
  load_config

  echo "SCOPE=$(parse_aether_cgroup_slice "0::/user.slice/user-1000.slice/user@1000.service/aether.slice/run-p1234.scope")"
  echo "SERVICE=$(parse_aether_cgroup_slice "0::/user.slice/user-1000.slice/user@1000.service/aether.slice/aether.service")"
  if parse_aether_cgroup_slice "0::/user.slice/user-1000.slice/session-1.scope" >/dev/null 2>&1; then
    echo "OTHER=unexpected"
  else
    echo "OTHER=rejected"
  fi
  if parse_aether_cgroup_slice "0::/user.slice/bad\"quote/aether.slice/run.scope" >/dev/null 2>&1; then
    echo "INJECT=allowed"
  else
    echo "INJECT=rejected"
  fi

  PROTOCOL="psiphon-reverse"
  protocol_uses_helpers && echo "HELPER_PSIPHON_REV=yes" || echo "HELPER_PSIPHON_REV=no"
  zeptun_write_conf
  grep -q "^udp = true$" "$ZEPTUN_CONF" && echo "PSIPHON_REV_UDP=true" || echo "PSIPHON_REV_UDP=false"

  PROTOCOL="masque"
  protocol_uses_helpers && echo "HELPER_MASQUE=yes" || echo "HELPER_MASQUE=no"

  NFT_RULES=$(zeptun_render_cgroup_nft 4 "user.slice/user-1000.slice/user@1000.service/aether.slice")
  printf "%s\n" "$NFT_RULES"
')"
assert_contains "parse_aether_cgroup_slice handles systemd scope" "SCOPE=4 user.slice/user-1000.slice/user@1000.service/aether.slice" "$CGROUP_TEST_OUT"
assert_contains "parse_aether_cgroup_slice handles systemd service" "SERVICE=4 user.slice/user-1000.slice/user@1000.service/aether.slice" "$CGROUP_TEST_OUT"
assert_contains "parse_aether_cgroup_slice rejects non-aether cgroup" "OTHER=rejected" "$CGROUP_TEST_OUT"
assert_contains "parse_aether_cgroup_slice rejects unsafe chars" "INJECT=rejected" "$CGROUP_TEST_OUT"
assert_contains "psiphon-reverse uses cgroup helper isolation" "HELPER_PSIPHON_REV=yes" "$CGROUP_TEST_OUT"
assert_contains "psiphon-reverse keeps WARP SOCKS5 UDP" "PSIPHON_REV_UDP=true" "$CGROUP_TEST_OUT"
assert_contains "masque does not require helper isolation" "HELPER_MASQUE=no" "$CGROUP_TEST_OUT"
assert_contains "nft ruleset has atomic table replace" "delete table inet omarchy_aether_cgroup" "$CGROUP_TEST_OUT"
assert_contains "nft ruleset marks cgroupv2 non-loopback packets 0xff" 'socket cgroupv2 level 4 "user.slice/user-1000.slice/user@1000.service/aether.slice" oifname != "lo" meta mark set 0xff' "$CGROUP_TEST_OUT"
assert_contains "nft ruleset masquerades TUN IPv4 saddr on reroute" 'meta mark 0xff oifname != "lo" oifname != "zeptun0" ip saddr 172.19.0.0/30 masquerade' "$CGROUP_TEST_OUT"
assert_contains "nft ruleset masquerades TUN IPv6 saddr on reroute" 'meta mark 0xff oifname != "lo" oifname != "zeptun0" ip6 saddr fdfe:dcba:9876::/126 masquerade' "$CGROUP_TEST_OUT"

# 18. Status and doctor JSON expose cgroup isolation fields
assert_eq "status exposes aether_in_cgroup boolean" "boolean" "$(jq -r '.aether_in_cgroup | type' <<< "$STATUS_JSON")"
assert_eq "status exposes zeptun_cgroup_isolation boolean" "boolean" "$(jq -r '.zeptun_cgroup_isolation | type' <<< "$STATUS_JSON")"
assert_eq "doctor exposes aether.in_cgroup boolean" "boolean" "$(jq -r '.aether.in_cgroup | type' <<< "$DOCTOR_JSON")"
assert_eq "doctor exposes zeptun.cgroup_isolation boolean" "boolean" "$(jq -r '.zeptun.cgroup_isolation | type' <<< "$DOCTOR_JSON")"

# 19. Zero Trust enrollment: team normalization, pre-flight check, interactive email OTP handshake, teams & unenroll
"$CTL" set team "https://Acme-Corp.cloudflareaccess.com/warp" >/dev/null
assert_eq "team normalizes full cloudflareaccess URL" "acme-corp" "$("$CTL" get team)"
assert_fails "team rejects invalid characters" "$CTL" set team "bad team!"

"$CTL" set access_email "alice@acme.com" >/dev/null
"$CTL" set access_token "" >/dev/null
"$CTL" set access_id "" >/dev/null
"$CTL" set access_secret "" >/dev/null
assert_fails "start fails fast when Zero Trust team not yet enrolled" "$CTL" start

cat > "$TMP_ROOT/mockbin/aether-zt" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --help)    echo "Aether userspace WARP client --bind socks5 proxy" ;;
  --version) echo "aether 2.4.0" ;;
  *)
    if [[ "$*" == *"--register masque"* && "$*" == *"--team acme-corp"* ]]; then
      if [[ -n "${AETHER_ACCESS_TOKEN:-}" ]]; then
        echo "Error: stale token should be unset for email method" >&2
        exit 1
      fi
      if [[ "${AETHER_ACCESS_EMAIL:-}" != "alice@acme.com" ]]; then
        echo "Error: missing AETHER_ACCESS_EMAIL" >&2
        exit 1
      fi
      echo "[zerotrust] login-code-needed attempt=1 email=alice@acme.com"
      read -r code || exit 1
      if [[ "$code" != "654321" ]]; then
        echo "Error: wrong code" >&2
        exit 1
      fi
      printf 'device_id = "dev-1"\norganization = "acme-corp"\n' > "aether-team-acme-corp.toml"
      exit 0
    fi
    sleep 30
    ;;
esac
EOF
chmod +x "$TMP_ROOT/mockbin/aether-zt"
"$CTL" set bin "$TMP_ROOT/mockbin/aether-zt" >/dev/null
"$CTL" set access_token "stale-token-that-must-not-shadow-email" >/dev/null

ENROLL_OUT="$(printf '654321\n' | "$CTL" enroll --team "https://Acme-Corp.cloudflareaccess.com/warp" --method email --email "alice@acme.com")"
assert_contains "enroll prints OTP marker on stdout" "[zerotrust] login-code-needed attempt=1 email=alice@acme.com" "$ENROLL_OUT"
assert_contains "enroll confirms team saved" "Enrolled into Zero Trust organization 'acme-corp'." "$ENROLL_OUT"
assert_eq "teams lists enrolled org" "acme-corp" "$("$CTL" teams)"

ZT_STATUS="$("$CTL" status --fast)"
assert_eq "status reports team_enrolled=true" "true" "$(jq -r '.team_enrolled' <<< "$ZT_STATUS")"
assert_eq "status exposes enrolled_teams array" "acme-corp" "$(jq -r '.enrolled_teams[0]' <<< "$ZT_STATUS")"

"$CTL" unenroll acme-corp >/dev/null
assert_eq "unenroll clears active team" "" "$("$CTL" get team)"
assert_eq "unenroll removes team from list" "" "$("$CTL" teams)"
ZT_STATUS_AFTER="$("$CTL" status --fast)"
assert_eq "status reports team_enrolled=false after unenroll" "false" "$(jq -r '.team_enrolled' <<< "$ZT_STATUS_AFTER")"

# 20. Aether Core v2.5.0 compatibility: --handshake-via, --nat64, --opener, multi --masque-sni, --insecure, --bind, warp->wg migration, credential redaction
"$CTL" reset all >/dev/null
"$CTL" set protocol warp >/dev/null
assert_eq "v2.5.0 protocol=warp maps to wg" "wg" "$("$CTL" get protocol)"
"$CTL" set protocol masque >/dev/null

# --opener
"$CTL" set opener stun >/dev/null
assert_eq "opener set to stun" "stun" "$("$CTL" get opener)"
assert_contains "command emits --opener stun" "--opener stun" "$("$CTL" command)"
"$CTL" set opener off >/dev/null
assert_contains "command emits --opener off" "--opener off" "$("$CTL" command)"
"$CTL" set opener auto >/dev/null
assert_fails "opener rejects invalid value" "$CTL" set opener bogus

# --handshake-via & cross-option incompatibilities
"$CTL" set handshake_via de >/dev/null
assert_eq "handshake_via normalizes country code to uppercase" "DE" "$("$CTL" get handshake_via)"
assert_contains "command emits --handshake-via DE" "--handshake-via DE" "$("$CTL" command)"
assert_fails "handshake_via rejects h2=1" "$CTL" set h2 1
assert_fails "handshake_via rejects ip=v6" "$CTL" set ip v6
assert_fails "handshake_via rejects wg protocol" "$CTL" set protocol wg
assert_fails "handshake_via rejects invalid token" "$CTL" set handshake_via "not-a-country"
"$CTL" set handshake_via "socks5://alice:supersecret@127.0.0.1:9050" >/dev/null
assert_fails "handshake_via proxy rejects upstream combination" "$CTL" set upstream "socks5://127.0.0.1:1080"
CMD_HV_REDACTED="$("$CTL" command)"
if [[ "$CMD_HV_REDACTED" == *"supersecret"* ]]; then
  echo "FAIL: command preview leaked handshake_via proxy password" >&2
  FAIL=$((FAIL + 1))
else
  PASS=$((PASS + 1))
fi
assert_contains "command redacts handshake_via credentials" "socks5://\\[REDACTED\\]@127.0.0.1:9050" "$CMD_HV_REDACTED"
"$CTL" set handshake_via "" >/dev/null

# Upstream credential redaction
"$CTL" set upstream "socks5://bob:topsecret@127.0.0.1:1080" >/dev/null
CMD_UP_REDACTED="$("$CTL" command)"
if [[ "$CMD_UP_REDACTED" == *"topsecret"* ]]; then
  echo "FAIL: command preview leaked upstream proxy password" >&2
  FAIL=$((FAIL + 1))
else
  PASS=$((PASS + 1))
fi
assert_contains "command redacts upstream credentials" "socks5://\\[REDACTED\\]@127.0.0.1:1080" "$CMD_UP_REDACTED"
"$CTL" set upstream "" >/dev/null

# --nat64 (only emitted for gool)
"$CTL" set-many protocol=gool nat64=gb,nl >/dev/null
assert_eq "nat64 normalizes country list" "GB,NL" "$("$CTL" get nat64)"
assert_contains "gool emits --nat64 GB,NL" '--nat64 GB\,NL' "$("$CTL" command)"
"$CTL" set nat64 "2a00:1098:2b::1:0:0/96" >/dev/null
assert_eq "nat64 accepts IPv6 /96 prefix" "2a00:1098:2b::1:0:0/96" "$("$CTL" get nat64)"
"$CTL" set nat64 off >/dev/null
assert_contains "gool emits --nat64 off" "--nat64 off" "$("$CTL" command)"
assert_fails "nat64 rejects unknown built-in country" "$CTL" set nat64 IR
assert_fails "nat64 rejects invalid prefix" "$CTL" set nat64 "not-a-prefix"
"$CTL" set-many protocol=masque nat64=auto >/dev/null

# Multi-value --masque-sni
"$CTL" set masque_sni "www.cloudflare.com, cdnjs.cloudflare.com" >/dev/null
assert_eq "masque_sni normalizes comma list" "www.cloudflare.com,cdnjs.cloudflare.com" "$("$CTL" get masque_sni)"
assert_contains "command emits multi --masque-sni" '--masque-sni www.cloudflare.com\,cdnjs.cloudflare.com' "$("$CTL" command)"
assert_fails "masque_sni rejects auto mixed with names" "$CTL" set masque_sni "auto,www.cloudflare.com"
assert_fails "masque_sni rejects trailing comma empty name" "$CTL" set masque_sni "www.cloudflare.com,"
"$CTL" set masque_sni "" >/dev/null

# --insecure certificate verification toggle
"$CTL" set insecure 1 >/dev/null
assert_contains "command emits --insecure" "--insecure" "$("$CTL" command)"
"$CTL" set insecure 0 >/dev/null

# --bind strict validation & 0.0.0.0 dialability
"$CTL" set bind_host 0.0.0.0 >/dev/null
assert_contains "command emits --bind 0.0.0.0:1819" "--bind 0.0.0.0:1819" "$("$CTL" command)"
BIND_STATUS="$("$CTL" status --fast)"
assert_eq "0.0.0.0 bind remains locally dialable on 127.0.0.1" "127.0.0.1:1819" "$(jq -r '.sysroute_egress' <<< "$BIND_STATUS")"
assert_fails "bind_host rejects invalid IP" "$CTL" set bind_host "999.999.999.999"
assert_fails "tor_bind rejects invalid socket address" "$CTL" set tor_bind "not-an-addr"
"$CTL" set bind_host 127.0.0.1 >/dev/null

# Legacy config migration: AETHER_CFG_PROTOCOL=warp -> wg on load_config
printf 'AETHER_CFG_PROTOCOL=warp\n' > "$XDG_CONFIG_HOME/omarchy-aether/config.env"
assert_eq "legacy warp in config.env migrates to wg" "wg" "$("$CTL" get protocol)"
"$CTL" reset all >/dev/null

# 21. Authoritative Connection-State Lifecycle Simulation (scanning -> handshaking -> reconnecting -> HTTP 400 -> established/degraded -> crash/failed -> clean stop)
STATE_TEST_OUT="$(bash -c '
  set -euo pipefail
  PLUGIN_ROOT="'"$REPO_ROOT"'"
  RUN_DIR="'"$TMP_ROOT"'/st_run"
  DATA_DIR="'"$TMP_ROOT"'/st_data"
  CONFIG_DIR="'"$TMP_ROOT"'/st_cfg"
  BIN_DIR="'"$TMP_ROOT"'/st_bin"
  mkdir -p "$RUN_DIR" "$DATA_DIR" "$CONFIG_DIR" "$BIN_DIR"
  CONFIG_FILE="$CONFIG_DIR/config.env"
  PID_FILE="$CONFIG_DIR/aether.pid"
  LOG_FILE="$DATA_DIR/aether.log"
  ZEPTUN_PID_FILE="$CONFIG_DIR/zeptun.pid"
  ZEPTUN_LOG_FILE="$DATA_DIR/zeptun.log"
  ZEPTUN_STATE_FILE="$RUN_DIR/zeptun.state"
  ZEPTUN_CONF="$RUN_DIR/zeptun.toml"
  ZEPTUN_TUN="zeptun0"
  ZEPTUN_TABLE=8891
  ZEPTUN_FWMARK=255
  source "$PLUGIN_ROOT/bin/lib/common.sh"
  source "$PLUGIN_ROOT/bin/lib/config.sh"
  source "$PLUGIN_ROOT/bin/lib/core.sh"
  source "$PLUGIN_ROOT/bin/lib/zeptun.sh"
  load_config

  # Stage 1: Scanning
  printf "[2026-12-12T10:00:00Z] [plugin] Launching /bin/aether --masque\nAether v2.5.0\n[+] identity ready: device=abc\n[*] scanning gateways...\n" > "$LOG_FILE"
  analyze_core_session masque 0 1
  echo "S1=${LOG_PHASE}|${LOG_TUNNEL_UP}"

  # Stage 2: Handshaking + Peer extraction
  printf "[+] using cloudflare edge 162.159.198.1:443\n[+] [masque] MASQUE transport: HTTP/3 (QUIC) to 162.159.198.1:443\n[*] validating masque data-plane before exposing socks5\n" >> "$LOG_FILE"
  analyze_core_session masque 0 1
  echo "S2=${LOG_PHASE}|${LOG_TUNNEL_UP}|${LOG_PEER}"

  # Stage 3: Established
  printf "[+] masque tunnel validated (end-to-end data confirmed); exposing socks5\n[=] up 1.2 MiB down 4.8 MiB uptime 00:03:12\n" >> "$LOG_FILE"
  analyze_core_session masque 0 1
  echo "S3=${LOG_PHASE}|${LOG_TUNNEL_UP}|${LOG_TRAFFIC_UP}|${LOG_TRAFFIC_DOWN}|${LOG_UPTIME}"

  # Stage 4: Reconnecting after HTTP/2 400 drops tunnel_up back to false
  printf "[-] the edge refused connect-ip with status 400; reconnecting\n" >> "$LOG_FILE"
  analyze_core_session masque 0 1
  echo "S4=${LOG_PHASE}|${LOG_TUNNEL_UP}|${LOG_DETAIL}"

  # Stage 5: Gool outer masque validated does NOT prematurely report established until gool ready
  printf "[2026-12-12T10:05:00Z] [plugin] Launching /bin/aether --gool\n[+] masque tunnel validated (end-to-end data confirmed); exposing socks5\n" > "$LOG_FILE"
  analyze_core_session gool 0 1
  echo "S5_OUTER=${LOG_PHASE}|${LOG_TUNNEL_UP}"
  printf "[+] gool ready: masque 162.159.198.1:443 carries wireguard 2a00:1098:2b::1 (NL)\n" >> "$LOG_FILE"
  analyze_core_session gool 0 1
  echo "S5_READY=${LOG_PHASE}|${LOG_TUNNEL_UP}"

  # Stage 6: Regional handshake-via triggers helper cgroup isolation
  PROTOCOL="masque"; H2="0"; HANDSHAKE_VIA="DE"
  protocol_uses_helpers && echo "HV_HELPER=yes" || echo "HV_HELPER=no"
')"
assert_contains "state stage 1 scanning" "S1=scanning|false" "$STATE_TEST_OUT"
assert_contains "state stage 2 handshaking with peer" "S2=handshaking|false|162.159.198.1:443" "$STATE_TEST_OUT"
assert_contains "state stage 3 established with stats" "S3=established|true|1.2 MiB|4.8 MiB|00:03:12" "$STATE_TEST_OUT"
assert_contains "state stage 4 HTTP 400 reconnect resets tunnel_up" "S4=reconnecting|false|HTTP/2 400 response; reconnecting..." "$STATE_TEST_OUT"
assert_contains "state stage 5 gool waits for inner ready" "S5_OUTER=handshaking|false" "$STATE_TEST_OUT"
assert_contains "state stage 5 gool ready sets tunnel_up" "S5_READY=established|true" "$STATE_TEST_OUT"
assert_contains "regional handshake-via enables cgroup helper isolation" "HV_HELPER=yes" "$STATE_TEST_OUT"

# 22. Crash detection: unexpected Core exit while intent=running reports connection_state=failed (never silent Disconnected)
cat > "$TMP_ROOT/mockbin/aether-crash" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --help)    echo "Aether userspace WARP client --bind socks5 proxy" ;;
  --version) echo "aether 2.5.0" ;;
  *)
    echo "Aether v2.5.0"
    sleep 1.2
    echo "Error: --handshake-via needs IPv4 gateways, so it does not work with -6" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$TMP_ROOT/mockbin/aether-crash"
"$CTL" set bin "$TMP_ROOT/mockbin/aether-crash" >/dev/null
"$CTL" start >/dev/null
RUNNING_STATUS="$("$CTL" status --fast)"
assert_eq "running before tunnel ready is NOT reported as connected" "false" "$(jq -r '.connected' <<< "$RUNNING_STATUS")"
assert_eq "running before tunnel ready reports process_alive=true" "true" "$(jq -r '.process_alive' <<< "$RUNNING_STATUS")"
sleep 1.5
CRASH_STATUS="$("$CTL" status --fast)"
assert_eq "unexpected exit reports connection_state=failed" "failed" "$(jq -r '.connection_state' <<< "$CRASH_STATUS")"
assert_eq "unexpected exit reports process_alive=false" "false" "$(jq -r '.process_alive' <<< "$CRASH_STATUS")"
assert_contains "unexpected exit surfaces translated error" "handshake-via" "$(jq -r '.connection_error' <<< "$CRASH_STATUS")"
"$CTL" stop >/dev/null
STOPPED_STATUS="$("$CTL" status --fast)"
assert_eq "clean stop transitions failed back to disconnected" "disconnected" "$(jq -r '.connection_state' <<< "$STOPPED_STATUS")"

# 23. cmd_update_cores must propagate non-zero exit status when download fails (even inside with_lock)
UPDATE_FAIL_RC=0
bash -c '
  set -euo pipefail
  PLUGIN_ROOT="'"$REPO_ROOT"'"
  RUN_DIR="'"$TMP_ROOT"'/upd_run"
  DATA_DIR="'"$TMP_ROOT"'/upd_data"
  CONFIG_DIR="'"$TMP_ROOT"'/upd_cfg"
  BIN_DIR="'"$TMP_ROOT"'/upd_bin"
  mkdir -p "$RUN_DIR" "$DATA_DIR" "$CONFIG_DIR" "$BIN_DIR"
  CONFIG_FILE="$CONFIG_DIR/config.env"
  PID_FILE="$CONFIG_DIR/aether.pid"
  LOG_FILE="$DATA_DIR/aether.log"
  ZEPTUN_PID_FILE="$CONFIG_DIR/zeptun.pid"
  ZEPTUN_LOG_FILE="$DATA_DIR/zeptun.log"
  ZEPTUN_STATE_FILE="$RUN_DIR/zeptun.state"
  ZEPTUN_CONF="$RUN_DIR/zeptun.toml"
  ZEPTUN_TUN="zeptun0"
  ZEPTUN_TABLE=8891
  ZEPTUN_FWMARK=255
  cat > "$BIN_DIR/aether" <<EOF2
#!/usr/bin/env bash
echo "aether 2.4.0"
EOF2
  chmod +x "$BIN_DIR/aether"
  source "$PLUGIN_ROOT/bin/lib/common.sh"
  source "$PLUGIN_ROOT/bin/lib/config.sh"
  source "$PLUGIN_ROOT/bin/lib/core.sh"
  source "$PLUGIN_ROOT/bin/lib/zeptun.sh"
  source "$PLUGIN_ROOT/bin/lib/install.sh"
  cmd_install() { return 1; }
  with_lock ctl cmd_update_cores >/dev/null 2>&1
' || UPDATE_FAIL_RC=$?
assert_eq "update-cores propagates cmd_install failure inside with_lock" "1" "$UPDATE_FAIL_RC"

# 24. Running daemon must NOT inherit ctl.lock FD (saving settings while running must succeed immediately)
cat > "$TMP_ROOT/mockbin/aether-stay" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --help)    echo "Aether userspace WARP client --bind socks5 proxy" ;;
  --version) echo "aether 2.5.0" ;;
  *)
    echo "Aether v2.5.0"
    sleep 30
    ;;
esac
EOF
chmod +x "$TMP_ROOT/mockbin/aether-stay"
"$CTL" set bin "$TMP_ROOT/mockbin/aether-stay" >/dev/null
"$CTL" start >/dev/null
LOCK_HELD=0
flock -n "$XDG_DATA_HOME/omarchy-aether/data/ctl.lock" true || LOCK_HELD=1
assert_eq "running daemon does not hold ctl.lock" "0" "$LOCK_HELD"
SET_WHILE_RUNNING_RC=0
timeout 5 "$CTL" set-many opener=stun scan=turbo >/dev/null 2>&1 || SET_WHILE_RUNNING_RC=$?
assert_eq "set-many succeeds immediately while daemon is running" "0" "$SET_WHILE_RUNNING_RC"
assert_eq "set-many persisted opener while running" "stun" "$("$CTL" get opener)"
"$CTL" stop >/dev/null

echo "test_ctl.sh: ${PASS} passed, ${FAIL} failed"
(( FAIL == 0 ))
