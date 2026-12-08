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

echo "test_ctl.sh: ${PASS} passed, ${FAIL} failed"
(( FAIL == 0 ))
