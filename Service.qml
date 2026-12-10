import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

Item {
  id: root

  // Visibility & view state fed from Panel so background polling stays quiet.
  property bool panelOpen: false
  property bool logsActive: false

  // Core status & metrics
  property bool statusLoaded: false
  property string pluginVersion: "2.2.0"
  property bool installed: false
  property string binary: ""
  property string binaryVersion: ""
  property string corePinnedVersion: "v2.4.0"
  property bool coreUpdateAvailable: false
  property bool hasCapNetAdmin: false
  property var discoveredCores: []
  property bool running: false
  property string pid: ""
  property bool connected: false

  property string ip: ""
  property string colo: ""
  property string loc: ""
  property string warp: ""
  property int latency: 0
  property string trafficUp: ""
  property string trafficDown: ""
  property string uptime: ""
  property int proxyPort: 1819
  property int httpProxyPort: 0

  // Secret presence flags (values are never read back into QML)
  property bool hasAccessId: false
  property bool hasAccessSecret: false
  property bool hasAccessToken: false

  // Zero Trust enrollment state (kept on Service so OTP sessions survive panel close/reopen)
  property bool teamEnrolled: false
  property var enrolledTeams: []
  property string enrollState: "idle" // "idle" | "starting" | "awaiting_code" | "verifying" | "success" | "error"
  property string enrollTeam: ""
  property string enrollMethod: "email" // "email" | "token" | "service"
  property string enrollEmail: ""
  property int enrollAttempt: 0
  property int enrollSecondsLeft: 0
  property string enrollMessage: ""
  property string enrollError: ""
  property bool enrollNeedsBrowserFallback: false

  // Reactive canonical config dictionary (keys match Model.SCHEMA)
  property var config: Model.defaultConfigMap()
  property int configRevision: 0

  // Frequently bound convenience aliases
  readonly property string protocol: String(config.protocol || "masque")
  readonly property bool h2: config.h2 === true
  readonly property string scan: String(config.scan || "balanced")
  readonly property string noize: String(config.noize || "firewall")
  readonly property string exitLoc: String(config.exit_loc || "")
  readonly property string psiphonRegion: String(config.psiphon_region || "")
  readonly property string psiphonBind: String(config.psiphon_bind || "")
  readonly property string torRelays: String(config.tor_relays || "auto")
  readonly property string torBind: String(config.tor_bind || "")
  readonly property string team: String(config.team || "")
  readonly property string accessEmail: String(config.access_email || "")
  readonly property string accessId: String(config.access_id || "")

  // Zeptun TUN engine status
  property string zeptunState: "DISABLED"
  property bool zeptunAvailable: false
  property string zeptunBinary: ""
  property string zeptunVersion: ""
  property string zeptunPinnedVersion: "v1.1.3"
  property bool zeptunUpdateAvailable: false
  property string zeptunPid: ""
  property string zeptunTun: "zeptun0"
  property bool zeptunHasCapNetAdmin: false
  property int zeptunRetries: 0
  property int zeptunUptimeSeconds: 0
  property string zeptunError: ""
  property bool aetherInCgroup: false
  property bool zeptunCgroupIsolation: false
  property bool sysrouteEnabled: false
  property string sysrouteEgress: ""
  property string sysrouteEgressKind: "warp"
  property string sysrouteTorPsiphonWarning: ""

  // Logs & Diagnostics
  property string logsText: ""
  property string zeptunLogsText: ""
  property string logsView: "aether" // "aether" | "zeptun"
  property bool autoTailLogs: true
  property string commandPreview: ""
  property bool commandRunning: false
  property var doctorData: null
  property string doctorText: ""
  property bool doctorRunning: false

  // Operation state
  property bool refreshing: false
  property bool fetchingLogs: false
  property bool installing: false
  property bool actionInProgress: false
  property string actionStatus: ""
  property string lastError: ""

  // Resolve ctl relative to this plugin directory so dev checkouts and
  // installed copies both invoke their own bin/aether-ctl.
  readonly property string ctlPath: {
    var resolved = String(Qt.resolvedUrl("bin/aether-ctl")).replace(/^file:\/\//, "")
    return resolved !== "" ? resolved : (Quickshell.env("HOME") + "/.config/omarchy/plugins/cluvex.aether/bin/aether-ctl")
  }

  readonly property var secretFlags: ({
    has_access_id: hasAccessId,
    has_access_secret: hasAccessSecret,
    has_access_token: hasAccessToken
  })

  readonly property string protocolDisplay: Model.protocolLabel(protocol, h2)
  readonly property string statusSummary: {
    if (!statusLoaded) return "Checking status…"
    if (!installed) return "Aether core not found"
    if (!running) return "Disconnected"
    if (!connected) return "Connecting (" + protocolDisplay + ")…"
    return protocolDisplay + " · " + Model.formatColo(colo, loc) + (zeptunState === "RUNNING" ? " · TUN" : "")
  }
  readonly property string zeptunStatusSummary: Model.zeptunStateLabel(zeptunState, zeptunError, zeptunAvailable)

  function settingValue(key) {
    return config ? config[key] : undefined
  }

  function hasSecret(key) {
    return Boolean(secretFlags["has_" + key])
  }

  // -----------------------------------------------------------------
  // Refresh & Logs (generation-guarded so late replies cannot clobber)
  // -----------------------------------------------------------------
  // Bounded output accumulation cap (256 KiB) so runaway subprocess stdout/stderr
  // cannot exhaust shell memory.
  readonly property int _maxOutputBytes: 262144
  property int _statusGen: 0
  property int _inFlightStatusGen: 0
  property string _statusOutput: ""
  property string _logsOutput: ""
  property string _zeptunLogsOutput: ""
  property string _actionOutput: ""
  property string _installOutput: ""
  property string _commandOutput: ""
  property string _doctorOutput: ""
  property string _enrollOutput: ""
  property string _enrollStderr: ""
  property bool _enrollCanceled: false
  property var _actionQueue: []

  function _appendBounded(current, chunk, withNewline) {
    if (current.length >= _maxOutputBytes) return current
    var next = current + (withNewline && current !== "" ? "\n" : "") + chunk
    return next.length > _maxOutputBytes ? next.substring(0, _maxOutputBytes) : next
  }

  function clearFeedback() {
    actionStatus = ""
    lastError = ""
  }

  function refresh(forceFresh) {
    if (statusProcess.running) {
      if (forceFresh) {
        // Bump generation so the in-flight response is discarded and
        // immediately schedule a fresh poll once it exits.
        _statusGen++
        _pendingFreshRefresh = true
      }
      return
    }
    refreshing = true
    _statusGen++
    _inFlightStatusGen = _statusGen
    _statusOutput = ""
    var modeArg = forceFresh ? "--fresh" : (panelOpen ? "" : "--fast")
    statusProcess.command = modeArg !== "" ? [ctlPath, "status", modeArg] : [ctlPath, "status"]
    statusProcess.running = true
  }
  property bool _pendingFreshRefresh: false

  function fetchLogs() {
    if (logsView === "zeptun") {
      if (zeptunLogsProcess.running) return
      fetchingLogs = true
      _zeptunLogsOutput = ""
      zeptunLogsProcess.command = [ctlPath, "zeptun-logs", "120"]
      zeptunLogsProcess.running = true
      return
    }
    if (logsProcess.running) return
    fetchingLogs = true
    _logsOutput = ""
    logsProcess.command = [ctlPath, "logs", "120"]
    logsProcess.running = true
  }

  function setLogsView(view) {
    if (logsView === view) return
    logsView = view
    fetchLogs()
  }

  // -----------------------------------------------------------------
  // Queued Actions — rapid clicks and multi-setting updates never drop
  // -----------------------------------------------------------------
  function runAction(args, statusMsg) {
    if (actionProcess.running) {
      if (_actionQueue.length < 16) {
        _actionQueue.push({ args: args, statusMsg: statusMsg })
      }
      return
    }
    _startAction(args, statusMsg)
  }

  function _startAction(args, statusMsg) {
    actionInProgress = true
    actionStatus = statusMsg || "Applying…"
    lastError = ""
    _actionOutput = ""
    var cmd = [ctlPath]
    for (var i = 0; i < args.length; i++) cmd.push(String(args[i]))
    actionProcess.command = cmd
    actionProcess.running = true
  }

  function _drainActionQueue() {
    if (_actionQueue.length === 0) return false
    var next = _actionQueue.shift()
    _startAction(next.args, next.statusMsg)
    return true
  }

  // High-level actions
  function toggleAether() { runAction(["toggle"], running ? "Disconnecting…" : "Connecting…") }
  function startAether() { runAction(["start"], "Starting tunnel…") }
  function stopAether() { runAction(["stop"], "Stopping tunnel…") }
  function restartAether() { runAction(["restart"], "Restarting tunnel…") }

  function systemRouteStart() { runAction(["system-route", "start"], "Starting system routing…") }
  function systemRouteStop() { runAction(["system-route", "stop"], "Stopping system routing…") }
  function systemRouteRestart() { runAction(["system-route", "restart"], "Restarting system routing…") }
  function toggleSystemRoute() {
    if (zeptunState === "RUNNING" || zeptunState === "STARTING") systemRouteStop()
    else systemRouteStart()
  }

  function setConfig(key, value) {
    runAction(["set", String(key), String(value)], "Updating " + key + "…")
  }

  function setMany(pairsObj, statusMsg) {
    var args = ["set-many"]
    for (var k in pairsObj) {
      args.push(k + "=" + String(pairsObj[k]))
    }
    if (args.length <= 1) return
    runAction(args, statusMsg || "Updating settings…")
  }

  function setProtocol(proto, useH2) {
    runAction(["set-protocol", String(proto), useH2 ? "1" : "0"], "Switching transport…")
  }

  function resetConfig(key) { runAction(["reset", String(key)], "Resetting " + key + "…") }
  function resetAllConfig() { runAction(["reset", "all"], "Resetting settings to defaults…") }
  function applyPreset(presetId) { runAction(["preset", String(presetId)], "Applying preset…") }
  function setCore(path) { runAction(["set", "bin", String(path)], "Activating core…") }
  function removeCore(path) { runAction(path ? ["remove-core", String(path)] : ["remove-core"], "Removing core…") }
  function installZeptun() { runAction(["zeptun-install"], "Downloading Zeptun " + zeptunPinnedVersion + "…") }
  function updateZeptun() { installZeptun() }
  function removeZeptun(path) {
    runAction(path && path !== "zeptun" ? ["zeptun-remove", String(path)] : ["zeptun-remove"], "Removing Zeptun…")
  }
  function exportConfig(filePath) { runAction(["export", String(filePath)], "Exporting configuration…") }
  function importConfig(filePath) { runAction(["import", String(filePath)], "Importing configuration…") }
  function clearCache() { runAction(["clear-cache"], "Clearing gateway cache…") }

  function clearLogs() {
    if (logsView === "zeptun") {
      zeptunLogsText = ""
      runAction(["zeptun-clear-logs"], "Clearing Zeptun logs…")
    } else {
      logsText = ""
      runAction(["clear-logs"], "Clearing core logs…")
    }
  }

  function installAether() {
    if (installProcess.running) return
    installing = true
    actionStatus = "Downloading Aether " + corePinnedVersion + "…"
    lastError = ""
    _installOutput = ""
    installProcess.command = [ctlPath, "install"]
    installProcess.running = true
  }

  function fetchCommandPreview() {
    if (commandProcess.running) return
    commandRunning = true
    _commandOutput = ""
    commandProcess.command = [ctlPath, "command"]
    commandProcess.running = true
  }

  function runDoctor() {
    if (doctorProcess.running) return
    doctorRunning = true
    _doctorOutput = ""
    doctorProcess.command = [ctlPath, "doctor", "--json"]
    doctorProcess.running = true
  }

  // -----------------------------------------------------------------
  // Zero Trust Interactive Enrollment (Email OTP / Browser JWT / Service Token)
  // -----------------------------------------------------------------
  function startZeroTrustEnroll(teamName, method, email, token, clientId, clientSecret, forceReenroll) {
    var norm = Model.normalizeTeamName(teamName)
    if (norm === "") {
      enrollState = "error"
      enrollError = "Enter a valid team name (from <team>.cloudflareaccess.com)."
      enrollNeedsBrowserFallback = false
      return
    }
    var m = method || "email"
    if (m === "email" && String(email || "").trim().indexOf("@") === -1) {
      enrollState = "error"
      enrollError = "Enter a valid work email address to receive the one-time code."
      enrollNeedsBrowserFallback = false
      return
    }
    if (m === "token" && String(token || "").trim() === "") {
      enrollState = "error"
      enrollError = "Paste the JWT token obtained from https://" + norm + ".cloudflareaccess.com/warp."
      enrollNeedsBrowserFallback = false
      return
    }
    if (m === "service" && (String(clientId || "").trim() === "" || String(clientSecret || "").trim() === "")) {
      enrollState = "error"
      enrollError = "Enter both Client ID and Client Secret for service token enrollment."
      enrollNeedsBrowserFallback = false
      return
    }

    if (enrollProcess.running) {
      _enrollCanceled = true
      enrollProcess.running = false
    }

    _enrollCanceled = false
    _enrollOutput = ""
    _enrollStderr = ""
    enrollTeam = norm
    enrollMethod = m
    enrollEmail = String(email || "").trim()
    enrollAttempt = 0
    enrollSecondsLeft = 0
    enrollError = ""
    enrollNeedsBrowserFallback = false
    enrollState = "starting"
    enrollMessage = m === "email"
      ? ("Contacting " + norm + ".cloudflareaccess.com to send login code…")
      : ("Enrolling device into " + norm + "…")

    var cmd = [ctlPath, "enroll", "--team", norm, "--method", m]
    if (m === "email") cmd.push("--email", enrollEmail)
    if (m === "service") cmd.push("--client-id", String(clientId || "").trim())
    if (forceReenroll) cmd.push("--force")

    // Pass secrets via process environment rather than CLI argv.
    var env = {
      AETHER_ENROLL_TOKEN: m === "token" ? String(token || "").trim() : "",
      AETHER_ENROLL_SECRET: m === "service" ? String(clientSecret || "").trim() : ""
    }
    enrollProcess.environment = env
    enrollProcess.command = cmd
    enrollProcess.running = true
  }

  function submitZeroTrustCode(rawCode) {
    var code = String(rawCode || "").trim()
    if (code === "") {
      enrollError = "Enter the verification code from your email."
      return
    }
    if (!enrollProcess.running || enrollState !== "awaiting_code") return
    enrollError = ""
    enrollState = "verifying"
    enrollMessage = "Verifying code with Cloudflare Access…"
    enrollCountdownTimer.stop()
    enrollProcess.write(code + "\n")
  }

  function cancelZeroTrustEnroll() {
    _enrollCanceled = true
    enrollCountdownTimer.stop()
    if (enrollProcess.running) enrollProcess.running = false
    enrollState = "idle"
    enrollAttempt = 0
    enrollSecondsLeft = 0
    enrollMessage = ""
    enrollError = ""
    enrollNeedsBrowserFallback = false
  }

  function clearZeroTrustEnrollFeedback() {
    if (enrollState === "success" || enrollState === "error") {
      enrollState = "idle"
      enrollMessage = ""
      enrollError = ""
      enrollNeedsBrowserFallback = false
    }
  }

  function switchZeroTrustTeam(teamName) {
    var t = String(teamName || "").trim()
    setConfig("team", t)
  }

  function unenrollZeroTrustTeam(teamName) {
    var norm = Model.normalizeTeamName(teamName)
    if (norm === "") return
    runAction(["unenroll", norm], "Removing Zero Trust team " + norm + "…")
  }

  function openZeroTrustLoginPage(teamName) {
    var url = Model.zeroTrustLoginUrl(teamName)
    if (url === "") {
      enrollError = "Enter a valid team name first."
      return
    }
    Quickshell.execDetached(["xdg-open", url])
    actionStatus = "Opened " + url
    resetStatusTimer.restart()
  }

  function _handleEnrollLine(line, isStderr) {
    if (isStderr) _enrollStderr = _appendBounded(_enrollStderr, line, true)
    else _enrollOutput = _appendBounded(_enrollOutput, line, true)

    var prompt = Model.parseZeroTrustPromptLine(line)
    if (prompt) {
      enrollAttempt = prompt.attempt
      if (prompt.email !== "") enrollEmail = prompt.email
      if (prompt.attempt > 1) {
        enrollError = "That code was not accepted. Check your email and try again (attempt " + prompt.attempt + " of 3)."
      } else {
        enrollError = ""
      }
      enrollState = "awaiting_code"
      enrollSecondsLeft = 300
      enrollMessage = "Enter the one-time code emailed to " + (enrollEmail || "your email") + "."
      enrollCountdownTimer.restart()
      return
    }

    var progress = Model.parseZeroTrustProgressLine(line)
    if (progress !== "" && enrollState !== "awaiting_code") {
      enrollMessage = progress
    }
  }

  // Clipboard helpers — direct argument array, no shell interpolation
  function copyToClipboard(text, label) {
    var val = String(text || "")
    if (val === "") return
    Quickshell.execDetached(["wl-copy", "--", val])
    actionStatus = "Copied " + (label || "text")
    lastError = ""
    resetStatusTimer.restart()
  }

  function copySocksUrl() { copyToClipboard(Model.socksUrl(proxyPort), "SOCKS5 URL") }
  function copyHttpProxyUrl() { if (httpProxyPort > 0) copyToClipboard(Model.httpProxyUrl(httpProxyPort), "HTTP Proxy URL") }
  function copyTorSocksUrl() { copyToClipboard(Model.torProxyUrl(torBind), "Tor SOCKS5 URL") }
  function copyPsiphonSocksUrl() { copyToClipboard(Model.psiphonProxyUrl(psiphonBind), "Psiphon SOCKS5 URL") }
  function copyExportEnv() { copyToClipboard(Model.exportEnv(proxyPort), "proxy env") }
  function copyCurlSnippet() { copyToClipboard(Model.curlSnippet(proxyPort), "curl command") }
  function copyExitIp() { if (ip !== "") copyToClipboard(ip, "Exit IP") }
  function copyAllLogs() {
    copyToClipboard(logsView === "zeptun" ? zeptunLogsText : logsText, logsView === "zeptun" ? "Zeptun logs" : "Core logs")
  }
  function copyDoctorReport() {
    copyToClipboard(Model.formatDoctorText(doctorData, commandPreview), "diagnostics report")
  }

  // -----------------------------------------------------------------
  // Processes
  // -----------------------------------------------------------------
  Process {
    id: statusProcess
    stdout: SplitParser {
      onRead: function(line) { root._statusOutput = root._appendBounded(root._statusOutput, line, false) }
    }
    onExited: function(code) {
      root.refreshing = false
      if (root._pendingFreshRefresh) {
        root._pendingFreshRefresh = false
        root.refresh(true)
        return
      }
      if (root._inFlightStatusGen !== root._statusGen) return
      if (code === 0 && root._statusOutput.length > 0) {
        var data = Model.parseStatus(root._statusOutput)
        if (!data) return
        var wasConnected = root.connected
        root.statusLoaded = true
        root.pluginVersion = data.plugin_version
        root.installed = data.installed
        root.binary = data.binary
        root.binaryVersion = data.binary_version
        root.corePinnedVersion = data.core_pinned_version
        root.coreUpdateAvailable = data.core_update_available
        root.hasCapNetAdmin = data.has_cap_net_admin
        root.discoveredCores = data.discovered_cores
        root.running = data.running
        root.pid = data.pid
        root.connected = data.connected
        if (!wasConnected && data.connected && root.lastError !== "") {
          root.lastError = ""
        }
        root.ip = data.ip
        root.colo = data.colo
        root.loc = data.loc
        root.warp = data.warp
        root.latency = data.latency_ms
        root.trafficUp = data.traffic_up
        root.trafficDown = data.traffic_down
        root.uptime = data.uptime
        root.proxyPort = data.proxy_port
        root.httpProxyPort = data.http_proxy_port
        root.hasAccessId = data.has_access_id
        root.hasAccessSecret = data.has_access_secret
        root.hasAccessToken = data.has_access_token
        root.teamEnrolled = data.team_enrolled
        root.enrolledTeams = data.enrolled_teams
        root.zeptunState = data.zeptun_state
        root.zeptunAvailable = data.zeptun_available
        root.zeptunBinary = data.zeptun_binary
        root.zeptunVersion = data.zeptun_version
        root.zeptunPinnedVersion = data.zeptun_pinned_version
        root.zeptunUpdateAvailable = data.zeptun_update_available
        root.zeptunPid = data.zeptun_pid
        root.zeptunTun = data.zeptun_tun
        root.zeptunHasCapNetAdmin = data.zeptun_has_cap_net_admin
        root.zeptunRetries = data.zeptun_retries
        root.zeptunUptimeSeconds = data.zeptun_uptime_s
        root.zeptunError = data.zeptun_error
        root.aetherInCgroup = data.aether_in_cgroup
        root.zeptunCgroupIsolation = data.zeptun_cgroup_isolation
        root.sysrouteEnabled = data.sysroute_enabled
        root.sysrouteEgress = data.sysroute_egress
        root.sysrouteEgressKind = data.sysroute_egress_kind
        root.sysrouteTorPsiphonWarning = data.sysroute_tor_psiphon_warning
        root.config = data.config
        root.configRevision++
      }
    }
  }

  Process {
    id: logsProcess
    stdout: SplitParser {
      onRead: function(line) { root._logsOutput = root._appendBounded(root._logsOutput, line, true) }
    }
    onExited: function(code) {
      root.fetchingLogs = false
      if (code === 0) root.logsText = Model.cleanLogLines(root._logsOutput.trim())
    }
  }

  Process {
    id: zeptunLogsProcess
    stdout: SplitParser {
      onRead: function(line) { root._zeptunLogsOutput = root._appendBounded(root._zeptunLogsOutput, line, true) }
    }
    onExited: function(code) {
      root.fetchingLogs = false
      if (code === 0) root.zeptunLogsText = Model.cleanLogLines(root._zeptunLogsOutput.trim())
    }
  }

  Process {
    id: actionProcess
    stdout: SplitParser {
      onRead: function(line) { root._actionOutput = root._appendBounded(root._actionOutput, line, true) }
    }
    stderr: SplitParser {
      onRead: function(line) { root.lastError = root._appendBounded(root.lastError, line, true) }
    }
    onExited: function(code) {
      if (code === 0) {
        var out = root._actionOutput.trim()
        if (out.length > 0) root.actionStatus = out.split("\n").pop()
        resetStatusTimer.restart()
      } else {
        if (root.lastError === "") root.lastError = root._actionOutput.trim() || "Operation failed"
        root.actionStatus = ""
      }

      if (root._drainActionQueue()) return

      root.actionInProgress = false
      root.refresh(true)
      if (root.panelOpen && root.logsActive) root.fetchLogs()
      if (root.panelOpen && root.commandPreview !== "") root.fetchCommandPreview()
    }
  }

  Process {
    id: installProcess
    stdout: SplitParser {
      onRead: function(line) { root._installOutput = root._appendBounded(root._installOutput, line, true) }
    }
    stderr: SplitParser {
      onRead: function(line) { root.lastError = root._appendBounded(root.lastError, line, true) }
    }
    onExited: function(code) {
      root.installing = false
      if (code === 0) {
        root.actionStatus = "Installed Aether " + root.corePinnedVersion
        resetStatusTimer.restart()
      } else {
        root.lastError = "Install failed: " + (root.lastError || "Check network connection")
        root.actionStatus = ""
      }
      root.refresh(true)
    }
  }

  Process {
    id: commandProcess
    stdout: SplitParser {
      onRead: function(line) { root._commandOutput = root._appendBounded(root._commandOutput, line, true) }
    }
    onExited: function(code) {
      root.commandRunning = false
      if (code === 0) root.commandPreview = root._commandOutput.trim()
    }
  }

  Process {
    id: doctorProcess
    stdout: SplitParser {
      onRead: function(line) { root._doctorOutput = root._appendBounded(root._doctorOutput, line, true) }
    }
    onExited: function(code) {
      root.doctorRunning = false
      if (code === 0 && root._doctorOutput.length > 0) {
        var parsed = Model.parseDoctorJson(root._doctorOutput)
        root.doctorData = parsed
        root.doctorText = Model.formatDoctorText(parsed, root.commandPreview)
      }
    }
  }

  Process {
    id: enrollProcess
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(line) { root._handleEnrollLine(line, false) }
    }
    stderr: SplitParser {
      onRead: function(line) { root._handleEnrollLine(line, true) }
    }
    onExited: function(code) {
      enrollCountdownTimer.stop()
      root.enrollSecondsLeft = 0
      if (root._enrollCanceled) {
        root._enrollCanceled = false
        return
      }
      if (code === 0) {
        root.enrollState = "success"
        root.enrollError = ""
        root.enrollNeedsBrowserFallback = false
        root.enrollMessage = "Enrolled into Zero Trust organization '" + root.enrollTeam + "'."
        root.actionStatus = root.enrollMessage
        root.lastError = ""
        resetStatusTimer.restart()
        root.refresh(true)
      } else {
        var combined = root._enrollStderr + "\n" + root._enrollOutput
        var errMsg = Model.extractZeroTrustError(combined)
        root.enrollState = "error"
        root.enrollError = errMsg
        root.enrollMessage = ""
        root.enrollNeedsBrowserFallback = /does not offer an email one-time code/i.test(combined)
      }
    }
  }

  Timer {
    id: enrollCountdownTimer
    interval: 1000
    repeat: true
    onTriggered: {
      if (root.enrollSecondsLeft > 1) {
        root.enrollSecondsLeft--
      } else {
        root.enrollSecondsLeft = 0
        stop()
      }
    }
  }

  // Smart panel-aware polling: quiet when closed, responsive when open.
  Timer {
    id: pollTimer
    interval: root.panelOpen
      ? (root.running ? 5000 : 15000)
      : (root.running ? 15000 : 30000)
    running: true
    repeat: true
    onTriggered: {
      root.refresh(false)
      if (root.panelOpen && root.logsActive && root.autoTailLogs) {
        root.fetchLogs()
      }
    }
  }

  Timer {
    id: resetStatusTimer
    interval: 4000
    repeat: false
    onTriggered: root.actionStatus = ""
  }

  Component.onCompleted: {
    refresh(false)
  }
}
