.pragma library

// Canonical schema for all Aether & Zeptun settings.
// Defaults mirror bin/lib/config.sh exactly so modified-state detection,
// search, presets, and data-driven settings rendering share one source of truth.
var SCHEMA = [
  // -----------------------------------------------------------------
  // Core & Engine
  // -----------------------------------------------------------------
  {
    key: "protocol",
    label: "Transport Protocol",
    category: "core",
    level: "basic",
    type: "enum",
    defaultValue: "masque",
    options: [
      { value: "masque", label: "MASQUE (QUIC / HTTP/2)" },
      { value: "wg", label: "WireGuard" },
      { value: "gool", label: "Gool (WireGuard in MASQUE)" },
      { value: "gool-classic", label: "Gool Classic (WireGuard in WireGuard)" },
      { value: "mim", label: "MIM (MASQUE in MASQUE)" },
      { value: "tor", label: "WARP → Tor" },
      { value: "tor-reverse", label: "Tor → WARP" },
      { value: "tor-only", label: "Tor Only (Standalone)" },
      { value: "psiphon", label: "WARP → Psiphon" },
      { value: "psiphon-reverse", label: "Psiphon → WARP" },
      { value: "psiphon-only", label: "Psiphon Only (Standalone)" }
    ],
    description: "Primary egress transport or multi-hop circumvention chain."
  },
  {
    key: "h2",
    label: "MASQUE over HTTP/2",
    category: "core",
    level: "basic",
    type: "boolean",
    defaultValue: false,
    description: "Use TCP-based HTTP/2 instead of UDP/QUIC when UDP is blocked or throttled."
  },
  {
    key: "handshake_via",
    label: "H3 Handshake Handoff",
    category: "core",
    level: "basic",
    type: "string",
    defaultValue: "",
    placeholder: "DE or socks5://127.0.0.1:1080",
    description: "Perform HTTP/3 handshake via a Psiphon country code or proxy, then migrate to your direct line (HTTP/3 + IPv4 only)."
  },
  {
    key: "opener",
    label: "HTTP/3 Opener Packet",
    category: "core",
    level: "basic",
    type: "enum",
    defaultValue: "auto",
    options: [
      { value: "auto", label: "Auto (STUN + QUIC v2)" },
      { value: "stun", label: "STUN request only" },
      { value: "quic-v2", label: "QUIC v2 bait only" },
      { value: "off", label: "Off (no opener packet)" }
    ],
    description: "UDP opener sent ahead of HTTP/3 handshakes to defeat stateful flow drops."
  },
  {
    key: "nat64",
    label: "Gool NAT64 Exit",
    category: "core",
    level: "basic",
    type: "string",
    defaultValue: "auto",
    placeholder: "auto, off, NL,GB,FI,US, or IPv6 /96",
    description: "Public NAT64 country (NL, GB, FI, US) or IPv6 /96 prefix for Gool's inner WireGuard hop."
  },
  {
    key: "scan",
    label: "Scan Strategy",
    category: "core",
    level: "basic",
    type: "enum",
    defaultValue: "balanced",
    options: [
      { value: "balanced", label: "Balanced (collect a few, keep fastest)" },
      { value: "turbo", label: "Turbo (first responder wins)" },
      { value: "verified", label: "Verified (measured connect-ip edges)" },
      { value: "thorough", label: "Thorough (sweep whole ranges)" },
      { value: "ironclad", label: "Ironclad (live data-plane verified)" }
    ],
    description: "Endpoint scanning strategy used on startup and reconnect."
  },
  {
    key: "noize",
    label: "Obfuscation (Noize)",
    category: "core",
    level: "basic",
    type: "enum",
    defaultValue: "firewall",
    options: [
      { value: "firewall", label: "Firewall (default for MASQUE)" },
      { value: "balanced", label: "Balanced (default for WireGuard)" },
      { value: "light", label: "Light (subtle packet shaping)" },
      { value: "gfw", label: "GFW (hardened against DPI)" },
      { value: "aggressive", label: "Aggressive (maximum padding)" },
      { value: "off", label: "Off (standard packets)" }
    ],
    description: "Synthetic padding and timing profile to disguise tunnel handshakes."
  },
  {
    key: "quick_reconnect",
    label: "Quick Reconnect",
    category: "core",
    level: "basic",
    type: "boolean",
    defaultValue: true,
    description: "Fast-resume using the last verified gateway before re-scanning."
  },
  {
    key: "log_level",
    label: "Core Log Level",
    category: "core",
    level: "basic",
    type: "enum",
    defaultValue: "info",
    options: [
      { value: "error", label: "Error" },
      { value: "warn", label: "Warn" },
      { value: "info", label: "Info" },
      { value: "debug", label: "Debug" },
      { value: "trace", label: "Trace" }
    ],
    description: "Verbosity written to ~/.local/share/omarchy-aether/aether.log."
  },
  {
    key: "stats",
    label: "Live Traffic Stats",
    category: "core",
    level: "advanced",
    type: "boolean",
    defaultValue: true,
    description: "Emit periodic upload/download counters in daemon logs for the status card."
  },
  {
    key: "stats_secs",
    label: "Stats Interval (s)",
    category: "core",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "15",
    description: "Interval in seconds between daemon traffic statistics snapshots."
  },
  {
    key: "perf",
    label: "Resource Profile",
    category: "core",
    level: "advanced",
    type: "enum",
    defaultValue: "",
    options: [
      { value: "", label: "Auto (detect from CPU and RAM)" },
      { value: "low", label: "Low (constrained devices)" },
      { value: "medium", label: "Medium (standard desktop)" },
      { value: "high", label: "High (multi-core / servers)" }
    ],
    description: "Worker thread count, socket concurrency, and memory buffers."
  },
  {
    key: "mark",
    label: "Firewall Mark (SO_MARK 0xff)",
    category: "core",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Mark core sockets so TUN routing rules exclude them (requires CAP_NET_ADMIN)."
  },
  {
    key: "no_quic_v2",
    label: "Omit QUIC v2 from Auto Opener",
    category: "core",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Leave the QUIC v2 bait packet out when Opener is set to Auto."
  },
  {
    key: "no_data_check",
    label: "Skip Data-Plane Probe",
    category: "core",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Skip HTTP payload verification on connect. Faster startup, less resilience."
  },
  {
    key: "no_profile_retry",
    label: "No Obfuscation Retry",
    category: "core",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "WireGuard scan: abort immediately instead of trying fallback noize profiles."
  },
  {
    key: "keepalive",
    label: "WireGuard Keepalive (s)",
    category: "core",
    level: "advanced",
    type: "number",
    defaultValue: 5,
    placeholder: "5",
    description: "Persistent keepalive interval in seconds for NAT/firewall traversal."
  },
  {
    key: "validate_secs",
    label: "Validate Timeout (s)",
    category: "core",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "5",
    description: "Maximum seconds for the live data-plane check on startup."
  },
  {
    key: "startup_secs",
    label: "MASQUE Startup Deadline (s)",
    category: "core",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "10",
    description: "Overall timeout for MASQUE handshake completion."
  },
  {
    key: "reconnect_secs",
    label: "Reconnect Delay (s)",
    category: "core",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "2",
    description: "Initial backoff in seconds before automated reconnect."
  },
  {
    key: "extra_args",
    label: "Extra CLI Arguments",
    category: "core",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "--verbose",
    description: "Verbatim flags appended to the core command line (split on spaces)."
  },

  // -----------------------------------------------------------------
  // Network & Ports
  // -----------------------------------------------------------------
  {
    key: "ip",
    label: "IP Protocol Mode",
    category: "network",
    level: "basic",
    type: "enum",
    defaultValue: "v4",
    options: [
      { value: "v4", label: "IPv4 Only" },
      { value: "v6", label: "IPv6 Only" },
      { value: "dual", label: "Dual Stack (IPv4 + IPv6)" }
    ],
    description: "IP family used for gateway resolution and tunnel transport."
  },
  {
    key: "socks_port",
    label: "SOCKS5 Port",
    category: "network",
    level: "basic",
    type: "number",
    defaultValue: 1819,
    placeholder: "1819",
    description: "Local TCP/UDP port serving SOCKS5 traffic (1024-65535)."
  },
  {
    key: "bind_host",
    label: "Bind Interface Address",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "127.0.0.1",
    placeholder: "127.0.0.1 or 0.0.0.0",
    description: "Local listen IP for SOCKS5/HTTP proxies (0.0.0.0 shares on LAN with fixed UDP in v2.5.0)."
  },
  {
    key: "http_proxy_port",
    label: "HTTP CONNECT Port",
    category: "network",
    level: "basic",
    type: "number",
    defaultValue: 0,
    placeholder: "0 (disabled)",
    description: "Local port for HTTP CONNECT proxy listener (0 to disable)."
  },
  {
    key: "dns",
    label: "In-Tunnel DNS",
    category: "network",
    level: "basic",
    type: "string",
    defaultValue: "",
    placeholder: "1.1.1.1, 8.8.8.8",
    description: "Custom DNS nameservers queried inside the tunnel."
  },
  {
    key: "exit_loc",
    label: "Exit Country Filter",
    category: "network",
    level: "basic",
    type: "string",
    defaultValue: "",
    placeholder: "DE,SE,NL or !IR,AZ,RU",
    description: "Allowlist or denylist (!) of ISO-2 country codes for exit gateways."
  },
  {
    key: "exit_loc_secs",
    label: "Exit Location Timeout (s)",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "30",
    description: "Seconds to wait for a gateway matching exit_loc before cycling."
  },
  {
    key: "upstream",
    label: "Upstream Proxy URL",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "socks5://127.0.0.1:9050",
    description: "Dial Aether (and Tor/Psiphon) through an upstream proxy; supports user:pass@ and fails closed if UDP drops."
  },
  {
    key: "routes_file",
    label: "Routes File (--routes)",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "/path/to/routes.txt",
    description: "External routing rule file loaded by the core."
  },
  {
    key: "route_direct",
    label: "Route Direct List",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "private,example.com",
    description: "Domains, CIDRs, or rules that bypass the tunnel."
  },
  {
    key: "route_block",
    label: "Route Block List",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ads.example.com",
    description: "Domains, CIDRs, or ports dropped by the core."
  },
  {
    key: "peer",
    label: "Forced Peer (ip:port)",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "162.159.192.1:2408",
    description: "Pin a specific Cloudflare edge endpoint."
  },
  {
    key: "wg_peer",
    label: "WireGuard Peer",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ip:port",
    description: "Override endpoint for WireGuard transport (--wg-peer)."
  },
  {
    key: "gool_peer",
    label: "Gool Peer",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ip:port",
    description: "Override endpoint for Gool transport (--gool-peer)."
  },
  {
    key: "h2_peer",
    label: "HTTP/2 Peer",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ip:port",
    description: "Override endpoint for MASQUE HTTP/2 transport (--h2-peer)."
  },
  {
    key: "wiw_outer",
    label: "WiW Outer Hop",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ip:port",
    description: "Pinned outer WireGuard hop for Gool / WiW."
  },
  {
    key: "wiw_inner",
    label: "WiW Inner Hop",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ip:port",
    description: "Pinned inner WireGuard hop for Gool / WiW."
  },
  {
    key: "mim_outer",
    label: "MIM Outer Hop",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ip:port",
    description: "Pinned outer MASQUE hop for MIM."
  },
  {
    key: "mim_inner",
    label: "MIM Inner Hop",
    category: "network",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ip:port",
    description: "Pinned inner MASQUE hop for MIM."
  },

  // -----------------------------------------------------------------
  // TLS 1.3 & Fingerprint Evasion
  // -----------------------------------------------------------------
  {
    key: "fragment",
    label: "ClientHello Fragmentation",
    category: "tls",
    level: "basic",
    type: "boolean",
    defaultValue: false,
    description: "Split TLS ClientHello records to evade SNI-based deep packet inspection."
  },
  {
    key: "fragment_size",
    label: "Fragment Size (bytes)",
    category: "tls",
    level: "basic",
    type: "string",
    defaultValue: "8-16",
    placeholder: "8-16",
    description: "Byte range per TLS fragment (default 8-16)."
  },
  {
    key: "fragment_delay",
    label: "Fragment Delay (ms)",
    category: "tls",
    level: "basic",
    type: "string",
    defaultValue: "2-10",
    placeholder: "2-10",
    description: "Inter-fragment delay range in milliseconds (default 2-10)."
  },
  {
    key: "ech",
    label: "Encrypted Client Hello (ECH)",
    category: "tls",
    level: "basic",
    type: "enum",
    defaultValue: "off",
    options: [
      { value: "off", label: "Off (standard SNI)" },
      { value: "auto", label: "Auto (negotiate ECH via DoH / DNS)" }
    ],
    description: "Encrypt TLS SNI using Cloudflare ECH configs (CLI also accepts base64 ECH configs)."
  },
  {
    key: "ech_dns",
    label: "ECH DoH Resolver",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "https://1.1.1.1/dns-query",
    description: "Custom DNS-over-HTTPS resolver for ECH config lookup."
  },
  {
    key: "ech_domain",
    label: "ECH Outer Domain SNI",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "cloudflare-ech.com",
    description: "Outer SNI domain presented when ECH is active."
  },
  {
    key: "enable_ech_grease",
    label: "ECH GREASE Extension",
    category: "tls",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Send synthetic ECH GREASE when real ECH is not negotiated."
  },
  {
    key: "tls_verify",
    label: "TLS Certificate Verification",
    category: "tls",
    level: "advanced",
    type: "enum",
    defaultValue: "auto",
    options: [
      { value: "auto", label: "Auto (strict for Zero Trust, relaxed for WARP)" },
      { value: "1", label: "Strict (enforce pins and system roots)" },
      { value: "0", label: "Disabled (skip WARP API / pin checks)" }
    ],
    description: "Upstream TLS certificate policy for MASQUE gateways, WARP API, and DoH."
  },
  {
    key: "insecure",
    label: "Skip Root Cert Checks (--insecure)",
    category: "tls",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Skip system root verification for Zero Trust sign-in, bridge fetches, WARP API, and DoH (MASQUE stays pinned)."
  },
  {
    key: "tls13_ciphers",
    label: "TLS 1.3 Cipher Suites",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "TLS_AES_128_GCM_SHA256:...",
    description: "Colon-separated TLS 1.3 cipher list (--tls13-ciphers)."
  },
  {
    key: "tls_ciphers",
    label: "TLS 1.2 Cipher Suites",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ECDHE-ECDSA-AES128-GCM-SHA256",
    description: "Colon-separated TLS 1.2 cipher list (--tls-ciphers)."
  },
  {
    key: "tls_groups",
    label: "TLS Curve Groups",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "X25519:P-256",
    description: "Supported key exchange groups (--tls-groups)."
  },
  {
    key: "tls_key_shares",
    label: "TLS Key Shares",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "X25519",
    description: "Initial key share offers (--tls-key-shares)."
  },
  {
    key: "tls_sigalgs",
    label: "TLS Signature Algorithms",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ecdsa_secp256r1_sha256:...",
    description: "Signature algorithms advertised in ClientHello."
  },
  {
    key: "tls_cert_compression",
    label: "Cert Compression",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "brotli,zlib,zstd",
    description: "TLS certificate compression algorithms."
  },
  {
    key: "tls_alps",
    label: "ALPS Draft",
    category: "tls",
    level: "advanced",
    type: "enum",
    defaultValue: "",
    options: [
      { value: "", label: "Default (automatic)" },
      { value: "new", label: "New draft" },
      { value: "old", label: "Legacy draft" }
    ],
    description: "Application-Layer Protocol Settings extension draft."
  },
  {
    key: "tls_trust_anchors",
    label: "TLS Trust Anchors",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "Path or PEM bundle",
    description: "Custom trust anchor identifiers (--tls-trust-anchors)."
  },
  {
    key: "tls_server_padding",
    label: "ClientHello Padding (bytes)",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "512",
    description: "Pad ClientHello to a fixed size."
  },
  {
    key: "enable_grease_sigalgs",
    label: "GREASE Signature Algorithms",
    category: "tls",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Inject GREASE values into signature algorithms."
  },
  {
    key: "disable_grease",
    label: "Disable TLS GREASE",
    category: "tls",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Omit all GREASE extensions from ClientHello."
  },
  {
    key: "disable_ocsp_stapling",
    label: "Disable OCSP Stapling",
    category: "tls",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Do not request OCSP stapled responses."
  },
  {
    key: "disable_sct",
    label: "Disable Signed Cert Timestamps",
    category: "tls",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Omit Certificate Transparency SCT extension."
  },
  {
    key: "disable_session_ticket",
    label: "Disable Session Tickets",
    category: "tls",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Omit TLS session resumption ticket extension."
  },
  {
    key: "disable_extension_permutation",
    label: "Disable Extension Permutation",
    category: "tls",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Preserve deterministic ClientHello extension order."
  },
  {
    key: "api_address",
    label: "WARP API Address",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "ip:port",
    description: "Override WARP enrollment API IP and port."
  },
  {
    key: "api_host",
    label: "WARP API Host Header",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "api.cloudflareclient.com",
    description: "Override HTTP Host header for WARP API calls."
  },
  {
    key: "api_sni",
    label: "WARP API TLS SNI",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "example.com",
    description: "Override TLS SNI sent to the WARP enrollment API."
  },
  {
    key: "masque_sni",
    label: "MASQUE Gateway SNI",
    category: "tls",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "auto or www.cloudflare.com,cdnjs.cloudflare.com",
    description: "Single SNI, comma-separated SNI list, or 'auto' for MASQUE HTTP/3 and HTTP/2 handshakes."
  },

  // -----------------------------------------------------------------
  // Circumvention (Psiphon & Tor)
  // -----------------------------------------------------------------
  {
    key: "psiphon_mode",
    label: "Psiphon Transport Mode",
    category: "circumvention",
    level: "basic",
    type: "enum",
    defaultValue: "auto",
    options: [
      { value: "auto", label: "Auto (pick best egress)" },
      { value: "cdn", label: "CDN (domain-fronted meek only)" },
      { value: "direct", label: "Direct (no CDN fronting)" }
    ],
    description: "How Psiphon establishes its obfuscated tunnel."
  },
  {
    key: "psiphon_region",
    label: "Psiphon Egress Country",
    category: "circumvention",
    level: "basic",
    type: "string",
    defaultValue: "",
    placeholder: "DE, US, NL, CH (empty = auto)",
    description: "Preferred two-letter country code for Psiphon exit."
  },
  {
    key: "psiphon_bind",
    label: "Psiphon SOCKS5 Bind",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "127.0.0.1:1821",
    description: "Local SOCKS5 listen address for WARP → Psiphon mode."
  },
  {
    key: "psiphon_http",
    label: "Psiphon HTTP Proxy Bind",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "127.0.0.1:1822",
    description: "Optional HTTP proxy listen address for Psiphon."
  },
  {
    key: "psiphon_cdn_ips",
    label: "Psiphon CDN IPs",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "1.2.3.4,5.6.7.8",
    description: "Comma-separated CDN fronting IP overrides."
  },
  {
    key: "psiphon_cdn_sni",
    label: "Psiphon CDN SNI",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "cdn.example.com",
    description: "Custom SNI hostnames for Psiphon CDN fronting."
  },
  {
    key: "psiphon_cdn_sets",
    label: "Psiphon CDN Sets",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "set1,set2",
    description: "Named Psiphon CDN fronting sets."
  },
  {
    key: "psiphon_config",
    label: "Psiphon Config File",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "/path/to/psiphon.json",
    description: "Custom JSON config file (--psiphon-config)."
  },
  {
    key: "psiphon_server_entries",
    label: "Psiphon Server Entries",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "/path/to/entries",
    description: "Custom Psiphon server entries file."
  },
  {
    key: "psiphon_dir",
    label: "Psiphon Data Directory",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "/path/to/dir",
    description: "State directory used by psiphon-tunnel-core."
  },
  {
    key: "psiphon_bin",
    label: "Psiphon Binary Path",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "/path/to/psiphon-tunnel-core",
    description: "Explicit path to psiphon-tunnel-core executable."
  },
  {
    key: "tor_relays",
    label: "Tor Onionoo Relays",
    category: "circumvention",
    level: "basic",
    type: "enum",
    defaultValue: "auto",
    options: [
      { value: "auto", label: "Auto (Onionoo alongside BridgeDB)" },
      { value: "only", label: "Only (Onionoo relays exclusively)" },
      { value: "off", label: "Off (BridgeDB bridges only)" }
    ],
    description: "How Aether discovers Tor entry relays (CLI also accepts a numeric relay count, e.g. 80)."
  },
  {
    key: "tor_relay_ports",
    label: "Tor Relay Ports",
    category: "circumvention",
    level: "basic",
    type: "enum",
    defaultValue: "web",
    options: [
      { value: "web", label: "Web ports only (80 / 443)" },
      { value: "any", label: "Any relay ports" }
    ],
    description: "Restrict Tor relay selection to standard web ports for firewall stealth."
  },
  {
    key: "tor_bridges",
    label: "Tor Bridges",
    category: "circumvention",
    level: "basic",
    type: "enum",
    defaultValue: "",
    options: [
      { value: "", label: "Auto (try plain Tor, fall back to bridges)" },
      { value: "on", label: "Always use bridges" },
      { value: "off", label: "Never use bridges" }
    ],
    description: "Bridge policy for Tor bootstrap."
  },
  {
    key: "tor_country",
    label: "Tor Bridge Country",
    category: "circumvention",
    level: "basic",
    type: "string",
    defaultValue: "",
    placeholder: "e.g. ir",
    description: "Country code hint for automatic bridge selection (AETHER_TOR_COUNTRY)."
  },
  {
    key: "tor_bind",
    label: "Tor SOCKS5 Bind",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "127.0.0.1:1820",
    description: "Local SOCKS5 listen address for WARP → Tor mode."
  },
  {
    key: "tor_http",
    label: "Tor HTTP Proxy Bind",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "127.0.0.1:1823",
    description: "Optional HTTP proxy listen address for Tor."
  },
  {
    key: "tor_bridge",
    label: "Custom Bridge Line",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "obfs4 1.2.3.4:443 ...",
    description: "Explicit Tor bridge line passed via --tor-bridge."
  },
  {
    key: "tor_bridge_file",
    label: "Tor Bridge File",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "/path/to/bridges.txt",
    description: "File containing Tor bridge lines (--tor-bridge-file)."
  },
  {
    key: "tor_pt",
    label: "Pluggable Transport Binary",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "[name=]/path/to/lyrebird",
    description: "Custom Tor pluggable transport binary."
  },
  {
    key: "tor_pt_dir",
    label: "Pluggable Transport Directory",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "/path/to/pt",
    description: "Directory containing Tor pluggable transport binaries."
  },
  {
    key: "tor_dir",
    label: "Tor Data Directory",
    category: "circumvention",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "/path/to/tor-data",
    description: "Persistent Tor consensus and state directory."
  },

  // -----------------------------------------------------------------
  // Zero Trust
  // -----------------------------------------------------------------
  {
    key: "team",
    label: "Team Organization Slug",
    category: "zerotrust",
    level: "basic",
    type: "string",
    defaultValue: "",
    placeholder: "my-org",
    description: "Cloudflare Zero Trust organization slug (<slug>.cloudflareaccess.com)."
  },
  {
    key: "gateway",
    label: "Gateway Inspection",
    category: "zerotrust",
    level: "basic",
    type: "boolean",
    defaultValue: false,
    description: "Route HTTP(S) traffic through your Zero Trust Gateway policies."
  },
  {
    key: "access_id",
    label: "Service Token ID",
    category: "zerotrust",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "CF-Access-Client-Id",
    description: "Cloudflare Access service token ID (passed via environment)."
  },
  {
    key: "access_secret",
    label: "Service Token Secret",
    category: "zerotrust",
    level: "advanced",
    type: "password",
    defaultValue: "",
    placeholder: "CF-Access-Client-Secret",
    description: "Cloudflare Access service token secret (never logged or passed in argv)."
  },
  {
    key: "access_token",
    label: "Enrollment Token (JWT)",
    category: "zerotrust",
    level: "advanced",
    type: "password",
    defaultValue: "",
    placeholder: "eyJhbGciOi...",
    description: "Ephemeral Zero Trust enrollment JWT."
  },
  {
    key: "access_email",
    label: "Enrollment Email",
    category: "zerotrust",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "user@example.com",
    description: "Identity email bound to the Zero Trust enrollment session."
  },

  // -----------------------------------------------------------------
  // System Routing (Zeptun TUN) — rendered exclusively in the Routing tab
  // -----------------------------------------------------------------
  {
    key: "sysroute_preset",
    label: "Network Profile",
    category: "routing",
    section: "profile",
    level: "basic",
    type: "enum",
    defaultValue: "desktop",
    options: [
      { value: "desktop", label: "Desktop (balanced throughput & offload)" },
      { value: "mobile", label: "Mobile (battery-conscious, lower MTU)" },
      { value: "server", label: "Server (max throughput, minimal logs)" }
    ],
    description: "Pre-tuned buffer and queue profile for the Zeptun engine."
  },
  {
    key: "sysroute_mtu",
    label: "TUN Interface MTU",
    category: "routing",
    section: "profile",
    level: "basic",
    type: "number",
    defaultValue: 1500,
    placeholder: "1500",
    description: "MTU for zeptun0 (1500 standard; try 1420 or 1280 on fragmented links)."
  },
  {
    key: "sysroute_ipv6",
    label: "Route IPv6 Through TUN",
    category: "routing",
    section: "profile",
    level: "basic",
    type: "boolean",
    defaultValue: false,
    description: "Carry IPv6 traffic over TUN. When off, strict routing blocks IPv6 leaks."
  },
  {
    key: "sysroute_strict_route",
    label: "Strict Routing (Leak Protection)",
    category: "routing",
    section: "profile",
    level: "basic",
    type: "boolean",
    defaultValue: true,
    description: "Block unproxied address families instead of letting them bypass the tunnel."
  },
  {
    key: "sysroute_persistent",
    label: "Persistent Auto-Start",
    category: "routing",
    section: "profile",
    level: "basic",
    type: "boolean",
    defaultValue: false,
    description: "Automatically re-enable system routing whenever Aether connects."
  },
  {
    key: "sysroute_dns_mode",
    label: "DNS Mode",
    category: "routing",
    section: "dns",
    level: "basic",
    type: "enum",
    defaultValue: "systemd_resolved",
    options: [
      { value: "systemd_resolved", label: "systemd-resolved (~. default route)" },
      { value: "hijack", label: "Hijack (capture port 53 into tunnel)" },
      { value: "off", label: "Off (leave system DNS untouched)" }
    ],
    description: "How system DNS queries are routed to prevent ISP poisoning."
  },
  {
    key: "sysroute_dns_servers",
    label: "In-Tunnel DNS Servers",
    category: "routing",
    section: "dns",
    level: "basic",
    type: "string",
    defaultValue: "1.1.1.1, 8.8.8.8",
    placeholder: "1.1.1.1, 8.8.8.8",
    description: "Upstream DNS resolvers reached through the tunnel."
  },
  {
    key: "sysroute_fake_ip",
    label: "Fake-IP Resolution",
    category: "routing",
    section: "dns",
    level: "basic",
    type: "boolean",
    defaultValue: false,
    description: "Resolve domains remotely via SOCKS5 using synthetic IPs (recommended for Tor/Psiphon)."
  },
  {
    key: "sysroute_dns_hijack",
    label: "Hijack Outbound Port 53",
    category: "routing",
    section: "dns",
    level: "advanced",
    type: "boolean",
    defaultValue: true,
    description: "Capture direct UDP/TCP port 53 queries to any destination IP."
  },
  {
    key: "sysroute_udp_mode",
    label: "UDP Carrier",
    category: "routing",
    section: "stack",
    level: "basic",
    type: "enum",
    defaultValue: "udp",
    options: [
      { value: "udp", label: "Native UDP (SOCKS5 UDP ASSOCIATE)" },
      { value: "tcp", label: "UDP over TCP (framed over control stream)" },
      { value: "off", label: "Disabled: TCP only (recommended for Tor / Psiphon)" }
    ],
    description: "How UDP packets entering zeptun0 are forwarded through SOCKS5."
  },
  {
    key: "sysroute_stack_mode",
    label: "TCP/IP Stack Mode",
    category: "routing",
    section: "stack",
    level: "advanced",
    type: "enum",
    defaultValue: "userspace",
    options: [
      { value: "userspace", label: "Userspace (full userspace stack)" },
      { value: "hybrid", label: "Hybrid (kernel + userspace)" },
      { value: "system", label: "System (kernel NAT stack)" }
    ],
    description: "TCP/IP stack used to terminate packets from the TUN device."
  },
  {
    key: "sysroute_congestion",
    label: "TCP Congestion Control",
    category: "routing",
    section: "stack",
    level: "advanced",
    type: "enum",
    defaultValue: "cubic",
    options: [
      { value: "cubic", label: "Cubic (default)" },
      { value: "newreno", label: "NewReno" }
    ],
    description: "Congestion control algorithm on proxied TCP streams."
  },
  {
    key: "sysroute_auto_redirect",
    label: "Kernel TCP Redirect (nftables)",
    category: "routing",
    section: "stack",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Accelerate TCP via nftables netlink, bypassing TUN overhead."
  },
  {
    key: "sysroute_tcp_fastopen",
    label: "TCP Fast Open (TFO)",
    category: "routing",
    section: "stack",
    level: "advanced",
    type: "boolean",
    defaultValue: false,
    description: "Enable TFO on upstream proxy sockets."
  },
  {
    key: "sysroute_offload",
    label: "Hardware Offloads (TSO/USO)",
    category: "routing",
    section: "stack",
    level: "advanced",
    type: "boolean",
    defaultValue: true,
    description: "Enable virtio-net, TSO/USO, and checksum offload on the TUN device."
  },
  {
    key: "sysroute_io_backend",
    label: "Async I/O Backend",
    category: "routing",
    section: "stack",
    level: "advanced",
    type: "enum",
    defaultValue: "auto",
    options: [
      { value: "auto", label: "Auto (io_uring if available, else epoll)" },
      { value: "io_uring", label: "io_uring" },
      { value: "epoll", label: "epoll" }
    ],
    description: "Linux async I/O interface used by Zeptun."
  },
  {
    key: "sysroute_exclude",
    label: "Excluded Subnets (CIDRs)",
    category: "routing",
    section: "engine",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "192.168.1.0/24, 10.0.0.0/8",
    description: "Extra CIDRs bypassed off the tunnel (LAN & core endpoints are always excluded)."
  },
  {
    key: "sysroute_exclude_uids",
    label: "Excluded Linux UIDs",
    category: "routing",
    section: "engine",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "1001, 1005-1010",
    description: "Local UIDs or UID ranges kept off the tunnel."
  },
  {
    key: "sysroute_log_level",
    label: "Zeptun Log Level",
    category: "routing",
    section: "engine",
    level: "advanced",
    type: "enum",
    defaultValue: "warn",
    options: [
      { value: "err", label: "Error" },
      { value: "warn", label: "Warn" },
      { value: "info", label: "Info" },
      { value: "debug", label: "Debug" }
    ],
    description: "Verbosity written to ~/.local/share/omarchy-aether/zeptun.log."
  },
  {
    key: "zeptun_bin",
    label: "Zeptun Binary Path",
    category: "routing",
    section: "engine",
    level: "advanced",
    type: "string",
    defaultValue: "",
    placeholder: "Auto-discover",
    description: "Override Zeptun path (empty = auto-discover managed binary or $PATH)."
  }
];

