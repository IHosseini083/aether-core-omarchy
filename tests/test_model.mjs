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
    "\nObject.assign(exports, { SCHEMA, PRESETS, getSchemaItem, settingsTabCount, defaultConfigMap, parseStatus, isTor, isPsiphon, protocolLabel, formatColo, formatDuration, buildExitOptions, isPresetExitLoc, formatExitLocWithFlag, cleanLogLines, parseLogLines, parseDoctorJson, buildDoctorCards, formatDoctorText, isSettingModified, countModifiedSettings, detectActivePreset, filterSchema, routingSectionItems });",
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

// 3. parseStatus handles empty / malformed JSON gracefully
test("parseStatus returns safe defaults on invalid JSON", () => {
  const d = Model.parseStatus("{not-json");
  assert.equal(d.installed, false);
  assert.equal(d.config.protocol, "masque");
  assert.equal(d.config.socks_port, 1819);
  assert.equal(d.config.stats, true);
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

// 5. Search searches across BOTH Basic & Advanced even when showAdvanced=false
test("filterSchema finds advanced settings when searching with showAdvanced=false", () => {
  const cfg = Model.defaultConfigMap();
  const hits = Model.filterSchema("ech_grease", "all", false, cfg, {}, false);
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
});

console.log(`test_model.mjs: ${passed} passed, 0 failed`);
