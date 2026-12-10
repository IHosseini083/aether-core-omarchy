# Zeptun System Routing Architecture & Limitations

Documentation for system-wide TUN redirection with the Zeptun engine (`v1.1.3`) and Aether core (`v2.4.0`).

---

## Overview

Zeptun creates a virtual TUN interface (`zeptun0`) and routes all operating system network traffic through Aether's local SOCKS5 proxy without requiring per-application proxy configurations.

### Key Capabilities in Zeptun v1.1.3
- **Async I/O Backend**: Automatic selection between high-throughput `io_uring` and classic Linux `epoll`.
- **Hardware Offload**: Checksum offloading, Generic Segmentation Offload (GSO), and Generic Receive Offload (GRO) on `zeptun0`.
- **Leak Protection (Strict Routing)**: Firewall policy routing blackholes untracked or unsupported address families (such as IPv6 when operating in IPv4-only mode) instead of leaking them unproxied over physical interfaces.
- **Fake-IP Engine**: Synthetic in-tunnel IP mapping for domains, eliminating local DNS resolution and ISP DNS poisoning.
- **Port 53 Hijack**: Intercepts all UDP/TCP port 53 DNS queries system-wide and routes them through the in-tunnel resolver.

---

## Routing Architecture & Loopback Protection

To route all system traffic into `zeptun0` without causing an infinite network loop (where the core's own outbound connection is captured back into the tunnel), Zeptun uses Linux policy routing and firewall marks.

```
+---------------------------------------------------------------+
| User Applications (Browsers, CLI, Games, Daemons)            |
+---------------------------------------------------------------+
                               |
                               v
                     +-------------------+
                     | Interface zeptun0 |
                     +-------------------+
                               |
                               v
                   +-----------------------+
                   |     Zeptun Engine     |
                   |  (tun2socks userspace)|
                   +-----------------------+
                               | SOCKS5 (127.0.0.1:1819)
                               v
                   +-----------------------+
                   |      Aether Core      |
                   +-----------------------+
                               | Outbound Sockets (SO_MARK 0xff)
                               v
                   +-----------------------+
                   |  Linux Policy Routing |
                   |  (Rule: fwmark 0xff   |
                   |   lookup main bypass) |
                   +-----------------------+
                               |
                               v
            +------------------------------------+
            | Physical Interface (eth0 / wlan0)  |
            +------------------------------------+
```

### The `SO_MARK 0xff` Guard
1. Aether attaches socket option `SO_MARK 0xff` to all its upstream outbound sockets when `--mark 0xff` is passed.
2. Zeptun configures an `ip rule`:
   ```sh
   ip rule add fwmark 0xff lookup main priority 9000
   ```
3. Outbound packets with mark `0xff` bypass the `zeptun0` routing table and exit directly via the default gateway on the physical interface (`wlan0` / `eth0`).
4. All unmarked packets match the lower priority rule directing traffic into `zeptun0`.

---

## Tor & Psiphon TUN Routing (Zero-Loopback Cgroup v2 Architecture)

When using multi-hop or standalone Tor/Psiphon protocols (`tor`, `tor-only`, `tor-reverse`, `psiphon`, `psiphon-only`, `psiphon-reverse`), two networking constraints must be handled cleanly.

### 1. Eliminating Child Process Loopback via Cgroup v2 + `nftables`

#### Why `SO_MARK` Alone Is Not Enough
Aether spawns child helper binaries and embedded transports:
- Tor pluggable transports (`lyrebird`, `obfs4proxy`, `snowflake-client`) and in-process Arti sockets
- Psiphon core daemon (`psiphon-tunnel-core`)

Under Linux, socket options like `SO_MARK` are socket-specific and are **not** inherited by child processes across `execve()`. Static IP exclusions (`exclude = [...]`) also break as soon as Tor rotates guards/circuits or Psiphon switches CDN/OSSH servers.

#### How the Plugin Solves It Automatically
1. **Unified Cgroup v2 Containment (`aether.slice`)**:
   - `bin/aether-ctl start` launches Aether inside a dedicated unprivileged systemd user slice via `systemd-run --user --scope --slice=aether.slice` (and `systemd/aether.service` sets `Slice=aether.slice`).
   - Every child helper spawned by Aether (`psiphon-tunnel-core`, `lyrebird`, `obfs4proxy`, `snowflake-client`) automatically inherits `aether.slice` and cannot escape it.
2. **Isolated `nftables` Cgroup Marking & Source-IP Masquerade**:
   - When system routing starts on any Tor or Psiphon protocol, `bin/aether-ctl` installs an isolated table `inet omarchy_aether_cgroup`:
     ```nft
     table inet omarchy_aether_cgroup {
       chain output {
         type route hook output priority mangle; policy accept;
         socket cgroupv2 level <N> "<user_slice>/aether.slice" oifname != "lo" meta mark set 0xff
       }
       chain postrouting {
         type nat hook postrouting priority srcnat; policy accept;
         meta mark 0xff oifname != "lo" oifname != "zeptun0" ip saddr 172.19.0.0/30 masquerade
         meta mark 0xff oifname != "lo" oifname != "zeptun0" ip6 saddr fdfe:dcba:9876::/126 masquerade
       }
     }
     ```
   - `type route` triggers an immediate kernel reroute lookup after setting `fwmark 0xff`, sending every non-loopback packet from Aether and all its helpers straight to the `main` routing table — bypassing `zeptun0` even for newly opened sockets and dynamically rotated relay/CDN IPs.
   - `postrouting masquerade` rewrites the source IP for any helper socket that initially bound `172.19.0.1` (`zeptun0`) before `output` rerouted it out the physical interface (`wlan0` / `eth0`).
   - Loopback traffic (`127.0.0.1:1819` / `1820` / `1821`) is untouched (`oifname != "lo"`), so chained modes (`tor`, `psiphon`, `tor-reverse`, `psiphon-reverse`) work seamlessly.
   - Teardown removes only `table inet omarchy_aether_cgroup` without touching any other firewall rules.
   - On reverse modes (`tor-reverse`, `psiphon-reverse`), the outer Tor/Psiphon hop bypasses `zeptun0` via `aether.slice`, while the inner WARP egress on `127.0.0.1:1819` retains full TCP + UDP support.

#### Additional Fallback Options
- **UID Exclusion (`sysroute_exclude_uids`)**: Still supported for custom multi-user setups.
- **Static Subnet Exclusion (`sysroute_exclude`)**: Still supported for LAN/corporate subnets or static bridges.

---

### 2. UDP ASSOCIATE & DNS on Tor / Psiphon Egress

#### Constraint
- **Tor SOCKS5** (`tor`, `tor-only`) and **Psiphon SOCKS5** (`psiphon`, `psiphon-only`) only support TCP `CONNECT` (no RFC 1928 `UDP ASSOCIATE`).
- Native UDP traffic (QUIC/HTTP3, VoIP, UDP DNS) cannot traverse a TCP-only SOCKS5 endpoint.

#### Automatic Mitigation in Zeptun Config
When `egress_kind` is `tor` or `psiphon`, `zeptun_write_conf` automatically applies:
1. **`[handler.socks5] udp = false`**: Disables SOCKS5 UDP ASSOCIATE cleanly instead of stalling UDP flows.
2. **`[dns] fake_ip = true`** (unless `sysroute_dns_mode=off`): Zeptun answers DNS queries locally with Fake-IPs (`198.18.0.0/15`) and sends target hostnames over SOCKS5 TCP `CONNECT`, preventing both UDP DNS failures and local DNS leaks.
3. **Browser HTTP/3 (QUIC) Tip**: If a website stalls on QUIC over Tor/Psiphon egress, disable HTTP/3 in your browser (`chrome://flags/#enable-quic` or Firefox `network.http.http3.enable = false`) so traffic uses TCP HTTP/2 immediately.
4. **Domain-Fronted Helper Bootstrap Note**: When using `fake_ip = true` with `systemd-resolved`, Aether establishes its Tor/Psiphon tunnel before `zeptun0` activates; for long-running sessions with domain-based Snowflake/CDN bridges, prefer IP-based bridges (`--psiphon-cdn-ips`) or WARP-chained modes (`tor` / `psiphon`).