var _schemaByKey = null;
function _ensureSchemaIndex() {
  if (_schemaByKey) return;
  _schemaByKey = {};
  for (var i = 0; i < SCHEMA.length; i++) {
    _schemaByKey[SCHEMA[i].key] = SCHEMA[i];
  }
}

function getSchemaItem(key) {
  _ensureSchemaIndex();
  return _schemaByKey[key] || null;
}

// Settings shown in the Settings tab (Routing settings live in the Routing tab).
function settingsTabCount() {
  var n = 0;
  for (var i = 0; i < SCHEMA.length; i++) {
    if (SCHEMA[i].category !== "routing") n++;
  }
  return n;
}

function defaultConfigMap() {
  var cfg = {};
  for (var i = 0; i < SCHEMA.length; i++) {
    cfg[SCHEMA[i].key] = SCHEMA[i].defaultValue;
  }
  cfg.sysroute_enabled = false;
  return cfg;
}

function parseStatus(rawJson) {
  var cfg = defaultConfigMap();
  var base = {
    plugin_version: "2.3.0",
    installed: false,
    binary: "",
    binary_version: "",
    core_pinned_version: "v2.5.0",
    core_update_available: false,
    has_cap_net_admin: false,
    running: false,
    process_alive: false,
    pid: "",
    tunnel_established: false,
    connectivity_verified: false,
    connection_state: "disconnected",
    state_detail: "",
    connection_error: "",
    active_peer: "",
    active_opener: "",
    active_nat64: "",
    connected: false,
    ip: "",
    colo: "",
    loc: "",
    warp: "",
    latency_ms: 0,
    traffic_up: "",
    traffic_down: "",
    uptime: "",
    proxy_port: 1819,
    http_proxy_port: 0,
    discovered_cores: [],
    has_access_id: false,
    has_access_secret: false,
    has_access_token: false,
    team_enrolled: false,
    enrolled_teams: [],
    zeptun_state: "DISABLED",
    zeptun_available: false,
    zeptun_binary: "",
    zeptun_version: "",
    zeptun_pinned_version: "v1.1.3",
    zeptun_update_available: false,
    zeptun_pid: "",
    zeptun_tun: "zeptun0",
    zeptun_has_cap_net_admin: false,
    zeptun_retries: 0,
    zeptun_uptime_s: 0,
    zeptun_error: "",
    aether_in_cgroup: false,
    zeptun_cgroup_isolation: false,
    sysroute_enabled: false,
    sysroute_egress: "",
    sysroute_egress_kind: "warp",
    sysroute_tor_psiphon_warning: "",
    config: cfg
  };

  if (!rawJson || typeof rawJson !== "string") return null;

  var parsed;
  try {
    parsed = JSON.parse(rawJson);
  } catch (e) {
    return null;
  }
  if (!parsed || typeof parsed !== "object" || typeof parsed.installed !== "boolean") return null;

  // Populate config map from SCHEMA
  for (var i = 0; i < SCHEMA.length; i++) {
    var item = SCHEMA[i];
    var rawVal;
    if (item.key === "ip") rawVal = parsed.ip_mode !== undefined ? parsed.ip_mode : parsed.ip;
    else if (item.key === "mark") rawVal = parsed.mark_enabled !== undefined ? parsed.mark_enabled : parsed.mark;
    else if (item.key === "stats") rawVal = parsed.stats_enabled !== undefined ? parsed.stats_enabled : parsed.stats;
    else if (item.key === "socks_port") rawVal = parsed.socks_port !== undefined ? parsed.socks_port : parsed.proxy_port;
    else if (item.key === "api_address") rawVal = parsed.api_address !== undefined ? parsed.api_address : parsed.enroll_address;
    else rawVal = parsed[item.key];

    if (item.type === "boolean") {
      cfg[item.key] = rawVal === true || rawVal === "1" || rawVal === 1;
    } else if (item.type === "number") {
      var num = Number(rawVal);
      cfg[item.key] = (rawVal !== undefined && rawVal !== null && rawVal !== "" && isFinite(num)) ? num : item.defaultValue;
    } else if (item.type === "password") {
      cfg[item.key] = "";
    } else {
      cfg[item.key] = (rawVal !== undefined && rawVal !== null) ? String(rawVal) : String(item.defaultValue);
    }
  }
  cfg.sysroute_enabled = parsed.sysroute_enabled === true;

  base.plugin_version = String(parsed.plugin_version || base.plugin_version);
  base.installed = parsed.installed === true;
  base.binary = String(parsed.binary || "");
  base.binary_version = String(parsed.binary_version || "");
  base.core_pinned_version = String(parsed.core_pinned_version || base.core_pinned_version);
  base.core_update_available = parsed.core_update_available === true;
  base.has_cap_net_admin = parsed.has_cap_net_admin === true;
  base.running = parsed.running === true;
  base.process_alive = parsed.process_alive !== undefined ? parsed.process_alive === true : base.running;
  base.pid = String(parsed.pid || "");
  base.tunnel_established = parsed.tunnel_established !== undefined ? parsed.tunnel_established === true : (parsed.connected === true);
  base.connectivity_verified = parsed.connectivity_verified !== undefined ? parsed.connectivity_verified === true : (parsed.connected === true);
  if (parsed.connection_state !== undefined && parsed.connection_state !== null && String(parsed.connection_state) !== "") {
    base.connection_state = String(parsed.connection_state);
  } else {
    base.connection_state = parsed.connected === true ? "connected" : (base.running ? "handshaking" : "disconnected");
  }
  base.state_detail = String(parsed.state_detail || "");
  base.connection_error = String(parsed.connection_error || "");
  base.active_peer = String(parsed.active_peer || "");
  base.active_opener = String(parsed.active_opener || "");
  base.active_nat64 = String(parsed.active_nat64 || "");
  base.connected = base.connection_state === "connected" || (parsed.connection_state === undefined && parsed.connected === true);
  base.ip = String(parsed.ip || "");
  base.colo = String(parsed.colo || "");
  base.loc = String(parsed.loc || "");
  base.warp = String(parsed.warp || "");
  base.latency_ms = Number(parsed.latency_ms) || 0;
  base.traffic_up = String(parsed.traffic_up || "");
  base.traffic_down = String(parsed.traffic_down || "");
  base.uptime = String(parsed.uptime || "");
  base.proxy_port = Number(cfg.socks_port) || 1819;
  base.http_proxy_port = Number(cfg.http_proxy_port) || 0;
  base.discovered_cores = Array.isArray(parsed.discovered_cores) ? parsed.discovered_cores : [];
  base.has_access_id = parsed.has_access_id === true;
  base.has_access_secret = parsed.has_access_secret === true;
  base.has_access_token = parsed.has_access_token === true;
  base.team_enrolled = parsed.team_enrolled === true;
  base.enrolled_teams = Array.isArray(parsed.enrolled_teams) ? parsed.enrolled_teams : [];
  base.zeptun_state = String(parsed.zeptun_state || "DISABLED");
  base.zeptun_available = parsed.zeptun_available === true;
  base.zeptun_binary = String(parsed.zeptun_binary || "");
  base.zeptun_version = String(parsed.zeptun_version || "");
  base.zeptun_pinned_version = String(parsed.zeptun_pinned_version || base.zeptun_pinned_version);
  base.zeptun_update_available = parsed.zeptun_update_available === true;
  base.zeptun_pid = String(parsed.zeptun_pid || "");
  base.zeptun_tun = String(parsed.zeptun_tun || "zeptun0");
  base.zeptun_has_cap_net_admin = parsed.zeptun_has_cap_net_admin === true;
  base.zeptun_retries = Number(parsed.zeptun_retries) || 0;
  base.zeptun_uptime_s = Number(parsed.zeptun_uptime_s) || 0;
  base.zeptun_error = String(parsed.zeptun_error || "");
  base.aether_in_cgroup = parsed.aether_in_cgroup === true;
  base.zeptun_cgroup_isolation = parsed.zeptun_cgroup_isolation === true;
  base.sysroute_enabled = parsed.sysroute_enabled === true;
  base.sysroute_egress = String(parsed.sysroute_egress || "");
  base.sysroute_egress_kind = String(parsed.sysroute_egress_kind || "warp");
  base.sysroute_tor_psiphon_warning = String(parsed.sysroute_tor_psiphon_warning || "");

  return base;
}

