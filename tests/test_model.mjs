#!/usr/bin/env node
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");

// Load QML JS library (.pragma library stripped for Node VM evaluation)
const modelSource = fs
  .readFileSync(path.join(repoRoot, "Model.js"), "utf8")
  .replace(/^\s*\.pragma\s+library\s*\n/, "");

const Model = {};
vm.runInNewContext(
  modelSource +
    "\nObject.assign(exports, { SCHEMA, PRESETS, getSchemaItem, settingsTabCount, defaultConfigMap, parseStatus, isTor, isPsiphon, protocolLabel, formatColo, formatDuration, buildExitOptions, isPresetExitLoc, formatExitLocWithFlag, cleanLogLines, parseLogLines, parseDoctorJson, buildDoctorCards, formatDoctorText, isSettingModified, countModifiedSettings, detectActivePreset, filterSchema, routingSectionItems, normalizeTeamName, zeroTrustLoginUrl, parseZeroTrustPromptLine, parseZeroTrustProgressLine, extractZeroTrustError, connectionStateMeta, isTransitionalState, settingDependencyState, validateSetting, collectDraftErrors, formatDraftSummary, categoryHasDraft });",
  { exports: Model }
);

let passed = 0;
function test(name, fn) {
  fn();
  passed++;
}

// 1. Schema parity with bin/lib/config.sh
test("every Model.SCHEMA key exists in bin/lib/config.sh", () => {
  const cfgSh = fs.readFileSync(path.join(repoRoot, "bin/lib/config.sh"), "utf8");
  const shKeys = new Set();
  for (const match of cfgSh.matchAll(/^\s*"([a-z0-9_]+)\|/gm)) {
    shKeys.add(match[1]);
  }
  for (const item of Model.SCHEMA) {
    assert.ok(shKeys.has(item.key), `Model.SCHEMA key '${item.key}' missing in bin/lib/config.sh`);
  }
});

// 2. Default config has 0 modified settings
test("default config reports 0 modified settings and detects default preset", () => {
  const cfg = Model.defaultConfigMap();
  assert.equal(Model.countModifiedSettings(cfg, {}, false), 0);
  assert.equal(Model.detectActivePreset(cfg), "default");
});

// 3. parseStatus returns null on empty / malformed JSON so live state is never clobbered
test("parseStatus returns null on invalid JSON", () => {
  assert.equal(Model.parseStatus("{not-json"), null);
  assert.equal(Model.parseStatus(""), null);
  assert.equal(Model.parseStatus("{}"), null);
});

// 4. parseStatus normalizes backend JSON fields into config map
test("parseStatus maps aliases and redacts secrets", () => {
  const raw = JSON.stringify({
    installed: true,
    running: true,
    connected: true,
    ip: "104.28.1.1",
    colo: "FRA",
    loc: "DE",
    ip_mode: "dual",
    mark_enabled: true,
    stats_enabled: false,
    proxy_port: 2080,
    has_access_secret: true,
    access_secret: "should-never-echo"
  });
  const d = Model.parseStatus(raw);
  assert.equal(d.connected, true);
  assert.equal(d.config.ip, "dual");
  assert.equal(d.config.mark, true);
  assert.equal(d.config.stats, false);
  assert.equal(d.config.socks_port, 2080);
  assert.equal(d.config.access_secret, "");
  assert.equal(d.has_access_secret, true);
  assert.equal(Model.isSettingModified("access_secret", "", true), true);
});

// 5. Search searches across BOTH Basic & Advanced AND all Settings categories
test("filterSchema searches across categories and advanced settings when querying", () => {
  const cfg = Model.defaultConfigMap();
  const hits = Model.filterSchema("ech_grease", "zerotrust", false, cfg, {}, false);
  assert.ok(hits.some((h) => h.key === "enable_ech_grease"));
  // Routing items stay out of Settings tab
  const routingHits = Model.filterSchema("mtu", "all", true, cfg, {}, false);
  assert.equal(routingHits.length, 0);
});

// 6. Routing sections cover all routing schema items
test("routingSectionItems covers every routing schema entry", () => {
  const allRouting = Model.SCHEMA.filter((s) => s.category === "routing");
  const bySections = ["profile", "dns", "stack", "engine"].flatMap((sec) =>
    Model.routingSectionItems(sec, true)
  );
  assert.equal(bySections.length, allRouting.length);
});

// 7. Plain-text log parsing strips ANSI and classifies severity without HTML
test("parseLogLines strips ANSI, filters, and classifies levels", () => {
  const raw = [
    "\x1b[32m[2026-01-01] handshake complete\x1b[0m",
    "WARN: retrying endpoint",
    "ERROR: connection refused <img src=x onerror=alert(1)>",
    "[plugin] Launching aether"
  ].join("\n");
  const all = Model.parseLogLines(raw, "");
  assert.equal(all.length, 4);
  assert.equal(all[0].level, "ok");
  assert.equal(all[1].level, "warn");
  assert.equal(all[2].level, "error");
  assert.ok(all[2].text.includes("<img"), "kept raw plain text for Text.PlainText");
  assert.equal(all[3].level, "info");

  const filtered = Model.parseLogLines(raw, "refused");
  assert.equal(filtered.length, 1);
});

// 8. Doctor JSON card builder
test("buildDoctorCards structures health checks cleanly", () => {
  const cards = Model.buildDoctorCards({
    aether: { binary: "/bin/aether", version: "aether 2.4.0", running: true, pid: "123", socks_port: 1819, socks_port_status: "bound" },
    zeptun: { binary: "", state: "DISABLED", cap_net_admin: false },
    helpers: { lyrebird: "ok (/bin/lyrebird)", psiphon_tunnel_core: "ok (/bin/psiphon)" },
    routing: { protocol: "masque", egress_kind: "warp", egress_addr: "127.0.0.1:1819", probe: "success", warning: "" }
  });
  assert.equal(cards.length, 4);
  assert.equal(cards[0].status, "ok");
  assert.equal(cards[1].status, "muted");
  assert.equal(cards[2].status, "ok");
  assert.equal(cards[3].status, "ok");
});

// 9. i18n/en.json is valid JSON
test("i18n/en.json parses cleanly", () => {
  const raw = fs.readFileSync(path.join(repoRoot, "i18n/en.json"), "utf8");
  const parsed = JSON.parse(raw);
  assert.equal(parsed["hero.title"], "Aether");
  assert.equal(typeof parsed["settings.modifiedCount"], "object");
  assert.equal(typeof parsed["zerotrust.sendCode"], "string");
});

// 10. Zero Trust helpers match Aether's zerotrust.rs contract
test("Zero Trust team normalization, OTP marker parsing, and error extraction", () => {
  assert.equal(Model.normalizeTeamName("https://My-Team.cloudflareaccess.com/warp"), "my-team");
  assert.equal(Model.normalizeTeamName("acme_org"), "acme_org");
  assert.equal(Model.normalizeTeamName("bad team!"), "");
  assert.equal(Model.zeroTrustLoginUrl("My-Team"), "https://my-team.cloudflareaccess.com/warp");

  const p1 = Model.parseZeroTrustPromptLine("[zerotrust] login-code-needed attempt=1 email=alice@acme.com");
  assert.equal(p1.attempt, 1);
  assert.equal(p1.email, "alice@acme.com");
  const p2 = Model.parseZeroTrustPromptLine("\x1b[32m[zerotrust] login-code-needed attempt=2 email=bob@corp.io\x1b[0m");
  assert.equal(p2.attempt, 2);
  assert.equal(p2.email, "bob@corp.io");
  assert.equal(Model.parseZeroTrustPromptLine("[*] opening the device enrolment page"), null);

  assert.ok(Model.parseZeroTrustProgressLine("[*] asking cloudflare to email a login code").length > 0);
  assert.ok(Model.extractZeroTrustError("[ERROR] API error: team acme does not offer an email one-time code").includes("does not offer"));

  const status = Model.parseStatus(JSON.stringify({
    installed: true,
    team_enrolled: true,
    enrolled_teams: ["acme", "corp"]
  }));
  assert.equal(status.team_enrolled, true);
  assert.deepEqual(Array.from(status.enrolled_teams), ["acme", "corp"]);
});

// 11. Aether v2.5.0 schema, validation, dependencies, and connection-state presentation
test("v2.5.0 settings validation and cross-option compatibility", () => {
  const base = Model.defaultConfigMap();
  assert.equal(Model.validateSetting("handshake_via", "DE", base), "");
  assert.equal(Model.validateSetting("handshake_via", "socks5://127.0.0.1:1080", base), "");
  assert.notEqual(Model.validateSetting("handshake_via", "invalid!", base), "");
  assert.notEqual(Model.validateSetting("handshake_via", "DE", { ...base, h2: true }), "");
  assert.notEqual(Model.validateSetting("handshake_via", "DE", { ...base, ip: "v6" }), "");
  assert.notEqual(Model.validateSetting("handshake_via", "DE", { ...base, protocol: "wg" }), "");
  assert.notEqual(Model.validateSetting("handshake_via", "socks5://127.0.0.1:1080", { ...base, upstream: "socks5://127.0.0.1:9050" }), "");

  assert.equal(Model.validateSetting("nat64", "auto", base), "");
  assert.equal(Model.validateSetting("nat64", "NL,GB", base), "");
  assert.equal(Model.validateSetting("nat64", "2a00:1098:2b::1:0:0/96", base), "");
  assert.notEqual(Model.validateSetting("nat64", "IR", base), "");

  assert.equal(Model.validateSetting("masque_sni", "www.cloudflare.com,cdnjs.cloudflare.com", base), "");
  assert.notEqual(Model.validateSetting("masque_sni", "auto,www.cloudflare.com", base), "");
  assert.notEqual(Model.validateSetting("masque_sni", "www.cloudflare.com,", base), "");

  assert.equal(Model.validateSetting("bind_host", "0.0.0.0", base), "");
  assert.notEqual(Model.validateSetting("bind_host", "999.1.1.1", base), "");

  assert.equal(Model.settingDependencyState("nat64", { ...base, protocol: "masque" }).enabled, false);
  assert.equal(Model.settingDependencyState("nat64", { ...base, protocol: "gool" }).enabled, true);
  assert.equal(Model.settingDependencyState("handshake_via", { ...base, h2: true }).enabled, false);
  assert.equal(Model.settingDependencyState("fragment_size", { ...base, fragment: false }).enabled, false);
  assert.equal(Model.settingDependencyState("fragment_size", { ...base, fragment: true }).enabled, true);
});

test("authoritative connection-state parsing and severity log filtering", () => {
  const s = Model.parseStatus(JSON.stringify({
    installed: true,
    running: true,
    process_alive: true,
    tunnel_established: false,
    connectivity_verified: false,
    connection_state: "scanning",
    state_detail: "Scanning Cloudflare gateways...",
    active_peer: "162.159.198.1:443",
    connected: false
  }));
  assert.equal(s.connection_state, "scanning");
  assert.equal(s.connected, false);
  assert.equal(s.process_alive, true);
  assert.equal(s.tunnel_established, false);
  assert.equal(Model.isTransitionalState(s.connection_state), true);
  assert.equal(Model.connectionStateMeta("scanning", true, true).label, "Scanning");
  assert.equal(Model.connectionStateMeta("failed", true, true).tone, "fail");
  assert.equal(Model.connectionStateMeta("connected", true, true).connected, true);

  const logs = "INFO ok\nWARN reconnecting after 400\nERROR fatal bind failure";
  assert.equal(Model.parseLogLines(logs, "", "all").length, 3);
  assert.equal(Model.parseLogLines(logs, "", "warn").length, 2);
  assert.equal(Model.parseLogLines(logs, "", "error").length, 1);
});

test("draft validation, summary formatting, and category draft detection", () => {
  const base = Model.defaultConfigMap();
  // Cross-option conflict: switching protocol to wg while handshake_via is already DE
  const effConflict = { ...base, handshake_via: "DE", protocol: "wg" };
  const errs = Model.collectDraftErrors({ protocol: "wg" }, effConflict);
  assert.ok(errs.protocol && errs.protocol.length > 0, "protocol error reported");
  assert.ok(errs.handshake_via && errs.handshake_via.length > 0, "coupled handshake_via error reported");

  // Port collision between socks_port and http_proxy_port
  const effPort = { ...base, socks_port: 1819, http_proxy_port: 1819 };
  const portErrs = Model.collectDraftErrors({ http_proxy_port: "1819" }, effPort);
  assert.ok(portErrs.http_proxy_port && portErrs.http_proxy_port.length > 0, "port collision caught");

  // Valid multi-key draft
  const effValid = { ...base, opener: "stun", nat64: "NL,GB" };
  assert.equal(Object.keys(Model.collectDraftErrors({ opener: "stun", nat64: "NL,GB" }, effValid)).length, 0);

  // Summary formatting & categoryHasDraft
  assert.equal(Model.formatDraftSummary(["opener", "nat64"]), "HTTP/3 Opener Packet, Gool NAT64 Exit");
  assert.equal(
    Model.formatDraftSummary(["opener", "nat64", "scan", "noize"]),
    "HTTP/3 Opener Packet, Gool NAT64 Exit, Scan Strategy +1 more"
  );
  assert.equal(Model.categoryHasDraft("core", { opener: "stun" }), true);
  assert.equal(Model.categoryHasDraft("network", { opener: "stun" }), false);
  assert.equal(Model.categoryHasDraft("all", { opener: "stun" }), true);
  assert.equal(Model.categoryHasDraft("all", { sysroute_mtu: "1420" }), false);
});

console.log(`test_model.mjs: ${passed} passed, 0 failed`);
