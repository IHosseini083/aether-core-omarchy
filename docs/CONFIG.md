# Aether Configuration & State Management

Technical guide to configuration persistence, migrations, file formats, and CLI subcommands in the `cluvex.aether` Omarchy plugin.

---

## Configuration File: `config.env`

All settings configured via the popup panel or CLI are persisted in:

```
~/.config/omarchy-aether/config.env
```

### Format

The configuration file is formatted as standard shell-compatible key-value assignments:

```sh
# Aether core & transport
PROTOCOL="masque"
H2="0"
SCAN="balanced"
NOIZE="firewall"
IP_MODE="v4"
SOCKS_PORT="1819"
HTTP_PROXY_PORT="0"

# TLS & Fingerprint Evasion (Core v2.5.0)
FRAGMENT="0"
FRAGMENT_SIZE="8-16"
FRAGMENT_DELAY="2-10"
ECH="off"
ENABLE_ECH_GREASE="0"
TLS_VERIFY="auto"
INSECURE="0"
OPENER="auto"
NAT64="auto"
HANDSHAKE_VIA=""
BIND_HOST="127.0.0.1"

# System-wide routing (Zeptun v1.1.3)
SYSROUTE_ENABLED="0"
SYSROUTE_PRESET="desktop"
SYSROUTE_MTU="1500"
SYSROUTE_DNS_MODE="systemd_resolved"
SYSROUTE_DNS_SERVERS="1.1.1.1, 8.8.8.8"
SYSROUTE_FAKE_IP="0"
SYSROUTE_UDP_MODE="udp"
```

### File System Permissions

The plugin enforces strict UNIX permissions on all configuration directories and files:

- Configuration Directory: `~/.config/omarchy-aether/` (`0700` / `drwx------`)
- Configuration File: `config.env` (`0600` / `-rw-------`)
- State & Working Directory: `~/.local/share/omarchy-aether/` (`0700` / `drwx------`)

This guarantees that local non-root users cannot read Zero Trust tokens, service secrets, or customized bridge lists.

---

## Configuration Migrations & Cross-Option Validation

When `bin/aether-ctl` loads or updates a configuration, it executes safe backward-compatible migrations and pre-flight validation:

1. **v2.5.0 Protocol Migration**:
   - In Aether Core v2.5.0, `--protocol warp` selects **WireGuard**. Existing `AETHER_CFG_PROTOCOL=warp` (or `wireguard`) entries are safely migrated to `wg` rather than falling back to `masque`.