// -----------------------------------------------------------------
// Protocol, Exit Location & Formatting Helpers
// -----------------------------------------------------------------

function isTor(proto) {
  return proto === "tor" || proto === "tor-reverse" || proto === "tor-only";
}

function isPsiphon(proto) {
  return proto === "psiphon" || proto === "psiphon-reverse" || proto === "psiphon-only";
}

function protocolLabel(proto, h2) {
  switch (proto) {
    case "masque":          return h2 ? "MASQUE HTTP/2" : "MASQUE QUIC";
    case "wg":              return "WireGuard";
    case "gool":            return "Gool";
    case "gool-classic":    return "Gool Classic";
    case "mim":             return h2 ? "MIM HTTP/2" : "MIM QUIC";
    case "tor":             return "WARP → Tor";
    case "tor-reverse":     return "Tor → WARP";
    case "tor-only":        return "Tor Only";
    case "psiphon":         return "WARP → Psiphon";
    case "psiphon-reverse": return "Psiphon → WARP";
    case "psiphon-only":    return "Psiphon Only";
    default:                return proto || "MASQUE";
  }
}

function formatColo(colo, loc) {
  if (!colo) return loc ? loc : "Unknown";
  if (loc && loc !== colo) return colo + " (" + loc + ")";
  return colo;
}

