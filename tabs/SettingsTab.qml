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

  property string category: "all" // "all" | "core" | "network" | "tls" | "circumvention" | "zerotrust" | "modified"
  property bool showAdvanced: false
  property string searchQuery: ""

  signal requestRemoveCore(string binaryPath)
  signal requestResetAll()
  signal requestImportConfig(string filePath)
  signal requestUnenrollTeam(string teamName)

  function focusSearch() {
    searchInput.forceActiveFocus()
  }

  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property int totalSettingsCount: Model.settingsTabCount()
  readonly property int modifiedCount: {
    var _rev = service.configRevision
    return Model.countModifiedSettings(service.config, service.secretFlags, true)
  }
  readonly property string activePresetId: {
    var _rev = service.configRevision
    return Model.detectActivePreset(service.config)
  }
  readonly property var filteredSettings: {
    var _rev = service.configRevision
    return Model.filterSchema(root.searchQuery, root.category, root.showAdvanced, service.config, service.secretFlags, false)
  }
  readonly property bool showCoreAdmin: root.searchQuery.trim() === "" && (root.category === "all" || root.category === "core")

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(12)

  // ---------------------------------------------------------------
  // 1. Presets Strip
  // ---------------------------------------------------------------
  Comp.SectionCard {
    width: parent.width
    cardPadding: Style.space(10)
    foreground: root.foreground
    accent: root.accent

    RowLayout {
      width: parent.width
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("settings.presets").toUpperCase()
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.dim
      }

      Item { Layout.fillWidth: true }

      Comp.StatusBadge {
        text: root.activePresetId !== ""
          ? root.strings.t("settings.activePreset").arg(Model.PRESETS[root.activePresetId].name)
          : (root.modifiedCount > 0
              ? root.strings.tn("settings.modifiedCount", root.modifiedCount).arg(Commons.I18n.formatNumber(root.modifiedCount))
              : root.strings.t("settings.factoryDefaults"))
        status: root.activePresetId !== "" ? "accent" : (root.modifiedCount > 0 ? "warn" : "muted")
        foreground: root.foreground
        accent: root.accent
        warningColor: root.warningColor
        urgent: root.urgent
        fontFamily: root.fontFamily
      }
    }

    Comp.SegmentedRow {
      width: parent.width
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      fontSize: Style.font.caption
      value: root.activePresetId
      options: [
        { value: "default",        label: "Default" },
        { value: "stealth",        label: "Stealth" },
        { value: "speed",          label: "Speed" },
        { value: "tor_multihop",   label: "Tor" },
        { value: "psiphon_bypass", label: "Psiphon" }
      ]
      onSelected: function(v) { service.applyPreset(v) }
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      text: Model.getPresetDescription(root.activePresetId)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      color: root.dim
    }
  }

  // ---------------------------------------------------------------
  // 2. Search + Advanced + Reset Bar
  // ---------------------------------------------------------------
  RowLayout {
    width: parent.width
    spacing: Style.space(6)

    TextField {
      id: searchInput
      Layout.fillWidth: true
      placeholderText: root.strings.t("settings.searchPlaceholder").arg(Commons.I18n.formatNumber(root.totalSettingsCount))
      text: root.searchQuery
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      foreground: root.foreground
      accent: root.accent
      onTextChanged: root.searchQuery = text
    }

    Button {
      visible: root.searchQuery !== ""
      bordered: true
      text: root.strings.t("settings.clear")
      fontSize: Style.font.caption
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: {
        root.searchQuery = ""
        searchInput.text = ""
      }
    }

    Button {
      bordered: true
      selected: root.showAdvanced
      text: root.strings.t("settings.advanced")
      fontSize: Style.font.caption
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: root.showAdvanced = !root.showAdvanced
    }

    Button {
      bordered: true
      text: root.strings.t("settings.resetAll")
      fontSize: Style.font.caption
      enabled: root.modifiedCount > 0 && !service.actionInProgress
      foreground: root.modifiedCount > 0 ? root.urgent : root.dim
      accent: root.urgent
      fontFamily: root.fontFamily
      onClicked: root.requestResetAll()
    }
  }

  // ---------------------------------------------------------------
  // 3. Category Pills (Routing lives in RoutingTab — no duplication)
  // ---------------------------------------------------------------
  GridLayout {
    width: parent.width
    columns: 4
    rowSpacing: Style.space(4)
    columnSpacing: Style.space(4)

    Repeater {
      model: [
        { id: "all",           label: "All" },
        { id: "core",          label: service.coreUpdateAvailable ? "Core •" : "Core" },
        { id: "network",       label: "Network" },
        { id: "tls",           label: "TLS 1.3" },
        { id: "circumvention", label: "Bypass" },
        { id: "zerotrust",     label: (service.team !== "" && !service.teamEnrolled) || service.enrollState === "awaiting_code" ? "Zero Trust •" : "Zero Trust" },
        { id: "modified",      label: root.modifiedCount > 0 ? ("Modified (" + root.modifiedCount + ")") : "Modified" }
      ]
      delegate: Button {
        required property var modelData
        Layout.fillWidth: true
        Layout.columnSpan: modelData.id === "modified" ? 2 : 1
        bordered: true
        text: modelData.label
        fontSize: Style.font.caption
        selected: root.category === modelData.id
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: root.category = modelData.id
      }
    }
  }

  // ---------------------------------------------------------------
  // 4. Active Core & Discovered Binaries (in All / Core when not searching)
  // ---------------------------------------------------------------
  Column {
    visible: root.showCoreAdmin
    width: parent.width
    spacing: Style.space(8)

    PanelSectionHeader {
      text: root.strings.t("settings.coreTitle").toUpperCase()
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Comp.SectionCard {
      width: parent.width
      cardPadding: Style.space(10)
      foreground: root.foreground
      accent: root.accent

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: service.binary || "No binary detected"
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        color: service.binary !== "" ? root.foreground : root.urgent
        elide: Text.ElideMiddle
      }

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        Comp.StatusBadge {
          text: service.binaryVersion || "Unknown"
          status: service.installed ? "muted" : "fail"
          foreground: root.foreground
          accent: root.accent
          urgent: root.urgent
          fontFamily: root.fontFamily
        }

        Comp.StatusBadge {
          text: service.hasCapNetAdmin ? "CAP_NET_ADMIN" : "Userspace"
          status: service.hasCapNetAdmin ? "ok" : "muted"
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
        }

        Item { Layout.fillWidth: true }

        Button {
          visible: service.binary !== ""
          bordered: true
          text: root.strings.t("settings.removeCore")
          enabled: !service.actionInProgress
          fontSize: Style.font.caption
          verticalPadding: Style.space(2)
          horizontalPadding: Style.space(8)
          foreground: root.urgent
          accent: root.urgent
          fontFamily: root.fontFamily
          onClicked: root.requestRemoveCore(service.binary)
        }
      }
    }

    // Core update banner
    Comp.SectionCard {
      visible: service.coreUpdateAvailable
      width: parent.width
      tone: "accent"
      cardPadding: Style.space(10)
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
            text: root.strings.t("settings.coreUpdateTitle")
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            font.bold: true
            color: root.accent
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.strings.t("settings.coreUpdateBody")
              .arg(service.binaryVersion || "installed")
              .arg(service.corePinnedVersion)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            color: root.foreground
          }
        }

        Button {
          bordered: true
          text: service.installing
            ? root.strings.t("missingCore.downloading")
            : root.strings.t("settings.coreUpdateAction").arg(service.corePinnedVersion)
          enabled: !service.installing
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: service.installAether()
        }
      }
    }

    // Discovered cores list (shown when multiple exist)
    Column {
      visible: service.discoveredCores.length > 1
      width: parent.width
      spacing: Style.space(4)

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("settings.discoveredCores").toUpperCase()
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.dim
      }

      Repeater {
        model: service.discoveredCores
        delegate: BorderSurface {
          required property string modelData
          width: parent.width
          radius: Style.cornerRadius
          implicitHeight: Style.space(36)
          color: service.binary === modelData ? Style.selectedFillFor(root.foreground, root.accent) : "transparent"
          borderSpec: Border.controlSpec(service.binary === modelData ? "selected" : "normal", root.foreground, root.accent)

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.space(8)
            anchors.rightMargin: Style.space(8)
            spacing: Style.space(6)

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: modelData
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              color: root.foreground
              elide: Text.ElideMiddle
            }

            Button {
              bordered: true
              text: service.binary === modelData ? root.strings.t("settings.activeCore") : root.strings.t("settings.useCore")
              selected: service.binary === modelData
              enabled: service.binary !== modelData && !service.actionInProgress
              fontSize: Style.font.caption
              verticalPadding: Style.space(2)
              horizontalPadding: Style.space(8)
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              onClicked: service.setCore(modelData)
            }

            Button {
              bordered: true
              text: root.strings.t("settings.removeCore")
              enabled: !service.actionInProgress
              fontSize: Style.font.caption
              verticalPadding: Style.space(2)
              horizontalPadding: Style.space(8)
              foreground: root.urgent
              accent: root.urgent
              fontFamily: root.fontFamily
              onClicked: root.requestRemoveCore(modelData)
            }
          }
        }
      }
    }

    Button {
      width: parent.width
      bordered: true
      text: service.installing ? root.strings.t("missingCore.downloading") : root.strings.t("settings.downloadCore")
      enabled: !service.installing
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: service.installAether()
    }

    PanelSeparator { width: parent.width }
  }

  // ---------------------------------------------------------------
  // 4b. Zero Trust Interactive Enrollment & Organization Switcher
  // ---------------------------------------------------------------
  Comp.ZeroTrustCard {
    visible: root.searchQuery.trim() === "" && root.category === "zerotrust"
    width: parent.width
    service: root.service
    strings: root.strings
    foreground: root.foreground
    accent: root.accent
    warningColor: root.warningColor
    urgent: root.urgent
    fontFamily: root.fontFamily
    onRequestUnenrollTeam: function(teamName) { root.requestUnenrollTeam(teamName) }
  }

  PanelSeparator {
    visible: root.searchQuery.trim() === "" && root.category === "zerotrust"
    width: parent.width
  }

  // ---------------------------------------------------------------
  // 5. Empty State for Search / Modified Filter
  // ---------------------------------------------------------------
  Comp.SectionCard {
    visible: root.filteredSettings.length === 0
    width: parent.width
    foreground: root.foreground
    accent: root.accent

    Text {
      width: parent.width
      textFormat: Text.PlainText
      horizontalAlignment: Text.AlignHCenter
      text: root.category === "modified"
        ? root.strings.t("settings.emptyModifiedTitle")
        : root.strings.t("settings.emptySearchTitle").arg(root.searchQuery)
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      color: root.foreground
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      text: root.category === "modified"
        ? root.strings.t("settings.emptyModifiedBody")
        : root.strings.t("settings.emptySearchBody")
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      color: root.dim
    }
  }

  // ---------------------------------------------------------------
  // 6. Data-Driven Settings List
  // ---------------------------------------------------------------
  Column {
    width: parent.width
    spacing: Style.space(10)

    Repeater {
      model: root.filteredSettings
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
  }

  // ---------------------------------------------------------------
  // 7. Backup & Restore Card
  // ---------------------------------------------------------------
  Column {
    visible: root.showCoreAdmin
    width: parent.width
    spacing: Style.space(8)

    PanelSeparator { width: parent.width }

    PanelSectionHeader {
      text: root.strings.t("settings.backupTitle").toUpperCase()
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Comp.SectionCard {
      width: parent.width
      cardPadding: Style.space(10)
      foreground: root.foreground
      accent: root.accent

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.strings.t("settings.backupBody")
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.dim
      }

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        TextField {
          id: backupPathInput
          Layout.fillWidth: true
          placeholderText: "~/aether-backup.env"
          text: "~/aether-backup.env"
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          foreground: root.foreground
          accent: root.accent
        }

        Button {
          bordered: true
          text: root.strings.t("settings.export")
          enabled: !service.actionInProgress && backupPathInput.text.trim() !== ""
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: service.exportConfig(backupPathInput.text.trim())
        }

        Button {
          bordered: true
          text: root.strings.t("settings.import")
          enabled: !service.actionInProgress && backupPathInput.text.trim() !== ""
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: root.requestImportConfig(backupPathInput.text.trim())
        }
      }
    }
  }
}
