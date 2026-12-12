# Aether — Omarchy Shell Plugin

<p align="center">
  <img src="https://raw.githubusercontent.com/IHosseini083/aether-core-omarchy/main/preview.png" alt="Aether Omarchy shell plugin popup control panel" width="720" />
</p>

<p align="center">
  <a href="https://github.com/tcballard/omarchy-badges"><img src="https://raw.githubusercontent.com/tcballard/omarchy-badges/75975e5b5bf75e7ede3764bcd2950046f7abfe2c/badges/v1/omarchy-plugin.svg" alt="Built for Omarchy: Plugin" /></a>
</p>

An [Omarchy](https://omarchy.org/) status bar widget and control panel for [Aether](https://github.com/CluvexStudio/Aether), a userspace Cloudflare WARP and circumvention tunnel by [CluvexStudio](https://github.com/CluvexStudio).

Manage your tunnel, switch transports, enroll Cloudflare Zero Trust teams, route system-wide traffic via [Zeptun](https://github.com/Noisemux/zeptun), and inspect live logs directly from your Omarchy bar — with no root required for normal proxy use.

> Written and maintained by **iliya** as an independent companion plugin (not affiliated with CluvexStudio). Ships verified support for **Aether Core v2.5.0** and **Zeptun v1.1.3**.

---

## Quick Start

### 1. Install the plugin

```sh
omarchy plugin add https://github.com/IHosseini083/aether-core-omarchy.git --enable
```

The shield icon appears in the right section of your bar (move it anytime with `omarchy bar move cluvex.aether --section <left|center|right>`).

### 2. Install Aether Core & Connect

1. **Left-click** the shield icon in your bar to open the panel.
2. If Aether isn't installed yet, click **Download & Install Core** — the plugin downloads the SHA-256-verified `v2.5.0` release for your architecture (`x86_64`, `arm64`, or `armv7`) into `~/.local/share/omarchy-aether/bin/`.
3. Flip the **top-right switch** to connect.

### 3. Use or verify the tunnel

- Click the **`SOCKS5 :1819`** pill in the panel header to copy `socks5h://127.0.0.1:1819` for any app or browser.
- Or enable **System-Wide Routing (TUN)** to tunnel every application automatically (see [System-Wide Routing](#system-wide-routing-optional)).

Verify from your terminal:

```sh
curl -x socks5h://127.0.0.1:1819 https://www.cloudflare.com/cdn-cgi/trace
```

You should see a Cloudflare edge colo and `warp=on`.

---

## What's Inside

### Status Bar Widget
- **At-a-glance icon:** filled when connected, pulsing while connecting/scanning, slashed when disconnected, and badged when attention is needed.
- **Mouse controls:** **Left-click** toggles the panel · **Right-click** connects/disconnects · **Middle-click** refreshes status.

### Four Focused Tabs
- **Tunnel:** Authoritative 3-layer health indicators (**Process**, **Tunnel**, **Network**), live latency, uptime, traffic counters, click-to-copy Exit IP & SOCKS5/HTTP endpoints, transport switcher (**MASQUE QUIC/H2**, **WireGuard**, **Gool**, **Gool Classic**, **MIM**, **Psiphon**, **Tor**), contextual **v2.5.0** HTTP/3 Opener / Handshake Handoff / Gool NAT64 controls, quick TUN toggle, searchable Exit Location picker, and Scan / Obfuscation tuning.
- **Routing:** Optional system-wide TUN routing via **Zeptun** (`v1.1.3`) with one-switch control, Basic/Advanced views (profile, MTU, IPv6 leak blocking, DNS mode & Fake-IP, UDP carrier, TCP/IP stack, exclusions), and automatic **cgroup v2 loopback isolation** (`aether.slice` + `nftables`) for Tor, Psiphon, and regional handoff helpers.
- **Settings:** Full-width horizontal layout with instant search, category filters, one-click presets (`Default`, `Stealth`, `Speed`, `Tor`, `Psiphon`), **Core Manager** (1-click updates, cache clear, multi-core switcher, config export/import), and an interactive **Cloudflare Zero Trust** enrollment wizard (Email OTP, Browser JWT, or Service Token).
  - **Safe Batch Saving:** Edits stage across tabs with live inline validation, per-field **Undo** / **Reset**, and a pinned bottom **Apply & Save** bar (`Ctrl+S`). Failed saves preserve your edits so nothing is ever lost.
- **Logs & Diagnostics:** Plain-text live log viewer (`Core Logs` / `Zeptun Logs`) with text filter, severity quick-filters (`All` / `Warn+` / `Errors`), and auto-tail, plus a **Health Doctor** grid with live session telemetry and redacted CLI command preview.

### Keyboard Shortcuts

| Key | Action |
| --- | --- |
| `1` – `4` | Switch tabs (`Tunnel`, `Routing`, `Settings`, `Logs`) |
| `/` | Focus search in Settings |
| `Ctrl+S` | Apply & Save pending settings |
| `r` | Force fresh status refresh |
| `Esc` | Close panel or confirmation dialog |

---

## System-Wide Routing (Optional)

Route every app on your system through Aether (following your active transport, including `WARP -> Tor` and `WARP -> Psiphon` chains):

1. Connect Aether in the **Tunnel** tab.
2. Open the **Routing** tab and click **Download & Install Zeptun**.
3. Approve the one-time `CAP_NET_ADMIN` capability prompt (or grant manually):
   ```sh
   sudo setcap cap_net_admin+ep ~/.local/share/omarchy-aether/bin/zeptun
   sudo setcap cap_net_admin+ep ~/.local/share/omarchy-aether/bin/aether
   ```
4. Flip the **System-Wide Routing** switch on.

Turning off routing (or stopping Aether) tears down only the `zeptun0` interface and routing table `8891`, leaving your normal network rules untouched. For full architecture details, see [docs/SYSTEM-ROUTING.md](docs/SYSTEM-ROUTING.md).

---

## Updating & Uninstalling

### Update the plugin

```sh
omarchy plugin update cluvex.aether
```

When a plugin update bumps the pinned Aether Core or Zeptun version, click the **Update** banner in the panel (or run `bin/aether-ctl update-cores`).

### Remove the plugin

Disconnect the tunnel first, then remove the plugin:

```sh
omarchy plugin remove cluvex.aether
```

Optional cleanup of downloaded binaries, logs, and saved WARP identities:

```sh
rm -rf ~/.local/share/omarchy-aether ~/.config/omarchy-aether
```

---

## IPC, CLI & Autostart

<details>
<summary><strong>Hyprland IPC commands</strong> (for keybindings & scripts)</summary>

```sh
omarchy-shell cluvex.aether toggle             # open/close the panel
omarchy-shell cluvex.aether status             # one-line status summary
omarchy-shell cluvex.aether start              # connect tunnel
omarchy-shell cluvex.aether stop               # disconnect tunnel
omarchy-shell cluvex.aether restart            # restart tunnel
omarchy-shell cluvex.aether refresh            # force fresh probe + logs
omarchy-shell cluvex.aether systemRouteStatus  # system routing state
omarchy-shell cluvex.aether systemRouteStart   # enable system-wide TUN routing
omarchy-shell cluvex.aether systemRouteStop    # disable system-wide TUN routing
omarchy-shell cluvex.aether systemRouteRestart
```

</details>

<details>
<summary><strong>Controller CLI (<code>bin/aether-ctl</code>)</strong></summary>

```sh
# Lifecycle & diagnostics
bin/aether-ctl status [--fast|--fresh]  # JSON status (--fast skips external probe)
bin/aether-ctl doctor [--json]          # Health checks & capability inspection
bin/aether-ctl command                  # Redacted active core CLI command
bin/aether-ctl start | stop | restart
bin/aether-ctl update-cores             # Upgrade managed Aether & Zeptun to pinned versions

# Settings & presets
bin/aether-ctl get <key>                # Read a setting
bin/aether-ctl set <key> <val>          # Set and hot-reload if running
bin/aether-ctl set-many k=v [k2=v2...]  # Atomically update multiple settings
bin/aether-ctl reset <key|all>          # Restore default value(s)
bin/aether-ctl preset <name>            # default | stealth | speed | tor_multihop | psiphon_bypass
bin/aether-ctl export [file]            # Export config (use --redact-secrets to mask credentials)
bin/aether-ctl import <file>            # Import & validate config

# Automated test suite
./tests/run_all.sh
```

</details>

<details>
<summary><strong>Optional systemd user service (start at login)</strong></summary>

Settings are persisted in `~/.config/omarchy-aether/config.env`, and the tunnel never auto-starts at boot unless you enable the unit:

```sh
mkdir -p ~/.config/systemd/user
cp ~/.config/omarchy/plugins/cluvex.aether/systemd/aether.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now aether
```

To also start system-wide routing at login, install `systemd/zeptun.service` the same way.

</details>

<details>
<summary><strong>Data paths & security notes</strong></summary>

| Path | Purpose |
| --- | --- |
| `~/.config/omarchy-aether/config.env` | All saved plugin settings |
| `~/.local/share/omarchy-aether/bin/` | Managed Aether Core & Zeptun binaries |
| `~/.local/share/omarchy-aether/data/` | Core working dir (WARP/Zero Trust identities, gateway cache, `zeptun.toml`) |
| `~/.local/share/omarchy-aether/aether.log` | Aether daemon logs |
| `~/.local/share/omarchy-aether/zeptun.log` | Zeptun routing engine logs |

- **Verified downloads:** Official Aether and Zeptun releases are fetched over HTTPS and verified against SHA-256 checksums pinned in [bin/lib/install.sh](bin/lib/install.sh) before extraction or use.
- **Least privilege:** Normal proxy mode requires no root. System-wide routing only requests `CAP_NET_ADMIN` via `setcap` (plus cgroup v2 `nftables` marking for Tor/Psiphon helpers).
- **Local bind by default:** The SOCKS5 proxy has no authentication and defaults to `127.0.0.1:1819`. Only change `bind_host` (e.g. `0.0.0.0`) on trusted LANs.

</details>

---

## Documentation

- [Full Technical Reference](DOCS.md)
- [Settings & Schema Directory](docs/SETTINGS.md)
- [Configuration, Persistence & CLI](docs/CONFIG.md)
- [Transports & Circumvention Guide](docs/TRANSPORTS.md)
- [System Routing Architecture](docs/SYSTEM-ROUTING.md)
- [Troubleshooting & Diagnostics](docs/TROUBLESHOOTING.md)

## Requirements & License

- **Requirements:** Omarchy (Quattro / Quickshell) and standard tools (`bash`, `curl`, `jq`, `tar`).
- **License:** MIT — see [LICENSE](LICENSE). Aether Core is a separate project by CluvexStudio under its own license.
