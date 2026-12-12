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
  property string confirmAction: "" // "removeCore" | "removeZeptun" | "resetAll" | "importConfig" | "unenrollTeam"
  property string confirmTarget: ""
  readonly property bool confirmOpen: confirmAction !== ""

  readonly property color foreground: bar ? bar.foreground : Commons.Color.popups.text
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color warningColor: Commons.Color.warning
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property bool hasWarningState: (aether.statusLoaded && !aether.installed)
    || aether.connectionState === "failed"
    || aether.connectionState === "degraded"
    || aether.lastError !== ""

  readonly property color barGlyphColor: {
    if ((aether.statusLoaded && !aether.installed) || aether.connectionState === "failed" || aether.lastError !== "") return urgent
    if (aether.connectionState === "degraded") return warningColor
    if (aether.connectionState === "connected") return accent
    if (aether.isTransitional || aether.running) return foreground
    return dim
  }

  readonly property string heroMetaText: {
    if (!aether.statusLoaded) return i18n.t("status.loading")
    if (!aether.installed) return i18n.t("hero.missingCore")
    if (aether.connectionState === "connected") {
      var gateway = Model.formatColo(aether.colo, aether.loc)
      if (aether.zeptunState === "RUNNING") {
        return i18n.t("hero.connectedTun").arg(aether.protocolDisplay).arg(gateway)
      }
      return i18n.t("hero.connected").arg(aether.protocolDisplay).arg(gateway)
    }
    if (aether.connectionState === "failed") {
      return aether.connectionError !== "" ? aether.connectionError : i18n.t("status.failed")
    }
    if (aether.stateDetail !== "" && aether.connectionState !== "disconnected") {
      return aether.stateDetail
    }
    return aether.protocolDisplay + " · " + i18n.t("hero.ready")
  }

  readonly property bool wideLayout: panel.contentWidth >= Style.space(580)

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
    else if (act === "resetAll") {
      aether.discardDrafts()
      aether.resetAllConfig()
    } else if (act === "importConfig") {
      aether.discardDrafts()
      aether.importConfig(tgt)
    } else if (act === "unenrollTeam") aether.unenrollZeroTrustTeam(tgt)
  }

  function switchTab(tabName) {
    currentTab = tabName
    flick.contentY = 0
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
          active: aether.connectionState === "connected"
          connecting: aether.isTransitional
          crossed: aether.connectionState === "disconnected"
          warning: root.hasWarningState
          routed: aether.zeptunState === "RUNNING"
        }
      }
    }
    active: aether.connectionState === "connected"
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
    contentWidth: panel.fittedContentWidth(Style.space(800))
    contentHeight: panel.fittedContentHeight(
      pinnedHeader.implicitHeight + scrollBody.implicitHeight + pinnedFooter.implicitHeight + Style.space(28),
      Style.space(660)
    )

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

      Shortcut {
        sequence: StandardKey.Save
        enabled: root.opened && !root.confirmOpen && aether.draftCount > 0 && aether.draftErrorCount === 0 && !aether.savingDrafts
        onActivated: aether.applyDrafts()
      }

      ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // =============================================================
        // 1. Pinned Top Header & Navigation Bar (never scrolls away)
        // =============================================================
        Item {
          id: pinnedHeader
          Layout.fillWidth: true
          implicitHeight: headerCol.implicitHeight + Style.space(18)

          Column {
            id: headerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: Style.space(12)
            anchors.rightMargin: Style.space(12)
            anchors.topMargin: Style.space(10)
            spacing: Style.space(8)

            RowLayout {
              width: parent.width
              spacing: Style.space(10)

              AetherIcon {
                iconSize: Style.space(24)
                color: root.foreground
                accentColor: root.accent
                badgeColor: root.urgent
                active: aether.connectionState === "connected"
                connecting: aether.isTransitional
                crossed: aether.connectionState === "disconnected"
                warning: root.hasWarningState
                routed: aether.zeptunState === "RUNNING"
              }

              Column {
                Layout.fillWidth: true
                spacing: Style.space(1)

                RowLayout {
                  width: parent.width
                  spacing: Style.space(6)

                  Text {
                    textFormat: Text.PlainText
                    text: i18n.t("hero.title")
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.subtitle
                    font.bold: true
                    color: root.foreground
                  }

                  Comp.StatusBadge {
                    text: aether.stateMeta.label
                    status: aether.stateMeta.tone
                    foreground: root.foreground
                    accent: root.accent
                    warningColor: root.warningColor
                    urgent: root.urgent
                    fontFamily: root.fontFamily
                  }

                  Item { Layout.fillWidth: true }
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: root.heroMetaText
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  color: aether.connectionState === "failed" ? root.urgent : root.dim
                  elide: Text.ElideRight
                }
              }

              // Inline horizontal tab navigation on wide screens
              Comp.SegmentedRow {
                visible: root.wideLayout
                Layout.preferredWidth: Style.space(310)
                foreground: root.foreground
                accent: root.accent
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                value: root.currentTab
                options: [
                  { value: "controls", label: i18n.t("tab.tunnel") },
                  { value: "routing",  label: i18n.t("tab.routing"),  dot: aether.zeptunUpdateAvailable || aether.hasRoutingDrafts },
                  { value: "settings", label: i18n.t("tab.settings"), dot: aether.coreUpdateAvailable || aether.hasSettingsDrafts || (aether.team !== "" && !aether.teamEnrolled) },
                  { value: "logs",     label: i18n.t("tab.logs") }
                ]
                onSelected: function(v) { root.switchTab(v) }
              }

              Button {
                visible: aether.running && aether.installed
                bordered: true
                text: i18n.t("hero.restart")
                enabled: !aether.actionInProgress && !aether.installing
                fontSize: Style.font.caption
                verticalPadding: Style.space(3)
                horizontalPadding: Style.space(8)
                foreground: root.foreground
                accent: root.accent
                fontFamily: root.fontFamily
                onClicked: aether.restartAether()
              }

              ToggleSwitch {
                checked: aether.running
                busy: aether.actionInProgress || aether.installing || aether.connectionState === "starting" || aether.connectionState === "stopping"
                interactive: aether.installed
                opacity: aether.installed ? 1.0 : 0.45
                foreground: root.foreground
                accent: root.accent
                onToggled: aether.toggleAether()
              }
            }

            // Stacked tab navigation fallback on narrow screens
            Comp.SegmentedRow {
              visible: !root.wideLayout
              width: parent.width
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              value: root.currentTab
              options: [
                { value: "controls", label: i18n.t("tab.tunnel") },
                { value: "routing",  label: i18n.t("tab.routing"),  dot: aether.zeptunUpdateAvailable || aether.hasRoutingDrafts },
                { value: "settings", label: i18n.t("tab.settings"), dot: aether.coreUpdateAvailable || aether.hasSettingsDrafts || (aether.team !== "" && !aether.teamEnrolled) },
                { value: "logs",     label: i18n.t("tab.logs") }
              ]
              onSelected: function(v) { root.switchTab(v) }
            }
          }

          PanelSeparator {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: Style.space(12)
            anchors.rightMargin: Style.space(12)
          }
        }

        // =============================================================
        // 2. Scrollable Middle Workspace
        // =============================================================
        Flickable {
          id: flick
          Layout.fillWidth: true
          Layout.fillHeight: true
          contentWidth: width
          contentHeight: scrollBody.implicitHeight + Style.space(20)
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          flickableDirection: Flickable.VerticalFlick
          interactive: contentHeight > height
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          Column {
            id: scrollBody
            width: parent.width - Style.space(24)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Style.space(10)
            spacing: Style.space(10)

            // Global Zero Trust OTP Entry Banner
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
              cardPadding: Style.space(10)
              foreground: root.foreground
              accent: root.accent
              urgent: root.urgent

              RowLayout {
                width: parent.width
                spacing: Style.space(10)

                Column {
                  Layout.fillWidth: true
                  spacing: Style.space(2)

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
          }
        }

        // =============================================================
        // 3. Pinned Sticky Bottom Dock (Save Bar + Toast + Footer)
        // =============================================================
        Item {
          id: pinnedFooter
          Layout.fillWidth: true
          implicitHeight: footerCol.implicitHeight + Style.space(16)

          PanelSeparator {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: Style.space(12)
            anchors.rightMargin: Style.space(12)
          }

          Column {
            id: footerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: Style.space(12)
            anchors.rightMargin: Style.space(12)
            anchors.topMargin: Style.space(8)
            spacing: Style.space(6)

            // Persistent Sticky Unsaved Changes Bar (always visible across tabs & scroll)
            Comp.SectionCard {
              visible: aether.draftCount > 0
              width: parent.width
              cardPadding: Style.space(8)
              tone: aether.draftErrorCount > 0 ? "urgent" : "accent"
              foreground: root.foreground
              accent: root.accent
              warningColor: root.warningColor
              urgent: root.urgent

              RowLayout {
                width: parent.width
                spacing: Style.space(8)

                Column {
                  Layout.fillWidth: true
                  spacing: Style.space(1)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: aether.draftErrorCount > 0
                      ? i18n.tn("settings.fixValidation", aether.draftErrorCount).arg(Commons.I18n.formatNumber(aether.draftErrorCount))
                      : i18n.tn("settings.unsavedCount", aether.draftCount).arg(Commons.I18n.formatNumber(aether.draftCount))
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                    color: aether.draftErrorCount > 0 ? root.urgent : root.accent
                  }

                  Text {
                    visible: aether.draftSummaryText !== ""
                    width: parent.width
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: aether.draftSummaryText
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    color: root.dim
                  }
                }

                Button {
                  bordered: true
                  text: i18n.t("settings.discardChanges")
                  enabled: !aether.savingDrafts
                  fontSize: Style.font.caption
                  verticalPadding: Style.space(3)
                  horizontalPadding: Style.space(9)
                  foreground: root.dim
                  accent: root.urgent
                  fontFamily: root.fontFamily
                  onClicked: aether.discardDrafts()
                }

                Button {
                  bordered: true
                  selected: aether.draftErrorCount === 0
                  text: aether.savingDrafts ? i18n.t("settings.saving") : i18n.t("settings.applyChanges")
                  enabled: aether.draftErrorCount === 0 && !aether.savingDrafts
                  fontSize: Style.font.caption
                  verticalPadding: Style.space(3)
                  horizontalPadding: Style.space(12)
                  foreground: root.foreground
                  accent: root.accent
                  fontFamily: root.fontFamily
                  onClicked: aether.applyDrafts()
                }
              }
            }

            // Global Action Status / Error Feedback
            Comp.SectionCard {
              visible: aether.actionStatus !== "" || aether.lastError !== ""
              width: parent.width
              cardPadding: Style.space(7)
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

            // Compact Horizontal Footer
            RowLayout {
              width: parent.width
              spacing: Style.space(6)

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

              Text {
                visible: root.wideLayout
                textFormat: Text.PlainText
                text: aether.draftCount > 0
                  ? "Ctrl+S save · 1-4 tabs · Esc close"
                  : "1-4 tabs · r refresh · Esc close"
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                color: root.dim
              }
            }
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
      wideLayout: root.wideLayout
      foreground: root.foreground
      accent: root.accent
      warningColor: root.warningColor
      urgent: root.urgent
      fontFamily: root.fontFamily
      onOpenRoutingTab: root.switchTab("routing")
      onOpenCoreLogs: {
        root.initialLogsSubTab = "core"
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
      wideLayout: root.wideLayout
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
      wideLayout: root.wideLayout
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
      wideLayout: root.wideLayout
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
