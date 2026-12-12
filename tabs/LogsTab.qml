import QtQuick
import QtQuick.Controls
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

  property string subTab: "core" // "core" | "zeptun" | "doctor"
  property string logFilter: ""
  property string logSeverity: "all" // "all" | "warn" | "error"

  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property string activeRawLog: service.logsView === "zeptun" ? service.zeptunLogsText : service.logsText
  readonly property var parsedLogLines: Model.parseLogLines(activeRawLog, logFilter, logSeverity)
  readonly property var doctorCards: Model.buildDoctorCards(service.doctorData)

  function lineColor(level) {
    if (level === "error") return root.urgent
    if (level === "warn") return root.warningColor
    if (level === "ok") return root.accent
    if (level === "info") return root.foreground
    if (level === "muted") return root.dim
    return root.foreground
  }

  function badgeLabel(status) {
    if (status === "ok") return "OK"
    if (status === "warn") return "WARN"
    if (status === "fail") return "FAIL"
    return "OFF"
  }

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(10)

  // Compact Horizontal Sub-tab + Toolbar Strip
  RowLayout {
    width: parent.width
    spacing: Style.space(8)

    Comp.SegmentedRow {
      Layout.fillWidth: !root.wideLayout
      Layout.preferredWidth: root.wideLayout ? Style.space(260) : -1
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      fontSize: Style.font.caption
      value: root.subTab
      options: [
        { value: "core",   label: root.strings.t("logs.core") },
        { value: "zeptun", label: root.strings.t("logs.zeptun"), enabled: service.zeptunAvailable },
        { value: "doctor", label: root.strings.t("logs.diagnostics") }
      ]
      onSelected: function(v) {
        root.subTab = v
        if (v === "core") service.setLogsView("aether")
        else if (v === "zeptun") service.setLogsView("zeptun")
        else {
          service.runDoctor()
          service.fetchCommandPreview()
        }
      }
    }

    // Inline severity filter on wide log views
    Comp.SegmentedRow {
      visible: root.wideLayout && root.subTab !== "doctor"
      Layout.preferredWidth: Style.space(180)
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      fontSize: Style.font.caption
      value: root.logSeverity
      options: [
        { value: "all",   label: root.strings.t("logs.sevAll") },
        { value: "warn",  label: root.strings.t("logs.sevWarn") },
        { value: "error", label: root.strings.t("logs.sevError") }
      ]
      onSelected: function(v) { root.logSeverity = v }
    }

    Item { visible: root.wideLayout; Layout.fillWidth: true }

    // Inline Doctor actions on wide screens
    Row {
      visible: root.wideLayout && root.subTab === "doctor"
      spacing: Style.space(6)

      Button {
        bordered: true
        text: service.doctorRunning ? root.strings.t("logs.checking") : (root.doctorCards.length > 0 ? root.strings.t("logs.rerunDoctor") : root.strings.t("logs.runDoctor"))
        enabled: !service.doctorRunning
        fontSize: Style.font.caption
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: {
          service.runDoctor()
          service.fetchCommandPreview()
        }
      }

      Button {
        bordered: true
        text: root.strings.t("logs.copyReport")
        enabled: service.doctorData !== null || service.commandPreview !== ""
        fontSize: Style.font.caption
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copyDoctorReport()
      }
    }

    // Auto-tail toggle inline on wide log views
    Row {
      visible: root.wideLayout && root.subTab !== "doctor"
      spacing: Style.space(6)

      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.strings.t("logs.autoTail")
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.dim
      }

      ToggleSwitch {
        anchors.verticalCenter: parent.verticalCenter
        trackHeight: Style.space(18)
        checked: service.autoTailLogs
        foreground: root.foreground
        accent: root.accent
        onToggled: service.autoTailLogs = !service.autoTailLogs
      }
    }
  }

  // ---------------------------------------------------------------
  // Core / Zeptun Plain-Text Virtualized Log Viewer
  // ---------------------------------------------------------------
  Column {
    visible: root.subTab !== "doctor"
    width: parent.width
    spacing: Style.space(8)

    RowLayout {
      width: parent.width
      spacing: Style.space(6)

      TextField {
        Layout.fillWidth: true
        placeholderText: root.strings.t("logs.filterPlaceholder")
        text: root.logFilter
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        foreground: root.foreground
        accent: root.accent
        onTextChanged: root.logFilter = text
      }

      Button {
        bordered: true
        text: service.fetchingLogs ? "…" : root.strings.t("logs.refresh")
        enabled: !service.fetchingLogs
        fontSize: Style.font.caption
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.fetchLogs()
      }

      Button {
        bordered: true
        text: root.strings.t("logs.copy")
        fontSize: Style.font.caption
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copyAllLogs()
      }

      Button {
        bordered: true
        text: root.strings.t("logs.clear")
        fontSize: Style.font.caption
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.clearLogs()
      }
    }

    // Narrow-only severity + auto-tail row
    RowLayout {
      visible: !root.wideLayout
      width: parent.width
      spacing: Style.space(6)

      Comp.SegmentedRow {
        Layout.fillWidth: true
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        fontSize: Style.font.caption
        value: root.logSeverity
        options: [
          { value: "all",   label: root.strings.t("logs.sevAll") },
          { value: "warn",  label: root.strings.t("logs.sevWarn") },
          { value: "error", label: root.strings.t("logs.sevError") }
        ]
        onSelected: function(v) { root.logSeverity = v }
      }

      ToggleSwitch {
        trackHeight: Style.space(18)
        checked: service.autoTailLogs
        foreground: root.foreground
        accent: root.accent
        onToggled: service.autoTailLogs = !service.autoTailLogs
      }
    }

    BorderSurface {
      width: parent.width
      radius: Style.cornerRadius
      implicitHeight: Style.space(410)
      color: Util.alpha(Commons.Color.background, 0.55)
      borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

      Text {
        visible: root.parsedLogLines.length === 0
        anchors.centerIn: parent
        width: parent.width - Style.space(24)
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.logFilter.trim() !== ""
          ? root.strings.t("logs.noMatches").arg(root.logFilter)
          : root.strings.t("logs.empty")
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.dim
      }

      ListView {
        id: logList
        anchors.fill: parent
        anchors.margins: Style.space(8)
        clip: true
        spacing: Style.space(2)
        model: root.parsedLogLines
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        onCountChanged: {
          if (service.autoTailLogs && count > 0) {
            Qt.callLater(function() { logList.positionViewAtEnd() })
          }
        }

        delegate: Text {
          required property var modelData
          width: logList.width - Style.space(8)
          textFormat: Text.PlainText
          wrapMode: Text.WrapAnywhere
          text: modelData.text
          color: root.lineColor(modelData.level)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }

  // ---------------------------------------------------------------
  // Structured Diagnostics (Doctor) & Live Telemetry
  // ---------------------------------------------------------------
  Column {
    visible: root.subTab === "doctor"
    width: parent.width
    spacing: Style.space(10)

    RowLayout {
      visible: !root.wideLayout
      width: parent.width
      spacing: Style.space(6)

      Button {
        bordered: true
        text: service.doctorRunning ? root.strings.t("logs.checking") : (root.doctorCards.length > 0 ? root.strings.t("logs.rerunDoctor") : root.strings.t("logs.runDoctor"))
        enabled: !service.doctorRunning
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: {
          service.runDoctor()
          service.fetchCommandPreview()
        }
      }

      Button {
        bordered: true
        text: root.strings.t("logs.copyReport")
        enabled: service.doctorData !== null || service.commandPreview !== ""
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.copyDoctorReport()
      }

      Item { Layout.fillWidth: true }
    }

    Comp.SectionCard {
      visible: root.doctorCards.length === 0
      width: parent.width
      foreground: root.foreground
      accent: root.accent

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: service.doctorRunning ? root.strings.t("logs.checking") : "Click Run Doctor to check core, Zeptun, helpers, and egress."
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.dim
        wrapMode: Text.WordWrap
      }
    }

    // 2x2 Equal-Height Health Check Grid on wide screens
    GridLayout {
      visible: root.doctorCards.length > 0
      width: parent.width
      columns: root.wideLayout ? 2 : 1
      columnSpacing: Style.space(10)
      rowSpacing: Style.space(10)

      Repeater {
        model: root.doctorCards
        delegate: Comp.SectionCard {
          required property var modelData
          Layout.fillWidth: true
          Layout.fillHeight: true
          Layout.preferredWidth: 1
          cardPadding: Style.space(10)
          tone: modelData.status === "fail" ? "urgent" : (modelData.status === "warn" ? "warning" : "normal")
          foreground: root.foreground
          accent: root.accent
          warningColor: root.warningColor
          urgent: root.urgent

          RowLayout {
            width: parent.width
            spacing: Style.space(8)

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: modelData.title
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
              color: root.foreground
            }

            Comp.StatusBadge {
              text: root.badgeLabel(modelData.status)
              status: modelData.status
              foreground: root.foreground
              accent: root.accent
              warningColor: root.warningColor
              urgent: root.urgent
              fontFamily: root.fontFamily
            }
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: modelData.detail
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            color: root.foreground
          }

          Text {
            visible: modelData.sub !== ""
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: modelData.sub
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            color: modelData.status === "warn" || modelData.status === "fail" ? root.warningColor : root.dim
          }
        }
      }
    }

    // Side-by-side Equal-Height Live Telemetry & Active Core Command Preview
    GridLayout {
      width: parent.width
      columns: root.wideLayout ? 2 : 1
      columnSpacing: Style.space(10)
      rowSpacing: Style.space(10)

      Comp.SectionCard {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        cardPadding: Style.space(10)
        foreground: root.foreground
        accent: root.accent

        PanelSectionHeader {
          text: root.strings.t("logs.telemetry").toUpperCase()
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: "State: " + service.stateMeta.label
            + (service.stateDetail !== "" ? (" (" + service.stateDetail + ")") : "")
            + "\nProcess: " + (service.processAlive ? ("Alive (PID " + service.pid + ")") : "Stopped")
            + " · Tunnel: " + (service.tunnelEstablished ? "Established" : "Not established")
            + " · Probe: " + (service.connectivityVerified ? "Verified" : "Unverified")
            + (service.activePeer !== "" ? ("\nActive Peer: " + service.activePeer) : "")
            + (service.activeOpener !== "" ? (" · Opener: " + service.activeOpener) : "")
            + (service.activeNat64 !== "" ? (" · NAT64: " + service.activeNat64) : "")
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.foreground
        }
      }

      Comp.SectionCard {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        cardPadding: Style.space(10)
        foreground: root.foreground
        accent: root.accent

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          PanelSectionHeader {
            Layout.fillWidth: true
            text: root.strings.t("logs.commandPreview").toUpperCase()
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Button {
            bordered: true
            text: root.strings.t("logs.copyCommand")
            enabled: service.commandPreview !== ""
            fontSize: Style.font.caption
            verticalPadding: Style.space(1)
            horizontalPadding: Style.space(8)
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
            onClicked: service.copyToClipboard(service.commandPreview, "CLI command")
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WrapAnywhere
          text: service.commandPreview !== "" ? service.commandPreview : "(Generating CLI command…)"
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.accent
        }
      }
    }
  }
}
