import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model
import "../components" as Comp

Column {
  id: root

  required property var service
  required property var strings
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color warningColor: Commons.Color.warning
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family

  signal openRoutingTab()
  signal openDoctorView()
  signal openZeroTrustSetup()

  property bool customExitExpanded: false

  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property color latencyColor: {
    if (service.latency <= 0) return dim
    if (service.latency < 250) return accent
    if (service.latency < 600) return warningColor
    return urgent
  }

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(12)

  // ---------------------------------------------------------------
  // 1. Live Connection & Metrics Card
  // ---------------------------------------------------------------
  Comp.SectionCard {
    visible: !service.statusLoaded || service.installed
    width: parent.width
    foreground: root.foreground
    accent: root.accent

    // Status header row
    RowLayout {
      width: parent.width
      spacing: Style.space(6)

      Rectangle {
        width: Style.space(8)
        height: Style.space(8)
        radius: width / 2
        color: service.connected ? root.accent : (service.running ? root.warningColor : root.dim)
      }

      Text {
        textFormat: Text.PlainText
        text: service.connected
          ? root.strings.t("status.connected")
          : (service.running ? root.strings.t("status.connecting") : root.strings.t("status.disconnected"))
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        color: service.connected ? root.accent : (service.running ? root.foreground : root.dim)
      }

      Item { Layout.fillWidth: true }

      Comp.StatusBadge {
        visible: service.team !== "" && service.teamEnrolled
        text: "ZT · " + service.team
        status: "accent"
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
      }

      Comp.StatusBadge {
        visible: service.connected && service.latency > 0
        text: Commons.I18n.formatNumber(service.latency) + " ms"
        status: service.latency < 250 ? "ok" : (service.latency < 600 ? "warn" : "fail")
        foreground: root.foreground
        accent: root.accent
        warningColor: root.warningColor
        urgent: root.urgent
        fontFamily: root.fontFamily
      }

      Button {
        bordered: true
        text: "SOCKS5 :" + service.proxyPort
        tooltipText: root.strings.t("metric.clickToCopy") + " (" + Model.socksUrl(service.proxyPort) + ")"
        fontSize: Style.font.caption
        verticalPadding: Style.space(2)
        horizontalPadding: Style.space(6)
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copySocksUrl()
      }

      Button {
        visible: service.httpProxyPort > 0
        bordered: true
        text: "HTTP :" + service.httpProxyPort
        tooltipText: root.strings.t("metric.clickToCopy") + " (" + Model.httpProxyUrl(service.httpProxyPort) + ")"
        fontSize: Style.font.caption
        verticalPadding: Style.space(2)
        horizontalPadding: Style.space(6)
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copyHttpProxyUrl()
      }
    }

    PanelSeparator { width: parent.width }

    // 2x2 Metrics Grid
    GridLayout {
      width: parent.width
      columns: 2
      rowSpacing: Style.space(4)
      columnSpacing: Style.space(8)

      Comp.MetricTile {
        Layout.fillWidth: true
        label: root.strings.t("metric.uptime")
        value: service.running ? (service.uptime !== "" ? service.uptime : root.strings.t("metric.starting")) : "--"
        valueColor: service.running ? root.foreground : root.dim
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
      }

      Comp.MetricTile {
        Layout.fillWidth: true
        label: root.strings.t("metric.traffic")
        value: service.running
          ? ("↓ " + (service.trafficDown || "0 B") + "  ↑ " + (service.trafficUp || "0 B"))
          : "↓ 0 B  ↑ 0 B"
        valueColor: service.connected ? root.accent : root.dim
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
      }

      Comp.MetricTile {
        Layout.fillWidth: true
        label: root.strings.t("metric.exitIp")
        value: service.connected ? (service.ip || "--") : (service.running ? root.strings.t("metric.routing") : "--")
        valueColor: service.connected ? root.foreground : root.dim
        copyable: service.connected && service.ip !== ""
        copyHint: root.strings.t("logs.copy")
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copyExitIp()
      }

      Comp.MetricTile {
        Layout.fillWidth: true
        label: root.strings.t("metric.gateway")
        value: service.connected ? Model.formatColo(service.colo, service.loc) : (service.running ? root.strings.t("metric.connecting") : "--")
        valueColor: service.connected ? root.foreground : root.dim
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
      }
    }
  }

  // ---------------------------------------------------------------
  // 1b. Zero Trust Setup Required Notice
  // ---------------------------------------------------------------
  Comp.SectionCard {
    visible: service.installed && service.team !== "" && !service.teamEnrolled
      && service.enrollState !== "awaiting_code" && service.enrollState !== "verifying"
    width: parent.width
    tone: "warning"
    cardPadding: Style.space(10)
    foreground: root.foreground
    accent: root.accent
    warningColor: root.warningColor
    urgent: root.urgent

    RowLayout {
      width: parent.width
      spacing: Style.space(8)

      Column {
        Layout.fillWidth: true
        spacing: Style.space(2)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.strings.t("zerotrust.setupNeededTitle").arg(service.team)
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          color: root.warningColor
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.strings.t("zerotrust.setupNeededBody")
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.foreground
        }
      }

      Button {
        bordered: true
        text: root.strings.t("zerotrust.enrollNow")
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: root.openZeroTrustSetup()
      }
    }
  }

  // ---------------------------------------------------------------
  // 2. Quick System-Wide Routing (TUN) Strip
  // ---------------------------------------------------------------
  Comp.SectionCard {
    visible: !service.statusLoaded || service.installed
    width: parent.width
    tone: service.zeptunState === "RUNNING" ? "accent" : (service.zeptunState === "FAILED" ? "urgent" : "normal")
    cardPadding: Style.space(10)
    foreground: root.foreground
    accent: root.accent
    warningColor: root.warningColor
    urgent: root.urgent

    RowLayout {
      width: parent.width
      spacing: Style.space(8)

      Column {
        Layout.fillWidth: true
        spacing: Style.space(2)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.strings.t("tunnel.sysrouteTitle")
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          color: service.zeptunState === "RUNNING" ? root.accent : root.foreground
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: {
            if (!service.zeptunAvailable) return root.strings.t("tunnel.sysrouteMissing")
            if (service.zeptunState === "RUNNING") {
              return root.strings.t("tunnel.sysrouteActive").arg(Model.tunEgressLabel(service.sysrouteEgressKind, service.sysrouteEgress))
            }
            if (service.zeptunState === "FAILED") return service.zeptunStatusSummary
            if (!service.connected) return root.strings.t("tunnel.sysrouteConnectFirst")
            return root.strings.t("tunnel.sysrouteReady")
          }
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: service.zeptunState === "FAILED" ? root.urgent : root.dim
          elide: Text.ElideRight
        }
      }

      Button {
        visible: !service.zeptunAvailable
        bordered: true
        text: root.strings.t("tunnel.sysrouteSetup")
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: root.openRoutingTab()
      }

      ToggleSwitch {
        visible: service.zeptunAvailable
        checked: service.zeptunState === "RUNNING" || service.zeptunState === "STARTING"
        busy: service.actionInProgress || service.zeptunState === "STARTING" || service.zeptunState === "STOPPING"
        interactive: service.connected || service.zeptunState === "RUNNING" || service.zeptunState === "STARTING"
        opacity: interactive ? 1.0 : 0.45
        foreground: root.foreground
        accent: root.accent
        onToggled: service.toggleSystemRoute()
      }
    }
  }

  // ---------------------------------------------------------------
  // 3. Transport Protocol Selector
  // ---------------------------------------------------------------
  Column {
    width: parent.width
    spacing: Style.space(6)

    PanelSectionHeader {
      text: root.strings.t("tunnel.transport").toUpperCase()
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Text {
      textFormat: Text.PlainText
      text: root.strings.t("tunnel.directWarp")
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
      color: root.dim
    }

    Comp.SegmentedRow {
      width: parent.width
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      value: service.protocol === "masque" ? (service.h2 ? "masque-h2" : "masque-quic") : service.protocol
      options: [
        { value: "masque-quic", label: "MASQUE QUIC" },
        { value: "masque-h2",   label: "MASQUE H2" },
        { value: "wg",          label: "WireGuard" }
      ]
      onSelected: function(v) {
        if (v === "masque-quic") service.setProtocol("masque", false)
        else if (v === "masque-h2") service.setProtocol("masque", true)
        else service.setConfig("protocol", v)
      }
    }

    Comp.SegmentedRow {
      width: parent.width
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      value: service.protocol
      options: [
        { value: "gool",         label: "Gool" },
        { value: "gool-classic", label: "Gool Classic" },
        { value: "mim",          label: "MIM" }
      ]
      onSelected: function(v) { service.setConfig("protocol", v) }
    }

    Text {
      textFormat: Text.PlainText
      topPadding: Style.space(4)
      text: root.strings.t("tunnel.circumvention")
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
      color: root.dim
    }

    Comp.SegmentedRow {
      width: parent.width
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      value: Model.isPsiphon(service.protocol) ? "psiphon" : (Model.isTor(service.protocol) ? "tor" : "")
      options: [
        { value: "psiphon", label: "Psiphon" },
        { value: "tor",     label: "Tor" }
      ]
      onSelected: function(v) {
        if (v === "psiphon" && !Model.isPsiphon(service.protocol)) service.setConfig("protocol", "psiphon")
        else if (v === "tor" && !Model.isTor(service.protocol)) service.setConfig("protocol", "tor")
      }
    }
  }

  // Inline Psiphon Card
  Comp.SectionCard {
    visible: Model.isPsiphon(service.protocol)
    width: parent.width
    tone: "accent"
    cardPadding: Style.space(10)
    foreground: root.foreground
    accent: root.accent

    RowLayout {
      width: parent.width
      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: root.strings.t("psiphon.title").toUpperCase()
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.accent
      }
      Button {
        bordered: true
        text: root.strings.t("psiphon.copyProxy")
        fontSize: Style.font.caption
        verticalPadding: Style.space(2)
        horizontalPadding: Style.space(6)
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copyPsiphonSocksUrl()
      }
    }

    Comp.SegmentedRow {
      width: parent.width
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      fontSize: Style.font.caption
      value: service.protocol
      options: [
        { value: "psiphon",         label: "WARP → Psiphon" },
        { value: "psiphon-reverse", label: "Psiphon → WARP" },
        { value: "psiphon-only",    label: "Psiphon Only" }
      ]
      onSelected: function(v) { service.setConfig("protocol", v) }
    }

    RowLayout {
      width: parent.width
      spacing: Style.space(4)

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("psiphon.region") + ":"
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.dim
      }

      Comp.SegmentedRow {
        Layout.fillWidth: true
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        fontSize: Style.font.caption
        value: service.psiphonRegion
        options: [
          { value: "",   label: "Auto" },
          { value: "DE", label: "DE" },
          { value: "US", label: "US" },
          { value: "NL", label: "NL" },
          { value: "CH", label: "CH" }
        ]
        onSelected: function(v) { service.setConfig("psiphon_region", v) }
      }
    }
  }

  // Inline Tor Card
  Comp.SectionCard {
    visible: Model.isTor(service.protocol)
    width: parent.width
    tone: "accent"
    cardPadding: Style.space(10)
    foreground: root.foreground
    accent: root.accent

    RowLayout {
      width: parent.width
      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: root.strings.t("tor.title").toUpperCase()
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.accent
      }
      Button {
        bordered: true
        text: root.strings.t("tor.copyProxy")
        fontSize: Style.font.caption
        verticalPadding: Style.space(2)
        horizontalPadding: Style.space(6)
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copyTorSocksUrl()
      }
    }

    Comp.SegmentedRow {
      width: parent.width
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      fontSize: Style.font.caption
      value: service.protocol
      options: [
        { value: "tor",         label: "WARP → Tor" },
        { value: "tor-reverse", label: "Tor → WARP" },
        { value: "tor-only",    label: "Tor Only" }
      ]
      onSelected: function(v) { service.setConfig("protocol", v) }
    }

    RowLayout {
      width: parent.width
      spacing: Style.space(4)

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("tor.relays") + ":"
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.dim
      }

      Comp.SegmentedRow {
        Layout.fillWidth: true
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        fontSize: Style.font.caption
        value: service.torRelays || "auto"
        options: [
          { value: "auto", label: "Auto" },
          { value: "only", label: "Only" },
          { value: "off",  label: "Off" }
        ]
        onSelected: function(v) { service.setConfig("tor_relays", v) }
      }
    }
  }

  // ---------------------------------------------------------------
  // 4. Exit Location (SearchableDropdown + Custom Filter)
  // ---------------------------------------------------------------
  Column {
    width: parent.width
    spacing: Style.space(6)

    RowLayout {
      width: parent.width

      PanelSectionHeader {
        Layout.fillWidth: true
        text: root.strings.t("tunnel.exitLocation").toUpperCase()
        foreground: root.foreground
        fontFamily: root.fontFamily
      }

      Button {
        bordered: true
        text: root.customExitExpanded ? root.strings.t("tunnel.closeCustom") : root.strings.t("tunnel.customFilter")
        selected: root.customExitExpanded || (service.exitLoc !== "" && !Model.isPresetExitLoc(service.exitLoc))
        fontSize: Style.font.caption
        verticalPadding: Style.space(2)
        horizontalPadding: Style.space(8)
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: root.customExitExpanded = !root.customExitExpanded
      }
    }

    SearchableDropdown {
      width: parent.width
      showLabel: false
      placeholderText: root.strings.t("tunnel.exitSearch")
      value: service.exitLoc
      options: Model.buildExitOptions(service.exitLoc)
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onChanged: function(v) {
        root.customExitExpanded = false
        if (v !== service.exitLoc) service.setConfig("exit_loc", v)
      }
    }

    Comp.SettingControl {
      visible: root.customExitExpanded
      width: parent.width
      schema: Model.getSchemaItem("exit_loc")
      service: root.service
      strings: root.strings
      foreground: root.foreground
      accent: root.accent
      urgent: root.urgent
      fontFamily: root.fontFamily
    }
  }

  // ---------------------------------------------------------------
  // 5. Quick Tuning (Scan & Noize)
  // ---------------------------------------------------------------
  Column {
    width: parent.width
    spacing: Style.space(8)

    PanelSectionHeader {
      text: root.strings.t("tunnel.tuning").toUpperCase()
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Dropdown {
      width: parent.width
      label: "SCAN MODE"
      value: service.scan
      options: Model.getSchemaItem("scan").options
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onChanged: function(v) { if (v !== service.scan) service.setConfig("scan", v) }
    }

    Dropdown {
      width: parent.width
      label: "OBFUSCATION (NOIZE)"
      value: service.noize
      options: Model.getSchemaItem("noize").options
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onChanged: function(v) { if (v !== service.noize) service.setConfig("noize", v) }
    }
  }

  PanelSeparator { width: parent.width }

  // ---------------------------------------------------------------
  // 6. Utility Actions Row
  // ---------------------------------------------------------------
  RowLayout {
    width: parent.width
    spacing: Style.space(4)

    Button {
      Layout.fillWidth: true
      bordered: true
      text: root.strings.t("tunnel.copyEnv")
      fontSize: Style.font.caption
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: service.copyExportEnv()
    }

    Button {
      Layout.fillWidth: true
      bordered: true
      text: root.strings.t("tunnel.copyCurl")
      fontSize: Style.font.caption
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: service.copyCurlSnippet()
    }

    Button {
      Layout.fillWidth: true
      bordered: true
      text: root.strings.t("tunnel.clearCache")
      fontSize: Style.font.caption
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: service.clearCache()
    }

    Button {
      Layout.fillWidth: true
      bordered: true
      text: root.strings.t("tunnel.doctor")
      fontSize: Style.font.caption
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: root.openDoctorView()
    }
  }
}