function formatDuration(seconds) {
  var s = Math.max(0, Math.floor(Number(seconds) || 0));
  var h = Math.floor(s / 3600);
  var m = Math.floor((s % 3600) / 60);
  var sec = s % 60;
  if (h > 0) return h + "h " + m + "m";
  if (m > 0) return m + "m " + sec + "s";
  return sec + "s";
}

function socksUrl(port) {
  return "socks5h://127.0.0.1:" + (port || 1819);
}

function httpProxyUrl(port) {
  if (!port || port <= 0) return "";
  return "http://127.0.0.1:" + port;
}

function torProxyUrl(bind) {
  if (!bind) return "socks5h://127.0.0.1:1820";
  return bind.indexOf("://") !== -1 ? bind : "socks5h://" + bind;
}

function psiphonProxyUrl(bind) {
  if (!bind) return "socks5h://127.0.0.1:1821";
  return bind.indexOf("://") !== -1 ? bind : "socks5h://" + bind;
}

function exportEnv(port) {
  var u = socksUrl(port);
  return "export all_proxy=" + u + " http_proxy=" + u + " https_proxy=" + u;
}

function curlSnippet(port) {
  return "curl -x " + socksUrl(port) + " https://www.cloudflare.com/cdn-cgi/trace";
}

function tunEgressLabel(kind, addr) {
  var name = kind === "tor" ? "Tor" : kind === "psiphon" ? "Psiphon" : "WARP";
  return name + (addr ? " · " + addr : "");
}

