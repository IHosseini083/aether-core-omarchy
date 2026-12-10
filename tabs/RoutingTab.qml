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

  signal requestRemoveZeptun(string binaryPath)

  property bool showAdvancedRouting: false
  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property bool isTorOrPsiphon: service.sysrouteEgressKind === "tor"
    || service.sysrouteEgressKind === "psiphon"
    || Model.isTor(service.protocol)
    || Model.isPsiphon(service.protocol)
    || service.sysrouteTorPsiphonWarning !== ""

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(12)

  // Missing Zeptun install card
  Comp.SectionCard {
    visible: !service.zeptunAvailable
    width: parent.width
    tone: "urgent"
    foreground: root.foreground
    accent: root.accent
    urgent: root.urgent

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: root.strings.t("routing.missingTitle")
      font.family: root.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
      color: root.urgent
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: root.strings.t("routing.missingBody")
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      color: root.foreground
    }

    Button {
      bordered: true
      text: service.actionInProgress ? root.strings.t("routing.installing") : root.strings.t("routing.installAction")
      enabled: !service.actionInProgress
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: service.installZeptun()
    }
  }

  // Zeptun update banner
  Comp.SectionCard {
    visible: service.zeptunAvailable && service.zeptunUpdateAvailable
    width: parent.width
    tone: "accent"
    foreground: root.foreground
    accent: root.accent

    RowLayout {
      width: parent.width
      spacing: Style.space(8)

      Column {
        Layout.fillWidth: true
        spacing: Style.space(2)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.strings.t("routing.updateTitle")
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          color: root.accent
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.strings.t("routing.updateBody")
            .arg(service.zeptunVersion || "installed")
            .arg(service.zeptunPinnedVersion)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.foreground
        }
      }

      Button {
        bordered: true
        text: service.actionInProgress
          ? root.strings.t("routing.updating")
          : root.strings.t("routing.updateAction").arg(service.zeptunPinnedVersion)
        enabled: !service.actionInProgress
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.updateZeptun()
      }
    }
  }

  // Main Engine Status Card
  Comp.SectionCard {
    visible: service.zeptunAvailable
    width: parent.width
    tone: service.zeptunState === "RUNNING" ? "accent" : (service.zeptunState === "FAILED" ? "urgent" : "normal")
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
        text: service.zeptunStatusSummary
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        color: service.zeptunState === "RUNNING" ? root.accent
          : (service.zeptunState === "FAILED" ? root.urgent : root.foreground)
        wrapMode: Text.WordWrap
      }

      ToggleSwitch {
        checked: service.zeptunState === "RUNNING" || service.zeptunState === "STARTING"
        busy: service.actionInProgress || service.zeptunState === "STARTING" || service.zeptunState === "STOPPING"
        interactive: service.connected || service.zeptunState === "RUNNING" || service.zeptunState === "STARTING"
        opacity: interactive ? 1.0 : 0.45
        foreground: root.foreground
        accent: root.accent
        onToggled: service.toggleSystemRoute()
      }
    }

    RowLayout {
      width: parent.width
      spacing: Style.space(6)

      Comp.StatusBadge {
        text: service.zeptunVersion || "Zeptun"
        status: "muted"
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
      }

      Comp.StatusBadge {
        text: service.zeptunHasCapNetAdmin ? "CAP_NET_ADMIN" : "Missing capability"
        status: service.zeptunHasCapNetAdmin ? "ok" : "fail"
        foreground: root.foreground
        accent: root.accent
        warningColor: root.warningColor
        urgent: root.urgent
        fontFamily: root.fontFamily
      }

      Comp.StatusBadge {
        visible: root.isTorOrPsiphon
        text: service.zeptunCgroupIsolation
          ? root.strings.t("routing.cgroupActive")
          : (service.aetherInCgroup ? root.strings.t("routing.cgroupReady") : root.strings.t("routing.cgroupInactive"))
        status: service.zeptunCgroupIsolation ? "ok" : (service.aetherInCgroup ? "muted" : "warn")
        foreground: root.foreground
        accent: root.accent
        warningColor: root.warningColor
        urgent: root.urgent
        fontFamily: root.fontFamily
      }

      Item { Layout.fillWidth: true }
    }

    Text {
      visible: service.zeptunState === "RUNNING"
      width: parent.width
      textFormat: Text.PlainText
      text: {
        var line = service.zeptunTun + " · PID " + service.zeptunPid + " · up " + Model.formatDuration(service.zeptunUptimeSeconds)
        if (service.sysrouteEgress !== "") {
          line += " · " + Model.tunEgressLabel(service.sysrouteEgressKind, service.sysrouteEgress)
        }
        return line
      }
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      color: root.dim
      elide: Text.ElideMiddle
    }

    Text {
      visible: !service.connected && service.zeptunState !== "RUNNING"
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: root.strings.t("routing.connectFirst")
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      color: root.dim
    }

    Text {
      visible: !service.zeptunHasCapNetAdmin
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: root.strings.t("routing.capMissing").arg(service.zeptunBinary || "~/.local/share/omarchy-aether/bin/zeptun")
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      color: root.urgent
    }

    RowLayout {
      width: parent.width
      spacing: Style.space(6)

      Button {
        Layout.fillWidth: true
        bordered: true
        text: root.strings.t("routing.start")
        enabled: service.connected && service.zeptunState !== "RUNNING" && service.zeptunState !== "STARTING" && !service.actionInProgress
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.systemRouteStart()
      }

      Button {
        Layout.fillWidth: true
        bordered: true
        text: root.strings.t("routing.stop")
        enabled: (service.zeptunState === "RUNNING" || service.zeptunState === "STARTING") && !service.actionInProgress
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.systemRouteStop()
      }

      Button {
        Layout.fillWidth: true
        bordered: true
        text: root.strings.t("routing.restart")
        enabled: service.zeptunState === "RUNNING" && service.connected && !service.actionInProgress
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: service.systemRouteRestart()
      }
    }
  }

  // Tor / Psiphon routing status & 1-click TCP-only defaults
  Comp.SectionCard {
    visible: service.zeptunAvailable && root.isTorOrPsiphon
    width: parent.width
    tone: service.zeptunCgroupIsolation ? "accent" : "warning"
    foreground: root.foreground
    accent: root.accent
    warningColor: root.warningColor
    urgent: root.urgent

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: service.zeptunCgroupIsolation
        ? root.strings.t("routing.torPsiphonIsolatedTitle")
        : root.strings.t("routing.torPsiphonTitle")
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      color: service.zeptunCgroupIsolation ? root.accent : root.warningColor
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: service.zeptunCgroupIsolation
        ? root.strings.t("routing.torPsiphonIsolatedBody")
        : root.strings.t("routing.torPsiphonBody")
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      color: root.foreground
    }

    Button {
      visible: service.sysrouteEgressKind === "tor" || service.sysrouteEgressKind === "psiphon"
      bordered: true
      text: root.strings.t("routing.applySafeDefaults")
      enabled: !service.actionInProgress
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: service.setMany({
        sysroute_fake_ip: "1",
        sysroute_udp_mode: "off"
      }, "Applying Tor/Psiphon routing defaults…")
    }
  }

  // Basic vs Advanced toggle for Routing settings
  RowLayout {
    visible: service.zeptunAvailable
    width: parent.width
    spacing: Style.space(6)

    PanelSectionHeader {
      Layout.fillWidth: true
      text: root.strings.t("routing.sectionProfile").toUpperCase()
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Button {
      bordered: true
      selected: root.showAdvancedRouting
      text: root.showAdvancedRouting ? root.strings.t("settings.advanced") : root.strings.t("settings.basic")
      fontSize: Style.font.caption
      verticalPadding: Style.space(2)
      horizontalPadding: Style.space(8)
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: root.showAdvancedRouting = !root.showAdvancedRouting
    }
  }

  // Data-driven Routing sections
  Column {
    visible: service.zeptunAvailable
    width: parent.width
    spacing: Style.space(10)

    Repeater {
      model: Model.routingSectionItems("profile", root.showAdvancedRouting)
      delegate: Comp.SettingControl {
        required property var modelData
        width: parent.width
        schema: modelData
        service: root.service
        strings: root.strings
        foreground: root.foreground
        accent: root.accent
        urgent: root.urgent
        fontFamily: root.fontFamily
      }
    }

    PanelSeparator { width: parent.width }

    PanelSectionHeader {
      text: root.strings.t("routing.sectionDns").toUpperCase()
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Repeater {
      model: Model.routingSectionItems("dns", root.showAdvancedRouting)
      delegate: Comp.SettingControl {
        required property var modelData
        width: parent.width
        schema: modelData
        service: root.service
        strings: root.strings
        foreground: root.foreground
        accent: root.accent
        urgent: root.urgent
        fontFamily: root.fontFamily
      }
    }

    PanelSeparator { width: parent.width }

    PanelSectionHeader {
      text: root.strings.t("routing.sectionStack").toUpperCase()
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Repeater {
      model: Model.routingSectionItems("stack", root.showAdvancedRouting)
      delegate: Comp.SettingControl {
        required property var modelData
        width: parent.width
        schema: modelData
        service: root.service
        strings: root.strings
        foreground: root.foreground
        accent: root.accent
        urgent: root.urgent
        fontFamily: root.fontFamily
      }
    }

    PanelSeparator {
      visible: root.showAdvancedRouting
      width: parent.width
    }

    PanelSectionHeader {
      visible: root.showAdvancedRouting
      text: root.strings.t("routing.sectionEngine").toUpperCase()
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Repeater {
      model: Model.routingSectionItems("engine", root.showAdvancedRouting)
      delegate: Comp.SettingControl {
        required property var modelData
        width: parent.width
        schema: modelData
        service: root.service
        strings: root.strings
        foreground: root.foreground
        accent: root.accent
        urgent: root.urgent
        fontFamily: root.fontFamily
      }
    }

    // Engine Binary Card (always reachable to inspect/remove Zeptun)
    PanelSeparator { width: parent.width }

    Comp.SectionCard {
      width: parent.width
      cardPadding: Style.space(10)
      foreground: root.foreground
      accent: root.accent

      RowLayout {
        width: parent.width
        spacing: Style.space(8)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: service.zeptunBinary || "Zeptun"
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.dim
          elide: Text.ElideMiddle
        }

        Button {
          bordered: true
          text: root.strings.t("routing.remove")
          enabled: !service.actionInProgress
          fontSize: Style.font.caption
          verticalPadding: Style.space(2)
          horizontalPadding: Style.space(8)
          foreground: root.urgent
          accent: root.urgent
          fontFamily: root.fontFamily
          onClicked: root.requestRemoveZeptun(service.zeptunBinary || "zeptun")
        }
      }
    }
  }
}
