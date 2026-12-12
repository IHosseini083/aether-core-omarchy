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
  // Never depend on draftRevision (or configRevision outside the Modified filter)
  // so typing in TextFields or background status polls never recreate delegates.
  readonly property var filteredSettings: {
    var onlyMod = root.category === "modified"
    var _rev = onlyMod ? service.configRevision : 0
    return Model.filterSchema(
      root.searchQuery,
      root.category,
      root.showAdvanced,
      onlyMod ? service.config : null,
      onlyMod ? service.secretFlags : null,
      false
    )
  }
  readonly property bool showPresetsStrip: root.searchQuery.trim() === "" && (root.category === "all" || root.category === "core")
  readonly property bool showCoreUpdateBanner: root.searchQuery.trim() === "" && (root.category === "all" || root.category === "core") && service.coreUpdateAvailable
  readonly property bool showCoreAdmin: root.searchQuery.trim() === "" && root.category === "core"

  readonly property var categoryItems: {
    var _d = service.draftRevision
    var dv = service.draftValues
    return [
      { id: "all",           label: Model.categoryHasDraft("all", dv) ? "All •" : "All" },
      { id: "core",          label: (service.coreUpdateAvailable || Model.categoryHasDraft("core", dv)) ? "Core •" : "Core" },
      { id: "network",       label: Model.categoryHasDraft("network", dv) ? "Network •" : "Network" },
      { id: "tls",           label: Model.categoryHasDraft("tls", dv) ? "TLS 1.3 •" : "TLS 1.3" },
      { id: "circumvention", label: Model.categoryHasDraft("circumvention", dv) ? "Bypass •" : "Bypass" },
      { id: "zerotrust",     label: ((service.team !== "" && !service.teamEnrolled) || service.enrollState === "awaiting_code" || Model.categoryHasDraft("zerotrust", dv)) ? "Zero Trust •" : "Zero Trust" },
      { id: "modified",      label: root.modifiedCount > 0 ? ("Modified (" + root.modifiedCount + ")") : "Modified" }
    ]
  }

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(10)

  // ---------------------------------------------------------------
  // 1. Top Toolbar: Search + Basic/Advanced + Reset All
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
      text: "×"
      tooltipText: root.strings.t("settings.clear")
      fontSize: Style.font.caption
      horizontalPadding: Style.space(7)
      foreground: root.dim
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: {
        root.searchQuery = ""
        searchInput.text = ""
      }
    }

    Comp.SegmentedRow {
      Layout.preferredWidth: Style.space(156)
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      fontSize: Style.font.caption
      value: root.showAdvanced ? "advanced" : "basic"
      options: [
        { value: "basic",    label: root.strings.t("settings.basic") },
        { value: "advanced", label: root.strings.t("settings.advanced") }
      ]
      onSelected: function(v) { root.showAdvanced = (v === "advanced") }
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
  // 2. Full-Width Category Filter Bar (single row wide, 4-col narrow)
  // ---------------------------------------------------------------
  RowLayout {
    visible: root.wideLayout
    width: parent.width
    spacing: Style.space(4)

    Repeater {
      model: root.categoryItems
      delegate: Button {
        required property var modelData
        Layout.fillWidth: true
        bordered: true
        text: modelData.label
        fontSize: Style.font.caption
        verticalPadding: Style.space(3)
        selected: root.category === modelData.id
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: root.category = modelData.id
      }
    }
  }

  GridLayout {
    visible: !root.wideLayout
    width: parent.width
    columns: 4
    rowSpacing: Style.space(4)
    columnSpacing: Style.space(4)

    Repeater {
      model: root.categoryItems
      delegate: Button {
        required property var modelData
        Layout.fillWidth: true
        Layout.columnSpan: modelData.id === "modified" ? 2 : 1
        bordered: true
        text: modelData.label
        fontSize: Style.font.caption
        verticalPadding: Style.space(3)
        selected: root.category === modelData.id
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: root.category = modelData.id
      }
    }
  }

  // ---------------------------------------------------------------
  // 3. Compact Horizontal Presets Strip (All / Core, non-search)
  // ---------------------------------------------------------------
  Comp.SectionCard {
    visible: root.showPresetsStrip
    width: parent.width
    cardPadding: Style.space(8)
    foreground: root.foreground
    accent: root.accent

    RowLayout {
      visible: root.wideLayout
      width: parent.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("settings.presets").toUpperCase()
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
        value: root.activePresetId
        options: [
          { value: "default",        label: "Default", tooltip: Model.PRESETS["default"].description },
          { value: "stealth",        label: "Stealth", tooltip: Model.PRESETS["stealth"].description },
          { value: "speed",          label: "Speed",   tooltip: Model.PRESETS["speed"].description },
          { value: "tor_multihop",   label: "Tor",     tooltip: Model.PRESETS["tor_multihop"].description },
          { value: "psiphon_bypass", label: "Psiphon", tooltip: Model.PRESETS["psiphon_bypass"].description }
        ]
        onSelected: function(v) {
          service.discardDrafts()
          service.applyPreset(v)
        }
      }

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

    Column {
      visible: !root.wideLayout
      width: parent.width
      spacing: Style.space(6)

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
        onSelected: function(v) {
          service.discardDrafts()
          service.applyPreset(v)
        }
      }
    }
  }

  // ---------------------------------------------------------------
  // 4. Core Update Banner (All & Core when update available)
  // ---------------------------------------------------------------
  Comp.SectionCard {
    visible: root.showCoreUpdateBanner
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

  // ---------------------------------------------------------------
  // 5. Core Admin & Backup (Core category only, equal-height GridLayout)
  // ---------------------------------------------------------------
  Column {
    visible: root.showCoreAdmin
    width: parent.width
    spacing: Style.space(10)

    GridLayout {
      width: parent.width
      columns: root.wideLayout ? 2 : 1
      columnSpacing: Style.space(10)
      rowSpacing: Style.space(10)

      // Active Core card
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

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: root.strings.t("settings.coreTitle").toUpperCase()
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            color: root.dim
          }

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
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: service.binary || "No binary detected"
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: service.binary !== "" ? root.foreground : root.urgent
          elide: Text.ElideMiddle
        }

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Button {
            Layout.fillWidth: true
            bordered: true
            text: service.installing ? root.strings.t("missingCore.downloading") : root.strings.t("settings.downloadCore")
            enabled: !service.installing
            fontSize: Style.font.caption
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
            onClicked: service.installAether()
          }

          Button {
            bordered: true
            text: root.strings.t("tunnel.clearCache")
            enabled: !service.actionInProgress
            fontSize: Style.font.caption
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
            onClicked: service.clearCache()
          }

          Button {
            visible: service.binary !== ""
            bordered: true
            text: root.strings.t("settings.removeCore")
            enabled: !service.actionInProgress
            fontSize: Style.font.caption
            foreground: root.urgent
            accent: root.urgent
            fontFamily: root.fontFamily
            onClicked: root.requestRemoveCore(service.binary)
          }
        }
      }

      // Backup & Restore card
      Comp.SectionCard {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        cardPadding: Style.space(10)
        foreground: root.foreground
        accent: root.accent

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.strings.t("settings.backupTitle").toUpperCase()
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          color: root.dim
        }

        TextField {
          id: backupPathInput
          width: parent.width
          placeholderText: "~/aether-backup.env"
          text: "~/aether-backup.env"
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          foreground: root.foreground
          accent: root.accent
        }

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Button {
            Layout.fillWidth: true
            bordered: true
            text: root.strings.t("settings.export")
            enabled: !service.actionInProgress && backupPathInput.text.trim() !== ""
            fontSize: Style.font.caption
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
            onClicked: service.exportConfig(backupPathInput.text.trim())
          }

          Button {
            Layout.fillWidth: true
            bordered: true
            text: root.strings.t("settings.import")
            enabled: !service.actionInProgress && backupPathInput.text.trim() !== ""
            fontSize: Style.font.caption
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
            onClicked: root.requestImportConfig(backupPathInput.text.trim())
          }
        }
      }
    }

    // Discovered cores list (when multiple exist)
    Comp.SectionCard {
      visible: service.discoveredCores.length > 1
      width: parent.width
      cardPadding: Style.space(10)
      foreground: root.foreground
      accent: root.accent

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("settings.discoveredCores").toUpperCase()
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.dim
      }

      Column {
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: service.discoveredCores
          delegate: BorderSurface {
            required property string modelData
            width: parent.width
            radius: Style.cornerRadius
            implicitHeight: Style.space(32)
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
                verticalPadding: Style.space(1)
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
                verticalPadding: Style.space(1)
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
    }
  }

  // ---------------------------------------------------------------
  // 6. Zero Trust Interactive Enrollment (Zero Trust category only)
  // ---------------------------------------------------------------
  Comp.ZeroTrustCard {
    visible: root.searchQuery.trim() === "" && root.category === "zerotrust"
    width: parent.width
    wideLayout: root.wideLayout
    service: root.service
    strings: root.strings
    foreground: root.foreground
    accent: root.accent
    warningColor: root.warningColor
    urgent: root.urgent
    fontFamily: root.fontFamily
    onRequestUnenrollTeam: function(teamName) { root.requestUnenrollTeam(teamName) }
  }

  // ---------------------------------------------------------------
  // 7. Empty State for Search / Modified Filter
  // ---------------------------------------------------------------
  Comp.SectionCard {
    visible: root.filteredSettings.length === 0
    width: parent.width
    cardPadding: Style.space(12)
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
  // 8. Full-Width Equal-Height 2-Column Settings Grid
  // ---------------------------------------------------------------
  GridLayout {
    visible: root.filteredSettings.length > 0
    width: parent.width
    columns: root.wideLayout ? 2 : 1
    columnSpacing: Style.space(10)
    rowSpacing: Style.space(10)

    Repeater {
      model: root.filteredSettings
      delegate: Comp.SectionCard {
        required property var modelData
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        cardPadding: Style.space(10)
        tone: settingCtrl.hasError ? "urgent" : (settingCtrl.hasDraft ? "accent" : "normal")
        foreground: root.foreground
        accent: root.accent
        warningColor: root.warningColor
        urgent: root.urgent

        Comp.SettingControl {
          id: settingCtrl
          width: parent.width
          schema: modelData
          service: root.service
          strings: root.strings
          stagedMode: true
          foreground: root.foreground
          accent: root.accent
          warningColor: root.warningColor
          urgent: root.urgent
          fontFamily: root.fontFamily
        }
      }
    }
  }
}