function zeptunStateLabel(state, error, available) {
  switch (state) {
    case "RUNNING":  return "System routing active";
    case "STARTING": return "Starting system routing…";
    case "STOPPING": return "Stopping system routing…";
    case "FAILED":   return "System routing failed" + (error ? ": " + error : "");
    case "STOPPED":  return "System routing stopped";
    default:         return available ? "Ready (not routing)" : "Zeptun unavailable";
  }
}

// -----------------------------------------------------------------
// Authoritative Connection Lifecycle Presentation & Validation
// -----------------------------------------------------------------

function isTransitionalState(state) {
  return state === "starting" || state === "initializing" || state === "scanning"
    || state === "handshaking" || state === "verifying" || state === "reconnecting"
    || state === "stopping";
}

function connectionStateMeta(state, installed, statusLoaded) {
  if (!statusLoaded) {
    return { label: "Checking", tone: "muted", transitional: true, connected: false, error: false };
  }
  if (!installed) {
    return { label: "Core Missing", tone: "fail", transitional: false, connected: false, error: true };
  }
  switch (state) {
    case "connected":
      return { label: "Connected", tone: "ok", transitional: false, connected: true, error: false };
    case "starting":
      return { label: "Starting", tone: "warn", transitional: true, connected: false, error: false };
    case "initializing":
      return { label: "Initializing", tone: "warn", transitional: true, connected: false, error: false };
    case "scanning":
      return { label: "Scanning", tone: "warn", transitional: true, connected: false, error: false };
    case "handshaking":
      return { label: "Handshaking", tone: "warn", transitional: true, connected: false, error: false };
    case "verifying":
      return { label: "Verifying", tone: "accent", transitional: true, connected: false, error: false };
    case "reconnecting":
      return { label: "Reconnecting", tone: "warn", transitional: true, connected: false, error: false };
    case "stopping":
      return { label: "Stopping", tone: "muted", transitional: true, connected: false, error: false };
    case "degraded":
      return { label: "No Traffic", tone: "warn", transitional: false, connected: false, error: true };
    case "failed":
      return { label: "Failed", tone: "fail", transitional: false, connected: false, error: true };
    default:
      return { label: "Disconnected", tone: "muted", transitional: false, connected: false, error: false };
  }
}

function _isValidIp(ip) {
  var s = String(ip || "").trim();
  if (/^([0-9]{1,3}\.){3}[0-9]{1,3}$/.test(s)) {
    var parts = s.split(".");
    for (var i = 0; i < parts.length; i++) {
      var n = Number(parts[i]);
      if (n < 0 || n > 255) return false;
    }
    return true;
  }
  return s.indexOf(":") !== -1 && /^[0-9a-fA-F:]+$/.test(s) && s.indexOf(":::") === -1;
}

function _isValidSocketAddr(raw) {
  var s = String(raw || "").trim();
  var m6 = s.match(/^\[([0-9a-fA-F:]+)\]:([0-9]{1,5})$/);
  if (m6) {
    var p6 = Number(m6[2]);
    return _isValidIp(m6[1]) && p6 >= 1 && p6 <= 65535;
  }
  var m4 = s.match(/^(([0-9]{1,3}\.){3}[0-9]{1,3}):([0-9]{1,5})$/);
  if (m4) {
    var p4 = Number(m4[3]);
    return _isValidIp(m4[1]) && p4 >= 1 && p4 <= 65535;
  }
  return false;
}

function _protocolHasH3Outer(proto) {
  return proto === "masque" || proto === "gool" || proto === "mim" || proto === "tor" || proto === "psiphon";
}

function settingDependencyState(key, cfg) {
  var c = cfg || {};
  var proto = String(c.protocol || "masque");
  var isH2 = c.h2 === true || c.h2 === "1" || c.h2 === 1;
  var ipMode = String(c.ip || "v4");

  if (key === "fragment_size" || key === "fragment_delay") {
    var frag = c.fragment === true || c.fragment === "1" || c.fragment === 1;
    if (!frag) return { enabled: false, reason: "Enable ClientHello Fragmentation first." };
  }
  if (key === "ech_dns" || key === "ech_domain") {
    var ech = String(c.ech || "off");
    if (ech === "" || ech === "off") return { enabled: false, reason: "Set ECH to Auto first." };
  }
  if (key === "handshake_via") {
    if (isH2) return { enabled: false, reason: "Requires HTTP/3; disable MASQUE over HTTP/2." };
    if (!_protocolHasH3Outer(proto)) return { enabled: false, reason: "Requires MASQUE, Gool, MIM, WARP -> Tor, or WARP -> Psiphon." };
    if (ipMode === "v6") return { enabled: false, reason: "Requires IPv4 gateways (not compatible with IPv6-only)." };
  }
  if (key === "opener") {
    if (isH2) return { enabled: false, reason: "Applies to HTTP/3 QUIC handshakes only." };
    if (!_protocolHasH3Outer(proto)) return { enabled: false, reason: "Applies to MASQUE HTTP/3 transports only." };
  }
  if (key === "no_quic_v2") {
    if (isH2 || !_protocolHasH3Outer(proto)) return { enabled: false, reason: "Applies to HTTP/3 QUIC handshakes only." };
    var op = String(c.opener || "auto");
    if (op !== "" && op !== "auto") return { enabled: false, reason: "Only affects Opener when set to Auto." };
  }
  if (key === "nat64") {
    if (proto !== "gool") return { enabled: false, reason: "Applies only to Gool (WireGuard in MASQUE)." };
  }
  if (key === "h2_peer") {
    if (!isH2) return { enabled: false, reason: "Enable MASQUE over HTTP/2 first." };
  }
  if (key === "keepalive" || key === "no_profile_retry") {
    if (proto !== "wg" && proto !== "gool" && proto !== "gool-classic") {
      return { enabled: false, reason: "Applies to WireGuard and Gool protocols." };
    }
  }
  if (key === "stats_secs") {
    var st = c.stats === true || c.stats === "1" || c.stats === 1;
    if (!st) return { enabled: false, reason: "Enable Live Traffic Stats first." };
  }
  if (key === "exit_loc_secs") {
    if (String(c.exit_loc || "").trim() === "") return { enabled: false, reason: "Set an Exit Country Filter first." };
  }
  return { enabled: true, reason: "" };
}

