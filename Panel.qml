import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "components" as Comp
import "tabs" as Tabs

Panel {
  id: root

  moduleName: "cluvex.aether"
  ipcTarget: "cluvex.aether"
  manageIpc: false

  property string currentTab: "controls" // "controls" | "routing" | "settings" | "logs"
  property string initialSettingsCategory: "all"
  property string initialLogsSubTab: "core"

  // Single unified confirmation dialog state
  property string confirmAction: "" // "removeCore" | "removeZeptun" | "resetAll" | "importConfig"
  property string confirmTarget: ""
  readonly property bool confirmOpen: confirmAction !== ""

  readonly property color foreground: bar ? bar.foreground : Commons.Color.popups.text
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color warningColor: Commons.Color.warning
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property color barGlyphColor: {
    if ((aether.statusLoaded && !aether.installed) || aether.lastError !== "") return urgent
    if (aether.connected) return accent
    if (aether.running) return foreground
    return dim
  }

  readonly property string heroMetaText: {
    if (!aether.statusLoaded) return i18n.t("status.loading")
    if (!aether.installed) return i18n.t("hero.missingCore")
    if (!aether.running) return i18n.t("hero.disconnected")
    if (!aether.connected) return i18n.t("hero.connecting").arg(aether.protocolDisplay)
    var gateway = Model.formatColo(aether.colo, aether.loc)
    if (aether.zeptunState === "RUNNING") {
      return i18n.t("hero.connectedTun").arg(aether.protocolDisplay).arg(gateway)
    }
    return i18n.t("hero.connected").arg(aether.protocolDisplay).arg(gateway)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations {
    id: i18n
    directory: Qt.resolvedUrl("i18n")
  }

  Service {
    id: aether
    panelOpen: root.opened
    logsActive: root.currentTab === "logs"
  }

  function openConfirm(action, target) {
    confirmAction = action
    confirmTarget = target || ""
    confirmDialog.selectedIndex = 1
  }

  function closeConfirm() {
    confirmAction = ""
    confirmTarget = ""
  }

  function executeConfirm() {
    var act = confirmAction
    var tgt = confirmTarget
    closeConfirm()
    if (act === "removeCore") aether.removeCore(tgt)
    else if (act === "removeZeptun") aether.removeZeptun(tgt)
    else if (act === "resetAll") aether.resetAllConfig()
    else if (act === "importConfig") aether.importConfig(tgt)
    else if (act === "unenrollTeam") aether.unenrollZeroTrustTeam(tgt)
  }

  function switchTab(tabName) {
    currentTab = tabName
    if (tabName === "logs") {
      aether.fetchLogs()
      if (initialLogsSubTab === "doctor") {
        aether.runDoctor()
        aether.fetchCommandPreview()
      }
    }
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { aether.refresh(true); if (root.currentTab === "logs") aether.fetchLogs(); return "ok" }
    function start(): string { aether.startAether(); return "ok" }
    function stop(): string { aether.stopAether(); return "ok" }
    function restart(): string { aether.restartAether(); return "ok" }
    function systemRouteStatus(): string { return aether.zeptunStatusSummary }
    function systemRouteStart(): string { aether.systemRouteStart(); return "ok" }
    function systemRouteStop(): string { aether.systemRouteStop(); return "ok" }
    function systemRouteRestart(): string { aether.systemRouteRestart(); return "ok" }
    function tab(t: string): string {
      var settingsCategories = ["core", "network", "tls", "circumvention", "zerotrust", "modified"]
      if (t === "cores" || settingsCategories.indexOf(t) !== -1) {
        root.initialSettingsCategory = t === "cores" ? "core" : t
        root.switchTab("settings")
      } else if (t === "controls" || t === "tunnel") {
        root.switchTab("controls")
      } else if (t === "routing" || t === "settings" || t === "logs") {
        root.switchTab(t)
      } else if (t === "doctor") {
        root.initialLogsSubTab = "doctor"
        root.switchTab("logs")
      }
      return "ok"
    }
    function status(): string { return aether.statusSummary }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    iconComponent: Component {
      Item {
        AetherIcon {
          anchors.centerIn: parent
          iconSize: Style.space(16)
          color: root.barGlyphColor
          accentColor: root.accent
          badgeColor: root.urgent
          active: aether.connected
          connecting: aether.running && !aether.connected
          crossed: !aether.running
          warning: (aether.statusLoaded && !aether.installed) || aether.lastError !== ""
          routed: aether.zeptunState === "RUNNING"
        }
      }
    }
    active: aether.connected
    activeColor: root.barGlyphColor
    tooltipText: aether.statusSummary

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) {
        aether.toggleAether()
      } else if (buttonCode === Qt.MiddleButton) {
        aether.refresh(true)
      } else {
        root.toggle()
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(440))
    contentHeight: panel.fittedContentHeight(mainColumn.implicitHeight + Style.space(12), Style.space(780))

    onOpenChanged: {
      if (open) {
        aether.refresh(false)
        if (root.currentTab === "logs") aether.fetchLogs()
      }
    }

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      readonly property Item focusedItem: Window.activeFocusItem
      readonly property bool textInputFocused: focusedItem !== null && focusedItem !== undefined
        && (focusedItem instanceof TextInput || focusedItem instanceof TextEdit)
      blocked: textInputFocused || root.confirmOpen
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t, modifiers) {
        if (modifiers & (Qt.AltModifier | Qt.MetaModifier | Qt.ControlModifier)) return
        if (t === "1") root.switchTab("controls")
        else if (t === "2") root.switchTab("routing")
        else if (t === "3") root.switchTab("settings")
        else if (t === "4") root.switchTab("logs")
        else if (t === "r") aether.refresh(true)
        else if (t === "/" && root.currentTab === "settings" && tabLoader.item && tabLoader.item.focusSearch) {
          tabLoader.item.focusSearch()
        }
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: mainColumn.implicitHeight + Style.space(24)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: mainColumn
          width: parent.width - Style.space(20)
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.top: parent.top
          anchors.topMargin: Style.space(12)
          spacing: Style.space(12)

          // Hero Banner — real live status instead of novelty phrases
          PanelHero {
            width: parent.width
            title: i18n.t("hero.title")
            meta: root.heroMetaText
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: Component {
              AetherIcon {
                iconSize: Style.space(28)
                color: root.foreground
                accentColor: root.accent
                badgeColor: root.urgent
                active: aether.connected
                connecting: aether.running && !aether.connected
                crossed: !aether.running
                warning: (aether.statusLoaded && !aether.installed) || aether.lastError !== ""
                routed: aether.zeptunState === "RUNNING"
              }
            }
            trailingControl: Component {
              ToggleSwitch {
                checked: aether.running
                busy: aether.actionInProgress || aether.installing
                interactive: aether.installed
                opacity: aether.installed ? 1.0 : 0.45
                foreground: root.foreground
                accent: root.accent
                onToggled: aether.toggleAether()
              }
            }
          }

          // Bordered 4-Tab Navigation Bar
          Comp.SegmentedRow {
            width: parent.width
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
            value: root.currentTab
            options: [
              { value: "controls", label: i18n.t("tab.tunnel") },
              { value: "routing",  label: i18n.t("tab.routing"),  dot: aether.zeptunUpdateAvailable },
              { value: "settings", label: i18n.t("tab.settings"), dot: aether.coreUpdateAvailable || (aether.team !== "" && !aether.teamEnrolled) },
              { value: "logs",     label: i18n.t("tab.logs") }
            ]
            onSelected: function(v) { root.switchTab(v) }
          }

          // Global Zero Trust OTP Entry Banner (stays accessible even if user closed
          // the popup to check email and reopened on another tab)
          Comp.SectionCard {
            visible: (aether.enrollState === "awaiting_code" || aether.enrollState === "verifying")
              && !(root.currentTab === "settings" && root.initialSettingsCategory === "zerotrust")
            width: parent.width
            tone: "accent"
            cardPadding: Style.space(10)
            foreground: root.foreground
            accent: root.accent
            warningColor: root.warningColor
            urgent: root.urgent

            RowLayout {
              width: parent.width
              spacing: Style.space(6)

              Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: i18n.t("zerotrust.bannerTitle").arg(aether.enrollTeam)
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
                color: root.accent
                elide: Text.ElideRight
              }

              Comp.StatusBadge {
                visible: aether.enrollState === "awaiting_code" && aether.enrollSecondsLeft > 0
                text: Model.formatDuration(aether.enrollSecondsLeft)
                status: aether.enrollSecondsLeft < 60 ? "warn" : "accent"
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
              text: aether.enrollState === "verifying"
                ? (aether.enrollMessage || i18n.t("zerotrust.enrolling"))
                : i18n.t("zerotrust.codePrompt")
                    .arg(aether.enrollEmail || "your email")
                    .arg(aether.enrollAttempt > 0 ? aether.enrollAttempt : 1)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              color: root.foreground
            }

            Text {
              visible: aether.enrollError !== ""
              width: parent.width
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: aether.enrollError
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              color: root.urgent
            }

            RowLayout {
              visible: aether.enrollState === "awaiting_code"
              width: parent.width
              spacing: Style.space(6)

              TextField {
                id: globalOtpField
                Layout.fillWidth: true
                placeholderText: i18n.t("zerotrust.codePlaceholder")
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                foreground: root.foreground
                accent: root.accent
                onAccepted: {
                  aether.submitZeroTrustCode(text)
                  text = ""
                }
              }

              Button {
                bordered: true
                text: i18n.t("zerotrust.verifyCode")
                enabled: globalOtpField.text.trim() !== ""
                foreground: root.foreground
                accent: root.accent
                fontFamily: root.fontFamily
                onClicked: {
                  aether.submitZeroTrustCode(globalOtpField.text)
                  globalOtpField.text = ""
                }
              }

              Button {
                bordered: true
                text: i18n.t("zerotrust.cancel")
                foreground: root.dim
                accent: root.urgent
                fontFamily: root.fontFamily
                onClicked: {
                  globalOtpField.text = ""
                  aether.cancelZeroTrustEnroll()
                }
              }
            }
          }

          // Missing Core Alert Banner
          Comp.SectionCard {
            visible: aether.statusLoaded && !aether.installed
            width: parent.width
            tone: "urgent"
            foreground: root.foreground
            accent: root.accent
            urgent: root.urgent

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: i18n.t("missingCore.title")
              color: root.urgent
              font.bold: true
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: i18n.t("missingCore.body")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Button {
              bordered: true
              text: aether.installing ? i18n.t("missingCore.downloading") : i18n.t("missingCore.action")
              enabled: !aether.installing
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              onClicked: aether.installAether()
            }
          }

          // Active Tab View (instantiates only the visible tab)
          Loader {
            id: tabLoader
            width: parent.width
            sourceComponent: root.currentTab === "controls" ? tunnelTabComp
              : root.currentTab === "routing" ? routingTabComp
              : root.currentTab === "settings" ? settingsTabComp
              : logsTabComp
          }

          // Global Action Status / Error Feedback
          Comp.SectionCard {
            visible: aether.actionStatus !== "" || aether.lastError !== ""
            width: parent.width
            cardPadding: Style.space(8)
            tone: aether.lastError !== "" ? "urgent" : "accent"
            foreground: root.foreground
            accent: root.accent
            urgent: root.urgent

            RowLayout {
              width: parent.width
              spacing: Style.space(6)

              Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: aether.lastError !== "" ? aether.lastError : aether.actionStatus
                color: aether.lastError !== "" ? root.urgent : root.accent
                font.pixelSize: Style.font.caption
                font.family: root.fontFamily
                horizontalAlignment: aether.lastError !== "" ? Text.AlignLeft : Text.AlignHCenter
                wrapMode: Text.WordWrap
              }

              Button {
                visible: aether.lastError !== ""
                bordered: true
                text: "×"
                tooltipText: "Dismiss"
                fontSize: Style.font.caption
                verticalPadding: Style.space(1)
                horizontalPadding: Style.space(6)
                foreground: root.urgent
                accent: root.urgent
                fontFamily: root.fontFamily
                onClicked: aether.clearFeedback()
              }
            }
          }

          // Version Footer
          RowLayout {
            width: parent.width
            spacing: Style.space(6)

            Item { Layout.fillWidth: true }

            Text {
              textFormat: Text.PlainText
              text: i18n.t("footer.plugin").arg(aether.pluginVersion)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              color: root.dim
            }

            Text {
              textFormat: Text.PlainText
              text: "·"
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              color: root.dim
            }

            Text {
              textFormat: Text.PlainText
              text: aether.binaryVersion !== "" ? aether.binaryVersion : (aether.statusLoaded ? i18n.t("footer.coreMissing") : "…")
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              color: (!aether.statusLoaded || aether.installed) ? root.dim : root.urgent
            }

            Text {
              visible: aether.zeptunAvailable && aether.zeptunVersion !== ""
              textFormat: Text.PlainText
              text: "· " + aether.zeptunVersion
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              color: root.dim
            }

            Item { Layout.fillWidth: true }
          }
        }
      }

      // Single Reusable Confirm Dialog (with keyboard handling)
      ConfirmDialog {
        id: confirmDialog
        anchors.fill: parent
        opened: root.confirmOpen
        focus: root.confirmOpen
        message: {
          if (root.confirmAction === "removeCore") return i18n.t("confirm.removeCore").arg(root.confirmTarget)
          if (root.confirmAction === "removeZeptun") return i18n.t("confirm.removeZeptun").arg(root.confirmTarget)
          if (root.confirmAction === "resetAll") return i18n.t("confirm.resetAll")
          if (root.confirmAction === "importConfig") return i18n.t("confirm.importConfig").arg(root.confirmTarget)
          if (root.confirmAction === "unenrollTeam") return i18n.t("confirm.unenrollTeam").arg(root.confirmTarget)
          return ""
        }
        confirmText: {
          if (root.confirmAction === "resetAll") return i18n.t("confirm.reset")
          if (root.confirmAction === "importConfig") return i18n.t("confirm.import")
          return i18n.t("confirm.remove")
        }
        background: Commons.Color.popups.background
        foreground: root.foreground
        selectedText: root.confirmAction === "resetAll" ? root.urgent : root.accent
        fontFamily: root.fontFamily
        Keys.onPressed: function(event) {
          if (confirmDialog.handleKey(event)) event.accepted = true
        }
        onCanceled: root.closeConfirm()
        onConfirmed: root.executeConfirm()
      }
    }
  }

  Component {
    id: tunnelTabComp
    Tabs.TunnelTab {
      service: aether
      strings: i18n
      foreground: root.foreground
      accent: root.accent
      warningColor: root.warningColor
      urgent: root.urgent
      fontFamily: root.fontFamily
      onOpenRoutingTab: root.switchTab("routing")
      onOpenDoctorView: {
        root.initialLogsSubTab = "doctor"
        root.switchTab("logs")
      }
      onOpenZeroTrustSetup: {
        root.initialSettingsCategory = "zerotrust"
        root.switchTab("settings")
      }
    }
  }

  Component {
    id: routingTabComp
    Tabs.RoutingTab {
      service: aether
      strings: i18n
      foreground: root.foreground
      accent: root.accent
      warningColor: root.warningColor
      urgent: root.urgent
      fontFamily: root.fontFamily
      onRequestRemoveZeptun: function(path) { root.openConfirm("removeZeptun", path) }
    }
  }

  Component {
    id: settingsTabComp
    Tabs.SettingsTab {
      service: aether
      strings: i18n
      category: root.initialSettingsCategory
      foreground: root.foreground
      accent: root.accent
      warningColor: root.warningColor
      urgent: root.urgent
      fontFamily: root.fontFamily
      onCategoryChanged: root.initialSettingsCategory = category
      onRequestRemoveCore: function(path) { root.openConfirm("removeCore", path) }
      onRequestResetAll: root.openConfirm("resetAll", "")
      onRequestImportConfig: function(path) { root.openConfirm("importConfig", path) }
      onRequestUnenrollTeam: function(teamName) { root.openConfirm("unenrollTeam", teamName) }
    }
  }

  Component {
    id: logsTabComp
    Tabs.LogsTab {
      service: aether
      strings: i18n
      subTab: root.initialLogsSubTab
      foreground: root.foreground
      accent: root.accent
      warningColor: root.warningColor
      urgent: root.urgent
      fontFamily: root.fontFamily
      onSubTabChanged: root.initialLogsSubTab = subTab
    }
  }
}