2. **v2.5.0 New Option Defaults & Validation**:
   - `opener` defaults to `auto` (`STUN` + `QUIC v2`); legacy `none` normalizes to `off`.
   - `nat64` defaults to `auto` (public `NL`, `GB`, `FI`, `US` prefixes for Gool); rejects unknown built-in country codes and malformed `/96` prefixes.
   - `masque_sni` accepts `auto`, a single hostname, or a comma-separated list; rejects empty entries and mixing `auto` with explicit names.
   - `bind_host` defaults to `127.0.0.1` and validates strict IPv4/IPv6 syntax before emitting `--bind` (matching v2.5.0's strict bind check); `0.0.0.0` and `::` remain locally dialable via `127.0.0.1` / `[::1]` for probes and Zeptun.
   - `handshake_via` validates 2-letter ISO region codes or proxy URLs and rejects Core-incompatible combinations (`h2=1`, `ip=v6`, `wg`/`gool-classic`/`tor-reverse`/`psiphon-reverse`/`tor-only`/`psiphon-only`, IPv6 peers, or proxy URL combined with `upstream`).
3. **Deprecated Flag Cleanup**:
   - `API_FRAGMENT` (removed upstream in v2.4.0) is safely migrated to `FRAGMENT` and omitted from daemon startup flags.
   - `FRAGMENT` is treated as a clean boolean: `1` passes `--fragment`, while `0` omits the flag.
4. **Atomic Rewrites & Rollback**:
   - Multi-key updates (`set-many`) and `import` validate all fields and cross-option combinations before committing atomically via temporary file + `mv -f`.

---

## Authoritative Connection-State Semantics

`bin/aether-ctl status` never treats a running PID or bound SOCKS5 socket (`127.0.0.1:1819`) as `connected` — Aether binds its SOCKS5 listener before scanning or handshaking. Instead, the backend tracks launch intent (`~/.local/share/omarchy-aether/data/core.state`), parses the current launch slice of `aether.log`, and verifies end-to-end egress connectivity to expose three independent booleans (`process_alive`, `tunnel_established`, `connectivity_verified`) plus an authoritative `connection_state`:

| State | Meaning |
| :--- | :--- |
| `disconnected` | Stopped cleanly (or never started). |
| `starting` / `initializing` | Process launched; provisioning identity, ECH, or carrier helper. |
| `scanning` | Probing Cloudflare gateways or verifying cached peers. |
| `handshaking` | Establishing QUIC/H2/WireGuard/Handoff/Gool/MIM/Tor/Psiphon tunnel or validating data plane. |
| `verifying` | Tunnel milestone confirmed in logs; awaiting egress connectivity probe. |
| `connected` | Process alive, tunnel established, **and** end-to-end egress probe succeeded (`connected: true`). |
| `reconnecting` | Tunnel closed, HTTP/2 400 received, exit country rejected, or helper dropped; automatic recovery in progress. |
| `degraded` | Process alive and tunnel established, but egress probe failed. |
| `stopping` | Explicit stop in progress. |
| `failed` | Process terminated unexpectedly while expected to run, with translated `connection_error`. |

---

## CLI Management Subcommands

The `bin/aether-ctl` helper exposes rich configuration subcommands:

### 1. `get`

Retrieve the current value of a configuration key:

```sh
bin/aether-ctl get protocol
# masque

bin/aether-ctl get fragment
# 0
```

### 2. `set`

Update a setting, validate input, save to `config.env`, and hot-restart the tunnel if running:

```sh
bin/aether-ctl set protocol gool
bin/aether-ctl set fragment 1
bin/aether-ctl set fragment_size "8-16"
bin/aether-ctl set sysroute_fake_ip 1
```

### 3. `reset`

Reset one setting (or all settings) back to factory defaults:

```sh
# Reset a single field
bin/aether-ctl reset fragment

# Reset every option to default values
bin/aether-ctl reset all   # custom core and Zeptun binary paths are kept
```

### 4. `preset`

Atomically apply a complete operational profile:

```sh
bin/aether-ctl preset default
bin/aether-ctl preset stealth
bin/aether-ctl preset speed
bin/aether-ctl preset tor_multihop
bin/aether-ctl preset psiphon_bypass
```

### 5. `export`

Export configuration to standard output or a destination file:

```sh
# Print to stdout
bin/aether-ctl export

# Export to a backup file
bin/aether-ctl export ~/backup-aether-config.env
```

### 6. `import`

Import and apply a configuration file. Only `AETHER_CFG_NAME=value` lines are accepted, with values that are empty, single-quoted, or backslash-escaped (the format `export` writes). Command substitution, variable expansion and `;` are rejected before `config.env` is replaced:

```sh
bin/aether-ctl import ~/backup-aether-config.env
```

---

## Secret Handling & Environment Injection

To prevent leaking sensitive Zero Trust credentials in process listings or `/proc/*/cmdline`:

- Zero Trust tokens (`access_token`, `access_id`, `access_secret`, `access_email`) are **never** passed as CLI flags.
- `bin/aether-ctl` injects them as runtime environment variables directly to the spawned child process:
  - `AETHER_ACCESS_TOKEN`
  - `AETHER_ACCESS_CLIENT_ID`
  - `AETHER_ACCESS_CLIENT_SECRET`
  - `AETHER_ACCESS_EMAIL`
- Status queries returned by `bin/aether-ctl status` redact secrets, exposing boolean flags (`has_access_id`, `has_access_secret`, `has_access_token`) instead of plaintext values.
- Embedded proxy credentials (`scheme://user:pass@host:port`) in `upstream` and `handshake_via` are automatically redacted (`scheme://[REDACTED]@host:port`) in launch logs, `aether-ctl command`, and `aether-ctl export --redact-secrets`.
- UI fields for secrets show masking (`••••••••`) and allow clearing or replacement without displaying the secret on screen.