// Client-side validation mirroring bin/lib/config.sh rules for instant inline feedback.
// Returns "" when valid, or a concise human-readable error message.
function validateSetting(key, rawValue, effectiveConfig) {
  var val = rawValue !== undefined && rawValue !== null ? String(rawValue).trim() : "";
  var c = effectiveConfig || {};
  var proto = String(c.protocol || "masque");
  var isH2 = c.h2 === true || c.h2 === "1" || c.h2 === 1;

  if (key === "socks_port") {
    if (!/^[0-9]+$/.test(val) || Number(val) < 1024 || Number(val) > 65535) {
      return "Must be a port number between 1024 and 65535.";
    }
    if (Number(c.http_proxy_port || 0) > 0 && Number(c.http_proxy_port) === Number(val)) {
      return "SOCKS5 port cannot match HTTP CONNECT port.";
    }
  } else if (key === "http_proxy_port") {
    if (!/^[0-9]+$/.test(val) || Number(val) < 0 || Number(val) > 65535) {
      return "Must be 0 (disabled) or a port between 1 and 65535.";
    }
    if (Number(val) > 0 && Number(c.socks_port || 1819) === Number(val)) {
      return "HTTP CONNECT port cannot match SOCKS5 port.";
    }
  } else if (key === "protocol") {
    if (!_protocolHasH3Outer(val) && String(c.handshake_via || "").trim() !== "") {
      return "Clear H3 Handshake Handoff before switching to " + val + ".";
    }
  } else if (key === "bind_host") {
    var bh = val === "" ? "127.0.0.1" : val.replace(/^\[|\]$/g, "");
    if (!_isValidIp(bh)) {
      return "Enter a valid IPv4 or IPv6 address (e.g. 127.0.0.1, 0.0.0.0, ::1).";
    }
  } else if (key === "keepalive") {
    if (!/^[0-9]+$/.test(val) || Number(val) > 86400) {
      return "Must be an integer between 0 and 86400.";
    }
  } else if (key === "sysroute_mtu") {
    if (!/^[0-9]+$/.test(val) || Number(val) < 576 || Number(val) > 65535) {
      return "Must be an integer between 576 and 65535.";
    }
  } else if (key === "tls_server_padding") {
    if (val !== "" && (!/^[0-9]+$/.test(val) || Number(val) > 65535)) {
      return "Must be empty or an integer between 0 and 65535.";
    }
  } else if (key === "validate_secs" || key === "startup_secs" || key === "reconnect_secs" || key === "stats_secs" || key === "exit_loc_secs") {
    if (val !== "" && !/^[0-9]+$/.test(val)) {
      return "Must be empty or a non-negative integer.";
    }
  } else if (key === "upstream") {
    if (val !== "") {
      var m = val.match(/^(socks5|socks5h|http):\/\/.+:([0-9]+)$/);
      if (!m || Number(m[2]) < 1 || Number(m[2]) > 65535) {
        return "Use socks5://, socks5h://, or http:// with host and port (1-65535).";
      }
      var hv = String(c.handshake_via || "").trim();
      if (hv.indexOf("://") !== -1) {
        return "Cannot combine upstream proxy with a proxy URL in handshake_via.";
      }
    }
  } else if (key === "handshake_via") {
    if (val !== "") {
      var isRegion = /^[A-Za-z]{2}$/.test(val);
      var mHv = val.match(/^(socks5|socks5h|http):\/\/.+:([0-9]+)$/);
      var isProxy = Boolean(mHv && Number(mHv[2]) >= 1 && Number(mHv[2]) <= 65535);
      if (!isRegion && !isProxy) {
        return "Use a 2-letter country code (e.g. DE) or a socks5:// / http:// proxy URL.";
      }
      if (isH2) return "Incompatible with MASQUE over HTTP/2 (requires HTTP/3).";
      if (!_protocolHasH3Outer(proto)) return "Requires an HTTP/3 MASQUE outer hop (not " + proto + ").";
      if (String(c.ip || "v4") === "v6") return "Requires IPv4 gateways (incompatible with IPv6-only).";
      if (isProxy && String(c.upstream || "").trim() !== "") {
        return "Proxy handshake_via cannot be combined with upstream proxy.";
      }
    }
  } else if (key === "h2") {
    var wantH2 = rawValue === true || rawValue === "1" || rawValue === 1;
    if (wantH2 && String(c.handshake_via || "").trim() !== "") {
      return "Clear H3 Handshake Handoff before enabling HTTP/2.";
    }
  } else if (key === "ip") {
    if (val === "v6" && String(c.handshake_via || "").trim() !== "") {
      return "Clear H3 Handshake Handoff before switching to IPv6-only.";
    }
  } else if (key === "nat64") {
    if (val !== "" && val.toLowerCase() !== "auto" && val.toLowerCase() !== "off") {
      var nParts = val.split(",");
      for (var ni = 0; ni < nParts.length; ni++) {
        var np = nParts[ni].trim();
        if (!np) return "Remove empty comma-separated entries.";
        if (/^[A-Za-z]{2}$/.test(np)) {
          var cc = np.toUpperCase();
          if (cc !== "NL" && cc !== "GB" && cc !== "FI" && cc !== "US") {
            return "Built-in NAT64 countries are NL, GB, FI, US (or provide an IPv6 /96 prefix).";
          }
        } else if (/^\[?[0-9a-fA-F:]+\]?(\/96)?$/.test(np) && np.indexOf(":") !== -1) {
          var addr6 = np.replace(/\/96$/, "").replace(/^\[|\]$/g, "");
          if (!_isValidIp(addr6)) return "Invalid IPv6 /96 prefix: " + np;
        } else {
          return "Use auto, off, NL/GB/FI/US, or IPv6 /96 prefix.";
        }
      }
    }
  } else if (key === "masque_sni") {
    if (val !== "" && val.toLowerCase() !== "auto") {
      var sParts = val.split(",");
      for (var si = 0; si < sParts.length; si++) {
        var sp = sParts[si].trim();
        if (!sp) return "Remove empty comma-separated hostname.";
        if (sp.toLowerCase() === "auto") return "'auto' cannot be mixed with explicit hostnames.";
        if (!/^[A-Za-z0-9.-]+$/.test(sp) || sp.startsWith(".") || sp.endsWith(".") || sp.indexOf("..") !== -1) {
          return "Invalid SNI hostname: " + sp;
        }
      }
    }
  } else if (key === "tor_bind" || key === "tor_http" || key === "psiphon_bind" || key === "psiphon_http") {
    if (val !== "" && !_isValidSocketAddr(val)) {
      return "Use ip:port or [ipv6]:port (e.g. 127.0.0.1:1820).";
    }
  } else if (key === "team") {
    if (val !== "" && normalizeTeamName(val) === "") {
      return "Use a valid team slug (letters, numbers, hyphens, underscores).";
    }
  } else if (key === "extra_args") {
    if (/\$\(|`|[;|&]/.test(val)) {
      return "Shell metacharacters (;, |, &, backticks, $()) are disallowed.";
    }
  }
  return "";
}

// Validate all staged draft keys plus cross-option coupled keys against the
// merged effective config. Returns { key: errorMessage } for every failing key.
function collectDraftErrors(draftValues, effectiveConfig) {
  var errors = {};
  if (!draftValues || typeof draftValues !== "object") return errors;
  var keys = Object.keys(draftValues);
  if (keys.length === 0) return errors;

  var checkSet = {};
  for (var i = 0; i < keys.length; i++) checkSet[keys[i]] = true;
  var coupled = ["handshake_via", "h2", "protocol", "ip", "upstream", "socks_port", "http_proxy_port"];
  for (var j = 0; j < coupled.length; j++) checkSet[coupled[j]] = true;

  var eff = effectiveConfig || {};
  for (var k in checkSet) {
    var val = Object.prototype.hasOwnProperty.call(draftValues, k) ? draftValues[k] : eff[k];
    var err = validateSetting(k, val, eff);
    if (err !== "") errors[k] = err;
  }
  return errors;
}

// Short human-readable preview of staged setting labels (e.g. "Opener, NAT64 Exit +2 more").
function formatDraftSummary(draftKeys) {
  if (!draftKeys || draftKeys.length === 0) return "";
  var labels = [];
  for (var i = 0; i < draftKeys.length && i < 3; i++) {
    var item = getSchemaItem(draftKeys[i]);
    labels.push(item ? item.label : draftKeys[i]);
  }
  var extra = draftKeys.length - labels.length;
  return labels.join(", ") + (extra > 0 ? (" +" + extra + " more") : "");
}

// Whether a given SettingsTab category currently has any unsaved draft keys.
function categoryHasDraft(categoryId, draftValues) {
  if (!draftValues || typeof draftValues !== "object") return false;
  var keys = Object.keys(draftValues);
  for (var i = 0; i < keys.length; i++) {
    var item = getSchemaItem(keys[i]);
    if (!item || item.category === "routing") continue;
    if (categoryId === "all" || categoryId === "modified" || item.category === categoryId) return true;
  }
  return false;
}

// -----------------------------------------------------------------
// Zero Trust Enrollment Helpers (matching aether/src/zerotrust.rs)
// -----------------------------------------------------------------

function normalizeTeamName(raw) {
  var v = String(raw || "").trim().toLowerCase();
  if (!v) return "";
  v = v.replace(/^https?:\/\//, "");
  v = v.split("/")[0];
  if (v.endsWith(".cloudflareaccess.com")) {
    v = v.slice(0, -".cloudflareaccess.com".length);
  }
  v = v.replace(/\.+$/, "");
  return /^[a-z0-9_-]+$/.test(v) ? v : "";
}

function zeroTrustLoginUrl(rawTeam) {
  var norm = normalizeTeamName(rawTeam);
  return norm ? ("https://" + norm + ".cloudflareaccess.com/warp") : "";
}

function parseZeroTrustPromptLine(line) {
  var clean = cleanLogLines(line).trim();
  if (clean.indexOf("[zerotrust] login-code-needed") === 0) {
    var attemptMatch = clean.match(/\battempt=(\d+)/);
    var emailMatch = clean.match(/\bemail=(\S+)/);
    return {
      attempt: attemptMatch ? (Number(attemptMatch[1]) || 1) : 1,
      email: emailMatch ? emailMatch[1] : ""
    };
  }
  var ttyFirst = clean.match(/^A login code was emailed to\s+(\S+)\.?$/i);
  if (ttyFirst) {
    return { attempt: 1, email: ttyFirst[1].replace(/\.$/, "") };
  }
  var ttyRetry = clean.match(/That code was not accepted\.\s*Enter the code emailed to\s+(\S+)\s+again/i);
  if (ttyRetry) {
    return { attempt: 2, email: ttyRetry[1] };
  }
  return null;
}

function parseZeroTrustProgressLine(line) {
  var clean = cleanLogLines(line);
  if (/opening the device enrolment page/i.test(clean)) return "Opening Cloudflare Zero Trust enrolment page…";
  if (/asking cloudflare to email a login code/i.test(clean)) return "Requesting one-time login code by email…";
  if (/waiting for the login code/i.test(clean)) return "Waiting for email verification code…";
  if (/that code was not accepted/i.test(clean)) return "That code was not accepted. Try entering it again.";
  if (/signed in to team/i.test(clean)) return "Verified! Registering device with Cloudflare…";
  if (/using the access token supplied/i.test(clean)) return "Using supplied JWT token to enroll device…";
  if (/for a device enrolment token using the service token/i.test(clean)) return "Authenticating with service token…";
  if (/enrolling this device into the Zero Trust/i.test(clean)) return "Enrolling device into Zero Trust organization…";
  if (/enrolling MASQUE key/i.test(clean)) return "Enrolling MASQUE device certificate…";
  if (/warp enabled for device/i.test(clean)) return "WARP enabled! Saving organization identity…";
  if (/provisioned and saved/i.test(clean)) return "Enrollment saved!";
  return "";
}

// Validate all staged draft keys plus cross-option coupled keys against the
// merged effective config. Returns { key: errorMessage } for every failing key.
function collectDraftErrors(draftValues, effectiveConfig) {
  var errors = {};
  if (!draftValues || typeof draftValues !== "object") return errors;
  var keys = Object.keys(draftValues);
  if (keys.length === 0) return errors;

  var checkSet = {};
  for (var i = 0; i < keys.length; i++) checkSet[keys[i]] = true;
  var coupled = ["handshake_via", "h2", "protocol", "ip", "upstream", "socks_port", "http_proxy_port"];
  for (var j = 0; j < coupled.length; j++) checkSet[coupled[j]] = true;

  var eff = effectiveConfig || {};
  for (var k in checkSet) {
    var val = Object.prototype.hasOwnProperty.call(draftValues, k) ? draftValues[k] : eff[k];
    var err = validateSetting(k, val, eff);
    if (err !== "") errors[k] = err;
  }
  return errors;
}

// Short human-readable preview of staged setting labels (e.g. "Opener, NAT64 Exit +2 more").
function formatDraftSummary(draftKeys) {
  if (!draftKeys || draftKeys.length === 0) return "";
  var labels = [];
  for (var i = 0; i < draftKeys.length && i < 3; i++) {
    var item = getSchemaItem(draftKeys[i]);
    labels.push(item ? item.label : draftKeys[i]);
  }
  var extra = draftKeys.length - labels.length;
  return labels.join(", ") + (extra > 0 ? (" +" + extra + " more") : "");
}

// Whether a given SettingsTab category currently has any unsaved draft keys.
function categoryHasDraft(categoryId, draftValues) {
  if (!draftValues || typeof draftValues !== "object") return false;
  var keys = Object.keys(draftValues);
  for (var i = 0; i < keys.length; i++) {
    var item = getSchemaItem(keys[i]);
    if (!item || item.category === "routing") continue;
    if (categoryId === "all" || categoryId === "modified" || item.category === categoryId) return true;
  }
  return false;
}

function extractZeroTrustError(rawOutput) {
  var cleaned = cleanLogLines(rawOutput || "");
  var lines = cleaned.split("\n").map(function(l) { return l.trim(); }).filter(Boolean);
  var best = "";
  for (var i = lines.length - 1; i >= 0; i--) {
    var l = lines[i];
    if (/error|failed|refused|not accepted|expired|not a jwt|does not offer|cannot|denied|invalid|required/i.test(l)) {
      best = l;
      break;
    }
  }
  if (!best && lines.length > 0) best = lines[lines.length - 1];
  // Strip common Rust env_logger / Error prefixes for crisp display
  best = best.replace(/^\[[^\]]+\]\s*/, "").replace(/^Error:\s*/i, "").replace(/^API error:\s*/i, "").trim();
  return best || "Zero Trust enrollment failed. Check Core Logs for details.";
}

var COUNTRY_METADATA = {
  "":   { flag: "🌐", name: "Worldwide" },
  "US": { flag: "🇺🇸", name: "United States" },
  "DE": { flag: "🇩🇪", name: "Germany" },
  "NL": { flag: "🇳🇱", name: "Netherlands" },
  "SE": { flag: "🇸🇪", name: "Sweden" },
  "GB": { flag: "🇬🇧", name: "United Kingdom" },
  "CH": { flag: "🇨🇭", name: "Switzerland" },
  "FR": { flag: "🇫🇷", name: "France" },
  "CA": { flag: "🇨🇦", name: "Canada" },
  "JP": { flag: "🇯🇵", name: "Japan" },
  "SG": { flag: "🇸🇬", name: "Singapore" },
  "FI": { flag: "🇫🇮", name: "Finland" },
  "PL": { flag: "🇵🇱", name: "Poland" },
  "AT": { flag: "🇦🇹", name: "Austria" },
  "IT": { flag: "🇮🇹", name: "Italy" },
  "ES": { flag: "🇪🇸", name: "Spain" },
  "TR": { flag: "🇹🇷", name: "Turkey" },
  "AU": { flag: "🇦🇺", name: "Australia" },
  "IR": { flag: "🇮🇷", name: "Iran" },
  "RU": { flag: "🇷🇺", name: "Russia" },
  "AZ": { flag: "🇦🇿", name: "Azerbaijan" }
};

var EXIT_PRESET_OPTIONS = [
  { value: "",          label: "🌐 Worldwide (Any)",             description: "Fastest available edge" },
  { value: "DE,SE,NL",  label: "🇪🇺 Safe EU (DE, SE, NL)",        description: "Germany, Sweden, or Netherlands" },
  { value: "!IR,AZ,RU", label: "🚫 Non-Censored (!IR, AZ, RU)",  description: "Exclude IR, AZ, RU colos" },
  { value: "US",        label: "🇺🇸 United States (US)" },
  { value: "DE",        label: "🇩🇪 Germany (DE)" },
  { value: "NL",        label: "🇳🇱 Netherlands (NL)" },
  { value: "SE",        label: "🇸🇪 Sweden (SE)" },
  { value: "GB",        label: "🇬🇧 United Kingdom (GB)" },
  { value: "CH",        label: "🇨🇭 Switzerland (CH)" },
  { value: "FR",        label: "🇫🇷 France (FR)" },
  { value: "CA",        label: "🇨🇦 Canada (CA)" },
  { value: "JP",        label: "🇯🇵 Japan (JP)" },
  { value: "SG",        label: "🇸🇬 Singapore (SG)" },
  { value: "FI",        label: "🇫🇮 Finland (FI)" },
  { value: "PL",        label: "🇵🇱 Poland (PL)" },
  { value: "AT",        label: "🇦🇹 Austria (AT)" },
  { value: "IT",        label: "🇮🇹 Italy (IT)" },
  { value: "ES",        label: "🇪🇸 Spain (ES)" },
  { value: "AU",        label: "🇦🇺 Australia (AU)" }
];

function getCountryFlag(code) {
  if (!code) return "🌐";
  var c = String(code).trim().toUpperCase();
  if (COUNTRY_METADATA[c]) return COUNTRY_METADATA[c].flag;
  if (c.length === 2 && /^[A-Z]{2}$/.test(c)) {
    return String.fromCodePoint(0x1F1E6 - 65 + c.charCodeAt(0), 0x1F1E6 - 65 + c.charCodeAt(1));
  }
  if (c.charAt(0) === "!") return "🚫";
  return "🚩";
}

function getCountryName(code) {
  if (!code) return "Worldwide";
  var c = String(code).trim().toUpperCase();
  if (COUNTRY_METADATA[c]) return COUNTRY_METADATA[c].name;
  if (c.charAt(0) === "!") return "Excluding " + c.substring(1);
  return c;
}

function isPresetExitLoc(spec) {
  if (!spec) return true;
  for (var i = 0; i < EXIT_PRESET_OPTIONS.length; i++) {
    if (EXIT_PRESET_OPTIONS[i].value === spec) return true;
  }
  return false;
}

function formatExitLocWithFlag(spec) {
  if (!spec || String(spec).trim() === "") return "🌐 Worldwide";
  var s = String(spec).trim();
  if (s.charAt(0) === "!") {
    var blocked = s.substring(1).split(",").map(function(item) {
      var t = item.trim().toUpperCase();
      return t ? (getCountryFlag(t) + " " + t) : "";
    }).filter(Boolean).join(" ");
    return "🚫 Blocked: " + (blocked || s.substring(1));
  }
  if (s.indexOf(",") !== -1) {
    return s.split(",").map(function(item) {
      var t = item.trim().toUpperCase();
      return t ? (getCountryFlag(t) + " " + t) : "";
    }).filter(Boolean).join(" ");
  }
  var upper = s.toUpperCase();
  return getCountryFlag(upper) + " " + getCountryName(upper) + " (" + upper + ")";
}

function buildExitOptions(currentSpec) {
  var opts = [];
  if (currentSpec && !isPresetExitLoc(currentSpec)) {
    opts.push({ value: currentSpec, label: formatExitLocWithFlag(currentSpec), description: "Custom filter" });
  }
  for (var i = 0; i < EXIT_PRESET_OPTIONS.length; i++) {
    opts.push(EXIT_PRESET_OPTIONS[i]);
  }
  return opts;
}

// -----------------------------------------------------------------
// Plain-Text Log Parsing (Theme-Adaptive, No RichText HTML)
// -----------------------------------------------------------------

function cleanLogLines(rawText) {
  if (!rawText) return "";
  return String(rawText).replace(/\x1B\[[0-9;]*[mK]/g, "");
}

function parseLogLines(rawText, filterQuery, minSeverity) {
  var cleaned = cleanLogLines(rawText);
  if (!cleaned) return [];
  var q = String(filterQuery || "").trim().toLowerCase();
  var sev = String(minSeverity || "all");
  var lines = cleaned.split("\n");
  var out = [];

  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    if (!line) continue;
    if (q !== "" && line.toLowerCase().indexOf(q) === -1) continue;

    var level = "normal";
    if (/error|failed|fatal|abort|cannot|denied|refused/i.test(line)) {
      level = "error";
    } else if (/warn|warning|retry|dropping|cooldown|stall|reconnecting|400/i.test(line)) {
      level = "warn";
    } else if (/connected|warp=on|success|accepted|handshake complete|listening|tunnel validated|gool ready|masque-in-masque ready|moved to this line|is ready|bootstrapped 100%/i.test(line)) {
      level = "ok";
    } else if (/^\[plugin\]|launching|psiphon|tor|exit-loc|aether::stats|\[=\] up |handoff|nat64/i.test(line)) {
      level = "info";
    } else if (/^\[\d{4}-\d{2}-\d{2}/.test(line)) {
      level = "muted";
    }
    if (sev === "error" && level !== "error") continue;
    if (sev === "warn" && level !== "error" && level !== "warn") continue;
    out.push({ text: line, level: level });
  }
  return out;
}

// -----------------------------------------------------------------
// Doctor JSON Parsing & Report Formatting
// -----------------------------------------------------------------

function parseDoctorJson(rawJson) {
  if (!rawJson || typeof rawJson !== "string") return null;
  try {
    var d = JSON.parse(rawJson);
    if (!d || typeof d !== "object" || !d.aether) return null;
    return d;
  } catch (e) {
    return null;
  }
}

function buildDoctorCards(data) {
  if (!data) return [];
  var a = data.aether || {};
  var z = data.zeptun || {};
  var h = data.helpers || {};
  var r = data.routing || {};

  var coreOk = !!a.binary;
  var coreRunning = !!a.running;
  var cState = a.connection_state
    ? String(a.connection_state)
    : (coreRunning ? (String(r.probe || "") === "success" ? "connected" : "handshaking") : "disconnected");
  var coreStatus = !coreOk ? "fail"
    : (cState === "connected" ? "ok"
      : (cState === "failed" ? "fail"
        : (coreRunning ? "warn" : "muted")));
  var coreDetail = !coreOk
    ? "Binary not found"
    : ((a.version || "Installed") + " · " + cState.toUpperCase()
        + (coreRunning && a.pid ? (" (PID " + a.pid + ")") : "")
        + " · " + (a.bind_addr || ("127.0.0.1:" + (a.socks_port || 1819)))
        + " (" + (a.socks_port_status || "free") + ")"
        + (a.active_peer ? (" · peer " + a.active_peer) : ""));

  var zInstalled = !!z.binary;
  var zStatus = !zInstalled ? "muted" : (z.running ? "ok" : (z.state === "FAILED" ? "fail" : (z.cap_net_admin ? "ok" : "warn")));
  var zDetail = !zInstalled
    ? "Not installed (optional)"
    : ((z.version || "Installed") + " · " + (z.state || "DISABLED")
        + " · " + (z.cap_net_admin ? "CAP_NET_ADMIN ok" : "Missing CAP_NET_ADMIN")
        + (z.cgroup_isolation ? " · Cgroup guard active" : ""));

  var ptOk = String(h.lyrebird || "").indexOf("ok") === 0 && String(h.psiphon_tunnel_core || "").indexOf("ok") === 0;
  var ptAny = String(h.lyrebird || "").indexOf("ok") === 0 || String(h.psiphon_tunnel_core || "").indexOf("ok") === 0;
  var ptStatus = ptOk ? "ok" : (ptAny ? "warn" : "muted");
  var ptDetail = "Lyrebird: " + (String(h.lyrebird || "").indexOf("ok") === 0 ? "ready" : "missing")
    + " · Psiphon: " + (String(h.psiphon_tunnel_core || "").indexOf("ok") === 0 ? "ready" : "missing");

  var probe = String(r.probe || "not checked");
  var routeStatus = probe === "success" ? "ok" : (probe === "failed" ? "fail" : (r.warning ? "warn" : "muted"));
  var routeDetail = (r.protocol || "masque") + " · " + (r.egress_kind || "warp")
    + " (" + (r.egress_addr || "") + ") · probe: " + probe;

  return [
    { title: "Aether Core", status: coreStatus, detail: coreDetail, sub: a.binary || "" },
    { title: "Zeptun TUN Engine", status: zStatus, detail: zDetail, sub: z.binary || "" },
    { title: "PT Helpers", status: ptStatus, detail: ptDetail, sub: "" },
    { title: "Egress & Probe", status: routeStatus, detail: routeDetail, sub: r.warning || "" }
  ];
}

function formatDoctorText(data, commandPreview) {
  var lines = [];
  if (commandPreview) {
    lines.push("=== AETHER COMMAND ===");
    lines.push(commandPreview);
    lines.push("");
  }
  if (!data) return lines.join("\n");
  var cards = buildDoctorCards(data);
  lines.push("=== AETHER SYSTEM DOCTOR ===");
  for (var i = 0; i < cards.length; i++) {
    var c = cards[i];
    lines.push("[" + c.status.toUpperCase() + "] " + c.title + ": " + c.detail);
    if (c.sub) lines.push("    " + c.sub);
  }
  return lines.join("\n");
}

// -----------------------------------------------------------------
// Presets, Modified Detection & Search Engine
// -----------------------------------------------------------------

var PRESETS = {
  "default": {
    id: "default",
    name: "Default",
    description: "MASQUE over QUIC with balanced scan, STUN+QUICv2 opener, and firewall obfuscation.",
    settings: {
      protocol: "masque",
      h2: false,
      handshake_via: "",
      opener: "auto",
      nat64: "auto",
      scan: "balanced",
      noize: "firewall",
      fragment: false,
      fragment_size: "8-16",
      fragment_delay: "2-10",
      ech: "off",
      ip: "v4",
      insecure: false
    }
  },
  "stealth": {
    id: "stealth",
    name: "Stealth",
    description: "MASQUE HTTP/2 with ClientHello fragmentation, ECH auto, and ECH GREASE.",
    settings: {
      protocol: "masque",
      h2: true,
      handshake_via: "",
      scan: "balanced",
      noize: "firewall",
      fragment: true,
      fragment_size: "8-16",
      fragment_delay: "2-10",
      ech: "auto",
      enable_ech_grease: true
    }
  },
  "speed": {
    id: "speed",
    name: "Speed",
    description: "MASQUE QUIC with turbo scan, light noise, auto opener, and native UDP.",
    settings: {
      protocol: "masque",
      h2: false,
      scan: "turbo",
      noize: "light",
      opener: "auto",
      fragment: false,
      sysroute_udp_mode: "udp",
      sysroute_congestion: "cubic"
    }
  },
  "tor_multihop": {
    id: "tor_multihop",
    name: "Tor",
    description: "WARP → Tor multi-hop using Onionoo relays on web ports.",
    settings: {
      protocol: "tor",
      tor_relays: "auto",
      tor_relay_ports: "web",
      tor_bridges: ""
    }
  },
  "psiphon_bypass": {
    id: "psiphon_bypass",
    name: "Psiphon",
    description: "WARP → Psiphon circumvention with automatic fronting.",
    settings: {
      protocol: "psiphon",
      psiphon_mode: "auto",
      psiphon_region: ""
    }
  }
};

function getSettingValue(configMap, key) {
  if (!configMap) return undefined;
  return configMap[key];
}

function isSettingModified(key, val, hasSecret) {
  var item = getSchemaItem(key);
  if (!item) return false;
  if (item.type === "password") return Boolean(hasSecret);

  var def = item.defaultValue;
  if (item.type === "boolean") {
    var bVal = (val === true || val === "1" || val === 1 || val === "true");
    var bDef = (def === true || def === "1" || def === 1 || def === "true");
    return bVal !== bDef;
  }
  if (item.type === "number") {
    var nVal = (val === undefined || val === null || val === "") ? 0 : Number(val);
    var nDef = (def === undefined || def === null || def === "") ? 0 : Number(def);
    if (!isFinite(nVal)) nVal = 0;
    if (!isFinite(nDef)) nDef = 0;
    return nVal !== nDef;
  }

  // Normalize equivalent empty/default enums
  if (key === "opener" && (val === "" || val === "auto") && def === "auto") return false;
  if (key === "nat64" && (val === "" || val === "auto") && def === "auto") return false;
  if (key === "masque_sni" && (val === "" || val === "auto") && def === "") return false;
  if (key === "bind_host" && (val === "" || val === "127.0.0.1") && def === "127.0.0.1") return false;
  if (key === "tor_relays" && (val === "" || val === "auto") && def === "auto") return false;
  if (key === "tor_relay_ports" && (val === "" || val === "web") && def === "web") return false;
  if (key === "psiphon_mode" && (val === "" || val === "auto") && def === "auto") return false;
  if (key === "ech" && (val === "" || val === "off") && def === "off") return false;
  if (key === "tls_verify" && (val === "" || val === "auto") && def === "auto") return false;
  if (key === "sysroute_dns_mode" && (val === "" || val === "systemd_resolved") && def === "systemd_resolved") return false;
  if (key === "sysroute_stack_mode" && (val === "" || val === "userspace") && def === "userspace") return false;
  if (key === "sysroute_io_backend" && (val === "" || val === "auto") && def === "auto") return false;

  var sVal = val !== undefined && val !== null ? String(val).trim() : "";
  var sDef = def !== undefined && def !== null ? String(def).trim() : "";
  return sVal !== sDef;
}

function countModifiedSettings(configMap, secretsFlags, excludeRouting) {
  if (!configMap) return 0;
  var count = 0;
  for (var i = 0; i < SCHEMA.length; i++) {
    var item = SCHEMA[i];
    if (excludeRouting && item.category === "routing") continue;
    var hasSec = (item.type === "password" && secretsFlags) ? Boolean(secretsFlags["has_" + item.key]) : false;
    if (isSettingModified(item.key, configMap[item.key], hasSec)) count++;
  }
  return count;
}

function detectActivePreset(configMap) {
  if (!configMap) return "";
  var order = ["default", "stealth", "speed", "tor_multihop", "psiphon_bypass"];
  for (var i = 0; i < order.length; i++) {
    var id = order[i];
    var p = PRESETS[id];
    var match = true;
    for (var k in p.settings) {
      var expected = p.settings[k];
      var actual = configMap[k];
      if (typeof expected === "boolean") {
        if (Boolean(actual) !== expected) { match = false; break; }
      } else {
        if (String(actual !== undefined && actual !== null ? actual : "") !== String(expected)) {
          match = false;
          break;
        }
      }
    }
    if (match) return id;
  }
  return "";
}

// Validate all staged draft keys plus cross-option coupled keys against the
// merged effective config. Returns { key: errorMessage } for every failing key.
function collectDraftErrors(draftValues, effectiveConfig) {
  var errors = {};
  if (!draftValues || typeof draftValues !== "object") return errors;
  var keys = Object.keys(draftValues);
  if (keys.length === 0) return errors;

  var checkSet = {};
  for (var i = 0; i < keys.length; i++) checkSet[keys[i]] = true;
  var coupled = ["handshake_via", "h2", "protocol", "ip", "upstream", "socks_port", "http_proxy_port"];
  for (var j = 0; j < coupled.length; j++) checkSet[coupled[j]] = true;

  var eff = effectiveConfig || {};
  for (var k in checkSet) {
    var val = Object.prototype.hasOwnProperty.call(draftValues, k) ? draftValues[k] : eff[k];
    var err = validateSetting(k, val, eff);
    if (err !== "") errors[k] = err;
  }
  return errors;
}

// Short human-readable preview of staged setting labels (e.g. "Opener, NAT64 Exit +2 more").
function formatDraftSummary(draftKeys) {
  if (!draftKeys || draftKeys.length === 0) return "";
  var labels = [];
  for (var i = 0; i < draftKeys.length && i < 3; i++) {
    var item = getSchemaItem(draftKeys[i]);
    labels.push(item ? item.label : draftKeys[i]);
  }
  var extra = draftKeys.length - labels.length;
  return labels.join(", ") + (extra > 0 ? (" +" + extra + " more") : "");
}

// Whether a given SettingsTab category currently has any unsaved draft keys.
function categoryHasDraft(categoryId, draftValues) {
  if (!draftValues || typeof draftValues !== "object") return false;
  var keys = Object.keys(draftValues);
  for (var i = 0; i < keys.length; i++) {
    var item = getSchemaItem(keys[i]);
    if (!item || item.category === "routing") continue;
    if (categoryId === "all" || categoryId === "modified" || item.category === categoryId) return true;
  }
  return false;
}

function getPresetDescription(id) {
  return (id && PRESETS[id]) ? PRESETS[id].description : "Custom configuration with user-tuned settings.";
}

function _corpus(item) {
  var parts = [item.key, item.key.replace(/_/g, " "), item.label, item.description || "", item.category || ""];
  if (item.options) {
    for (var i = 0; i < item.options.length; i++) {
      var o = item.options[i];
      parts.push(typeof o === "object" ? (o.value + " " + o.label) : String(o));
    }
  }
  return parts.join(" ").toLowerCase();
}

function matchesQuery(item, query) {
  var q = String(query || "").trim().toLowerCase();
  if (q === "") return true;
  var text = _corpus(item);
  if (text.indexOf(q) !== -1) return true;
  var tokens = q.split(/[\s,+/]+/).filter(Boolean);
  for (var i = 0; i < tokens.length; i++) {
    if (text.indexOf(tokens[i]) === -1) return false;
  }
  return true;
}

function _score(item, query) {
  var q = query.toLowerCase();
  var key = item.key.toLowerCase();
  var label = item.label.toLowerCase();
  if (key === q) return 1000;
  if (label === q) return 900;
  if (key.indexOf(q) === 0) return 800;
  if (label.indexOf(q) === 0) return 700;
  if (key.indexOf(q) !== -1) return 600;
  if (label.indexOf(q) !== -1) return 500;
  return 100;
}

// Filter schema entries for Settings tab or Routing sections.
// When searchQuery is non-empty, both basic and advanced settings are searched
// automatically so users never hit empty results due to Advanced being toggled off.
function filterSchema(searchQuery, category, showAdvanced, configMap, secretsFlags, includeRouting) {
  var query = String(searchQuery || "").trim();
  var searching = query !== "";
  var onlyModified = category === "modified";
  var out = [];

  for (var i = 0; i < SCHEMA.length; i++) {
    var item = SCHEMA[i];
    if (!includeRouting && item.category === "routing") continue;
    if (includeRouting && category === "routing" && item.category !== "routing") continue;

    if (!searching && !onlyModified && !showAdvanced && item.level === "advanced") continue;

    if (onlyModified) {
      var hasSec = (item.type === "password" && secretsFlags) ? Boolean(secretsFlags["has_" + item.key]) : false;
      if (!isSettingModified(item.key, configMap ? configMap[item.key] : undefined, hasSec)) continue;
    } else if (!searching && category && category !== "all" && item.category !== category) {
      continue;
    }

    if (searching && !matchesQuery(item, query)) continue;
    out.push(item);
  }

  if (searching) {
    out.sort(function(a, b) { return _score(b, query) - _score(a, query); });
  }
  return out;
}

function routingSectionItems(sectionName, showAdvanced) {
  var out = [];
  for (var i = 0; i < SCHEMA.length; i++) {
    var item = SCHEMA[i];
    if (item.category !== "routing" || item.section !== sectionName) continue;
    if (!showAdvanced && item.level === "advanced") continue;
    out.push(item);
  }
  return out;
}
