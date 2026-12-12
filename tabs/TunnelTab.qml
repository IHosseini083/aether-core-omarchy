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
  property bool wideLayout: false
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color warningColor: Commons.Color.warning
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family

  signal openRoutingTab()
  signal openCoreLogs()
  signal openZeroTrustSetup()

  property bool customExitExpanded: false

  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property bool isH3MasqueOuter: !service.h2
    && (service.protocol === "masque" || service.protocol === "gool" || service.protocol === "mim"
        || service.protocol === "tor" || service.protocol === "psiphon")
  readonly property bool hasCustomHandshakeVia: {
    var hv = String(service.handshakeVia || "")
    return hv !== "" && hv !== "DE" && hv !== "NL" && hv !== "GB" && hv !== "US"
  }
  readonly property bool hasCustomNat64: {
    var n = String(service.nat64 || "auto")
    return n !== "" && n !== "auto" && n !== "NL" && n !== "GB" && n !== "FI" && n !== "US" && n !== "off"
  }

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(10)

  // ---------------------------------------------------------------
  // 1. Live Authoritative Connection & Telemetry Strip
  // ---------------------------------------------------------------
  Comp.SectionCard {
    visible: !service.statusLoaded || service.installed
    width: parent.width
    cardPadding: Style.space(10)
    tone: service.connectionState === "failed" ? "urgent"
      : (service.connectionState === "degraded" || service.connectionState === "reconnecting" ? "warning"
        : (service.connectionState === "connected" ? "accent" : "normal"))
    foreground: root.foreground
    accent: root.accent
    warningColor: root.warningColor
    urgent: root.urgent

    // Top 3-layer truth strip (left: compact Process / Tunnel / Network dots, right: endpoints)
    RowLayout {
      width: parent.width
      spacing: Style.space(8)

      Flow {
        Layout.fillWidth: true
        spacing: Style.space(10)

        // Layer 1: Process
        Row {
          spacing: Style.space(5)
          height: Style.space(20)
          Rectangle {
            width: Style.space(7)
            height: Style.space(7)
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: service.processAlive ? root.accent : (service.connectionState === "failed" ? root.urgent : root.dim)
          }
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: root.strings.t("layer.process")
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: service.processAlive
            color: service.processAlive ? root.foreground : (service.connectionState === "failed" ? root.urgent : root.dim)
          }
        }

        // Layer 2: Tunnel
        Row {
          spacing: Style.space(5)
          height: Style.space(20)
          Rectangle {
            width: Style.space(7)
            height: Style.space(7)
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: service.tunnelEstablished ? root.accent
              : (service.isTransitional ? root.warningColor
                : (service.connectionState === "failed" ? root.urgent : root.dim))
          }
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: root.strings.t("layer.tunnel")
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: service.tunnelEstablished || service.isTransitional
            color: service.tunnelEstablished ? root.foreground
              : (service.isTransitional ? root.warningColor : root.dim)
          }
        }

        // Layer 3: Network
        Row {
          spacing: Style.space(5)
          height: Style.space(20)
          Rectangle {
            width: Style.space(7)
            height: Style.space(7)
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: service.connectivityVerified ? root.accent
              : (service.connectionState === "degraded" ? root.warningColor : root.dim)
          }
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: root.strings.t("layer.network")
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: service.connectivityVerified || service.connectionState === "degraded"
            color: service.connectivityVerified ? root.accent
              : (service.connectionState === "degraded" ? root.warningColor : root.dim)
          }
        }

        Comp.StatusBadge {
          visible: service.team !== "" && service.teamEnrolled
          text: "ZT · " + service.team
          status: "accent"
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
        }

        Comp.StatusBadge {
          visible: service.connectivityVerified && service.latency > 0
          text: Commons.I18n.formatNumber(service.latency) + " ms"
          status: service.latency < 250 ? "ok" : (service.latency < 600 ? "warn" : "fail")
          foreground: root.foreground
          accent: root.accent
          warningColor: root.warningColor
          urgent: root.urgent
          fontFamily: root.fontFamily
        }
      }

      Row {
        visible: root.wideLayout
        spacing: Style.space(4)

        Button {
          bordered: true
          text: "SOCKS5 " + (service.bindHost !== "127.0.0.1" ? service.bindHost : "") + ":" + service.proxyPort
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
    }

    // Narrow fallback proxy buttons row
    Row {
      visible: !root.wideLayout
      spacing: Style.space(6)

      Button {
        bordered: true
        text: "SOCKS5 " + (service.bindHost !== "127.0.0.1" ? service.bindHost : "") + ":" + service.proxyPort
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

    // Contextual lifecycle detail or failure alert row
    RowLayout {
      visible: (service.stateDetail !== "" && service.connectionState !== "disconnected" && service.connectionState !== "connected")
        || service.connectionError !== ""
      width: parent.width
      spacing: Style.space(8)

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: service.connectionError !== "" ? service.connectionError : service.stateDetail
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: service.connectionState === "failed" ? root.urgent
          : (service.connectionState === "degraded" || service.connectionState === "reconnecting" ? root.warningColor : root.foreground)
      }

      Button {
        visible: service.connectionState === "failed" || service.connectionState === "degraded"
        bordered: true
        text: root.strings.t("tunnel.retryConnect")
        enabled: !service.actionInProgress
        fontSize: Style.font.caption
        verticalPadding: Style.space(2)
        horizontalPadding: Style.space(8)
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.running ? service.restartAether() : service.startAether()
      }

      Button {
        visible: service.connectionState === "failed" || service.connectionState === "degraded" || service.connectionState === "reconnecting"
        bordered: true
        text: root.strings.t("tunnel.viewLogs")
        fontSize: Style.font.caption
        verticalPadding: Style.space(2)
        horizontalPadding: Style.space(8)
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: root.openCoreLogs()
      }
    }

    PanelSeparator { width: parent.width }

    // 4-Column Horizontal Metrics Strip (collapses to 2x2 on narrow screens)
    GridLayout {
      width: parent.width
      columns: root.wideLayout ? 4 : 2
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
        value: service.connectivityVerified
          ? (service.ip || "--")
          : (service.running ? service.stateMeta.label : "--")
        valueColor: service.connectivityVerified ? root.foreground : root.dim
        copyable: service.connectivityVerified && service.ip !== ""
        copyHint: root.strings.t("logs.copy")
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copyExitIp()
      }

      Comp.MetricTile {
        Layout.fillWidth: true
        label: root.strings.t("metric.gateway")
        value: service.connectivityVerified
          ? Model.formatColo(service.colo, service.loc)
          : (service.activePeer !== "" ? service.activePeer : (service.running ? service.stateMeta.label : "--"))
        valueColor: service.connectivityVerified ? root.foreground : root.dim
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
      }
    }
  }

  // Zero Trust Setup Required Notice
  Comp.SectionCard {
    visible: service.installed && service.team !== "" && !service.teamEnrolled
      && service.enrollState !== "awaiting_code" && service.enrollState !== "verifying"
    width: parent.width
    tone: "warning"
    cardPadding: Style.space(8)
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
  // 2. Two-Column Horizontal Main Workspace
  // ---------------------------------------------------------------
  GridLayout {
    width: parent.width
    columns: root.wideLayout ? 2 : 1
    columnSpacing: Style.space(10)
    rowSpacing: Style.space(10)

    // ==================== LEFT COLUMN: Transport & Mode ====================
    ColumnLayout {
      Layout.fillWidth: true
      Layout.preferredWidth: 1
      Layout.alignment: Qt.AlignTop
      spacing: Style.space(10)

      Comp.SectionCard {
        Layout.fillWidth: true
        cardPadding: Style.space(10)
        foreground: root.foreground
        accent: root.accent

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
          fontSize: Style.font.caption
          value: service.protocol === "masque" ? (service.h2 ? "masque-h2" : "masque-quic") : service.protocol
          options: [
            { value: "masque-quic", label: "MASQUE QUIC" },
            { value: "masque-h2",   label: "MASQUE H2" },
            { value: "wg",          label: "WireGuard" }
          ]
          onSelected: function(v) {
            if (v === "masque-quic") service.setProtocol("masque", false)
            else if (v === "masque-h2") {
              if (service.handshakeVia !== "") {
                service.setMany({ protocol: "masque", h2: "1", handshake_via: "" }, "Switching to MASQUE HTTP/2…")
              } else {
                service.setProtocol("masque", true)
              }
            } else {
              if (service.handshakeVia !== "") {
                service.setMany({ protocol: v, handshake_via: "" }, "Switching to WireGuard…")
              } else {
                service.setConfig("protocol", v)
              }
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          text: root.strings.t("tunnel.multiHop")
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
          fontSize: Style.font.caption
          value: service.protocol
          options: [
            { value: "gool",         label: "Gool" },
            { value: "gool-classic", label: "Gool Classic" },
            { value: "mim",          label: "MIM" }
          ]
          onSelected: function(v) {
            if (v === "gool-classic" && service.handshakeVia !== "") {
              service.setMany({ protocol: v, handshake_via: "" }, "Switching to Gool Classic…")
            } else {
              service.setConfig("protocol", v)
            }
          }
        }

        Text {
          textFormat: Text.PlainText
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
          fontSize: Style.font.caption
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

      // Contextual v2.5.0 HTTP/3 Opener, Handshake Handoff & Gool NAT64 Card
      Comp.SectionCard {
        visible: root.isH3MasqueOuter || service.protocol === "gool"
        Layout.fillWidth: true
        cardPadding: Style.space(10)
        foreground: root.foreground
        accent: root.accent

        PanelSectionHeader {
          text: root.strings.t("tunnel.v25Controls").toUpperCase()
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        // HTTP/3 Opener selector
        RowLayout {
          visible: root.isH3MasqueOuter
          width: parent.width
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: root.strings.t("tunnel.openerLabel")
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
            value: service.opener || "auto"
            options: [
              { value: "auto",    label: "Auto" },
              { value: "stun",    label: "STUN" },
              { value: "quic-v2", label: "QUIC v2" },
              { value: "off",     label: "Off" }
            ]
            onSelected: function(v) { if (v !== service.opener) service.setConfig("opener", v) }
          }
        }

        // HTTP/3 Handshake Via quick selector
        Column {
          visible: root.isH3MasqueOuter
          width: parent.width
          spacing: Style.space(4)

          RowLayout {
            width: parent.width
            spacing: Style.space(6)

            Text {
              textFormat: Text.PlainText
              text: root.strings.t("tunnel.handoffLabel")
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
              value: service.handshakeVia
              options: [
                { value: "",   label: "Direct" },
                { value: "DE", label: "DE" },
                { value: "NL", label: "NL" },
                { value: "GB", label: "GB" },
                { value: "US", label: "US" }
              ]
              onSelected: function(v) { if (v !== service.handshakeVia) service.setConfig("handshake_via", v) }
            }
          }

          Comp.StatusBadge {
            visible: root.hasCustomHandshakeVia
            text: "Custom handoff: " + service.handshakeVia
            status: "accent"
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
          }
        }

        // Gool NAT64 quick selector
        Column {
          visible: service.protocol === "gool"
          width: parent.width
          spacing: Style.space(4)

          RowLayout {
            width: parent.width
            spacing: Style.space(6)

            Text {
              textFormat: Text.PlainText
              text: root.strings.t("tunnel.nat64Label")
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
              value: service.nat64 || "auto"
              options: [
                { value: "auto", label: "Auto" },
                { value: "NL",   label: "NL" },
                { value: "GB",   label: "GB" },
                { value: "FI",   label: "FI" },
                { value: "US",   label: "US" },
                { value: "off",  label: "Off" }
              ]
              onSelected: function(v) { if (v !== service.nat64) service.setConfig("nat64", v) }
            }
          }

          Comp.StatusBadge {
            visible: root.hasCustomNat64
            text: "Custom NAT64: " + service.nat64
            status: "accent"
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
          }
        }
      }

      // Inline Psiphon Card
      Comp.SectionCard {
        visible: Model.isPsiphon(service.protocol)
        Layout.fillWidth: true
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
          onSelected: function(v) {
            if ((v === "psiphon-reverse" || v === "psiphon-only") && service.handshakeVia !== "") {
              service.setMany({ protocol: v, handshake_via: "" }, "Switching Psiphon mode…")
            } else {
              service.setConfig("protocol", v)
            }
          }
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
        Layout.fillWidth: true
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
          onSelected: function(v) {
            if ((v === "tor-reverse" || v === "tor-only") && service.handshakeVia !== "") {
              service.setMany({ protocol: v, handshake_via: "" }, "Switching Tor mode…")
            } else {
              service.setConfig("protocol", v)
            }
          }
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
    }

    // ==================== RIGHT COLUMN: Routing, Exit & Tuning ====================
    ColumnLayout {
      Layout.fillWidth: true
      Layout.preferredWidth: 1
      Layout.alignment: Qt.AlignTop
      spacing: Style.space(10)

      // Quick System-Wide Routing (TUN) Strip
      Comp.SectionCard {
        visible: !service.statusLoaded || service.installed
        Layout.fillWidth: true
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

      // Exit Location Card
      Comp.SectionCard {
        Layout.fillWidth: true
        cardPadding: Style.space(10)
        foreground: root.foreground
        accent: root.accent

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
          id: exitDropdown
          width: parent.width
          showLabel: false
          placeholderText: root.strings.t("tunnel.exitSearch")
          value: service.exitLoc
          options: Model.buildExitOptions(service.exitLoc)
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          Connections {
            target: root.service
            function onExitLocChanged() {
              if (exitDropdown.value !== root.service.exitLoc) exitDropdown.value = root.service.exitLoc
            }
          }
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
          warningColor: root.warningColor
          urgent: root.urgent
          fontFamily: root.fontFamily
        }
      }

      // Quick Tuning Card
      Comp.SectionCard {
        Layout.fillWidth: true
        cardPadding: Style.space(10)
        foreground: root.foreground
        accent: root.accent

        PanelSectionHeader {
          text: root.strings.t("tunnel.tuning").toUpperCase()
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        Dropdown {
          id: scanDropdown
          width: parent.width
          label: "SCAN MODE"
          value: service.scan
          options: Model.getSchemaItem("scan").options
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          Connections {
            target: root.service
            function onScanChanged() {
              if (scanDropdown.value !== root.service.scan) scanDropdown.value = root.service.scan
            }
          }
          onChanged: function(v) { if (v !== service.scan) service.setConfig("scan", v) }
        }

        Dropdown {
          id: noizeDropdown
          width: parent.width
          label: "OBFUSCATION (NOIZE)"
          value: service.noize
          options: Model.getSchemaItem("noize").options
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          Connections {
            target: root.service
            function onNoizeChanged() {
              if (noizeDropdown.value !== root.service.noize) noizeDropdown.value = root.service.noize
            }
          }
          onChanged: function(v) { if (v !== service.noize) service.setConfig("noize", v) }
        }
      }
    }
  }
}
