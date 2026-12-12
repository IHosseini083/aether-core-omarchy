import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// Data-driven renderer for any single Model.SCHEMA entry.
// Supports immediate mode (applies directly to service) and staged/draft mode
// (stages changes on Service for atomic batched save), dynamic dependency
// enable/disable, per-field Undo/Reset, and inline validation feedback.
Column {
  id: root

  property var schema: null
  property var service: null
  property var strings: null
  property bool stagedMode: false
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color warningColor: Commons.Color.warning
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family

  signal draftChanged(string key, var value)

  readonly property string key: schema ? String(schema.key) : ""
  readonly property string fieldType: schema ? String(schema.type) : "string"
  readonly property bool isSecret: fieldType === "password"
  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property bool isSaving: Boolean(service && service.savingDrafts)

  readonly property var savedValue: {
    var _rev = service ? service.configRevision : 0
    return (service && key !== "") ? service.settingValue(key) : undefined
  }
  readonly property bool hasDraft: {
    var _drev = service ? service.draftRevision : 0
    return stagedMode && service !== null && service !== undefined && key !== ""
      && service.draftValues !== null && service.draftValues !== undefined
      && Object.prototype.hasOwnProperty.call(service.draftValues, key)
  }
  readonly property var rawValue: {
    var _drev = service ? service.draftRevision : 0
    return hasDraft ? service.draftValues[key] : savedValue
  }
  readonly property bool secretConfigured: {
    var _rev = service ? service.configRevision : 0
    return (service && isSecret && key !== "") ? service.hasSecret(key) : false
  }
  readonly property bool isModified: key !== "" && Model.isSettingModified(key, rawValue, secretConfigured)
  readonly property string stringValue: rawValue !== undefined && rawValue !== null ? String(rawValue) : ""
  readonly property bool boolValue: rawValue === true || rawValue === "1" || rawValue === 1 || rawValue === "true"

  readonly property var resolvedConfig: {
    var _rev = service ? service.configRevision : 0
    var _drev = service ? service.draftRevision : 0
    if (stagedMode && service && service.effectiveConfig) return service.effectiveConfig
    return service ? service.config : ({})
  }
  readonly property var depState: key !== ""
    ? Model.settingDependencyState(key, resolvedConfig)
    : ({ enabled: true, reason: "" })
  readonly property bool controlEnabled: depState.enabled !== false && !isSaving
  readonly property string validationError: {
    if (key === "" || isSecret) return ""
    return Model.validateSetting(key, rawValue, resolvedConfig)
  }
  readonly property bool hasError: validationError !== ""

  function commitValue(val) {
    if (stagedMode) {
      if (root.service && root.service.stageDraft) {
        root.service.stageDraft(root.key, val)
      }
      root.draftChanged(root.key, val)
    } else if (root.service) {
      root.service.setConfig(root.key, val)
    }
  }

  function undoDraft() {
    if (root.service && root.service.revertDraftKey) {
      root.service.revertDraftKey(root.key)
    }
  }

  function resetField() {
    if (!root.schema) return
    if (stagedMode) {
      var def = root.schema.defaultValue
      var val = root.fieldType === "boolean"
        ? (def ? "1" : "0")
        : String(def !== undefined && def !== null ? def : "")
      commitValue(val)
      if (root.service) root.service.draftResetTick++
    } else if (root.service) {
      root.service.resetConfig(root.key)
    }
  }

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(4)
  opacity: depState.enabled !== false ? 1.0 : 0.56

  // --- BOOLEAN (clean single-surface row, no double-nested Toggle border) ---
  Loader {
    active: root.fieldType === "boolean" && root.schema !== null
    visible: active
    width: parent.width
    sourceComponent: Column {
      width: parent.width
      spacing: Style.space(4)

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        Item {
          Layout.fillWidth: true
          implicitHeight: boolLabelRow.implicitHeight

          RowLayout {
            id: boolLabelRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(5)

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: root.schema.label
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
              color: root.hasError ? root.urgent : (root.hasDraft ? root.accent : root.foreground)
              elide: Text.ElideRight
            }

            Rectangle {
              visible: root.hasDraft || root.isModified
              width: Style.space(6)
              height: Style.space(6)
              radius: width / 2
              color: root.hasError ? root.urgent : (root.hasDraft ? root.accent : root.dim)
            }
          }

          MouseArea {
            anchors.fill: parent
            enabled: root.controlEnabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.commitValue(root.boolValue ? "0" : "1")
          }
        }

        Button {
          visible: root.hasDraft
          enabled: !root.isSaving
          text: root.strings ? root.strings.t("settings.undo") : "Undo"
          fontSize: Style.font.caption
          verticalPadding: Style.space(1)
          horizontalPadding: Style.space(5)
          foreground: root.dim
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: root.undoDraft()
        }

        Button {
          visible: !root.hasDraft && root.isModified
          enabled: root.controlEnabled
          text: root.strings ? root.strings.t("settings.reset") : "Reset"
          fontSize: Style.font.caption
          verticalPadding: Style.space(1)
          horizontalPadding: Style.space(5)
          foreground: root.accent
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: root.resetField()
        }

        ToggleSwitch {
          trackHeight: Style.space(18)
          checked: root.boolValue
          interactive: root.controlEnabled
          foreground: root.foreground
          accent: root.hasError ? root.urgent : root.accent
          onToggled: {
            if (!root.controlEnabled) return
            root.commitValue(root.boolValue ? "0" : "1")
          }
        }
      }

      Text {
        visible: root.hasError
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.validationError
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.urgent
      }

      Text {
        visible: !root.hasError && (root.depState.reason !== "" || Boolean(root.schema.description))
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.depState.reason !== "" ? root.depState.reason : (root.schema.description || "")
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.depState.reason !== "" ? root.warningColor : root.dim
      }
    }
  }

  // --- ENUM ---
  Loader {
    active: root.fieldType === "enum" && root.schema !== null
    visible: active
    width: parent.width
    sourceComponent: Column {
      width: parent.width
      spacing: Style.space(4)

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.schema.label
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          color: root.hasError ? root.urgent : (root.hasDraft ? root.accent : root.foreground)
          elide: Text.ElideRight
        }

        Rectangle {
          visible: root.hasDraft || root.isModified
          width: Style.space(6)
          height: Style.space(6)
          radius: width / 2
          color: root.hasError ? root.urgent : (root.hasDraft ? root.accent : root.dim)
        }

        Button {
          visible: root.hasDraft
          enabled: !root.isSaving
          text: root.strings ? root.strings.t("settings.undo") : "Undo"
          fontSize: Style.font.caption
          verticalPadding: Style.space(1)
          horizontalPadding: Style.space(5)
          foreground: root.dim
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: root.undoDraft()
        }

        Button {
          visible: !root.hasDraft && root.isModified
          enabled: root.controlEnabled
          text: root.strings ? root.strings.t("settings.reset") : "Reset"
          fontSize: Style.font.caption
          verticalPadding: Style.space(1)
          horizontalPadding: Style.space(5)
          foreground: root.accent
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: root.resetField()
        }
      }

      Dropdown {
        id: enumDropdown
        width: parent.width
        enabled: root.controlEnabled
        showLabel: false
        value: root.stringValue
        options: root.schema.options || []
        foreground: root.foreground
        accent: root.hasError ? root.urgent : root.accent
        fontFamily: root.fontFamily

        // Dropdown.qml assigns `root.value = v` imperatively on selection, which breaks
        // declarative bindings. Keep it resynced on external changes / Cancel / Undo / Reset.
        function syncValue() {
          if (value !== root.stringValue) value = root.stringValue
        }

        Connections {
          target: root
          function onStringValueChanged() { enumDropdown.syncValue() }
        }

        Connections {
          target: root.service
          function onDraftResetTickChanged() { enumDropdown.syncValue() }
        }

        onChanged: function(v) {
          if (root.controlEnabled && v !== root.stringValue) {
            root.commitValue(v)
          }
        }
      }

      Text {
        visible: root.hasError
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.validationError
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.urgent
      }

      Text {
        visible: !root.hasError && (root.depState.reason !== "" || Boolean(root.schema.description))
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.depState.reason !== "" ? root.depState.reason : (root.schema.description || "")
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.depState.reason !== "" ? root.warningColor : root.dim
      }
    }
  }

  // --- STRING / NUMBER / PASSWORD ---
  Loader {
    active: (root.fieldType === "string" || root.fieldType === "number" || root.fieldType === "password") && root.schema !== null
    visible: active
    width: parent.width
    sourceComponent: Column {
      width: parent.width
      spacing: Style.space(4)

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.schema.label
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          color: root.hasError ? root.urgent : (root.hasDraft ? root.accent : root.foreground)
          elide: Text.ElideRight
        }

        Rectangle {
          visible: root.hasDraft || (!root.isSecret && root.isModified) || (root.isSecret && root.secretConfigured)
          width: Style.space(6)
          height: Style.space(6)
          radius: width / 2
          color: root.hasError ? root.urgent : (root.hasDraft ? root.accent : root.dim)
        }

        Button {
          visible: !root.isSecret && root.hasDraft
          enabled: !root.isSaving
          text: root.strings ? root.strings.t("settings.undo") : "Undo"
          fontSize: Style.font.caption
          verticalPadding: Style.space(1)
          horizontalPadding: Style.space(5)
          foreground: root.dim
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: root.undoDraft()
        }

        Button {
          visible: !root.isSecret && !root.hasDraft && root.isModified
          enabled: root.controlEnabled
          text: root.strings ? root.strings.t("settings.reset") : "Reset"
          fontSize: Style.font.caption
          verticalPadding: Style.space(1)
          horizontalPadding: Style.space(5)
          foreground: root.accent
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: root.resetField()
        }

        Button {
          visible: root.isSecret && inputField.text.trim() !== ""
          enabled: root.controlEnabled && root.service !== null && !root.service.actionInProgress
          text: root.strings ? root.strings.t("settings.saveSecret") : "Save"
          fontSize: Style.font.caption
          verticalPadding: Style.space(1)
          horizontalPadding: Style.space(6)
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: {
            if (inputField.text !== "" && root.service) {
              root.service.setConfig(root.key, inputField.text)
              inputField.text = ""
            }
          }
        }

        Button {
          visible: root.isSecret && root.secretConfigured
          enabled: !root.isSaving && root.service !== null && !root.service.actionInProgress
          text: root.strings ? root.strings.t("settings.clearSecret") : "Clear"
          fontSize: Style.font.caption
          verticalPadding: Style.space(1)
          horizontalPadding: Style.space(5)
          foreground: root.urgent
          accent: root.urgent
          fontFamily: root.fontFamily
          onClicked: {
            inputField.text = ""
            if (root.service) root.service.setConfig(root.key, "")
          }
        }
      }

      TextField {
        id: inputField
        width: parent.width
        enabled: root.controlEnabled
        password: root.isSecret
        placeholderText: root.isSecret
          ? (root.secretConfigured ? "Configured · enter new value to replace" : (root.schema.placeholder || "Optional secret"))
          : (root.schema.placeholder || "")
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        foreground: root.foreground
        accent: root.hasError ? root.urgent : root.accent

        property bool _syncing: false

        function syncFromModel(force) {
          if (root.isSecret) return
          if (!force && activeFocus) return
          if (text !== root.stringValue) {
            _syncing = true
            text = root.stringValue
            _syncing = false
          }
        }

        Connections {
          target: root
          function onStringValueChanged() { inputField.syncFromModel(false) }
        }

        Connections {
          target: root.service
          function onDraftResetTickChanged() { inputField.syncFromModel(true) }
          function onActionInProgressChanged() {
            if (root.service && !root.service.actionInProgress) inputField.syncFromModel(false)
          }
        }

        Component.onCompleted: {
          if (!root.isSecret) {
            _syncing = true
            text = root.stringValue
            _syncing = false
          }
        }

        onTextChanged: {
          if (_syncing || !root.stagedMode || root.isSecret) return
          if (text !== root.stringValue) {
            root.commitValue(text)
          }
        }

        onAccepted: {
          if (!root.controlEnabled) return
          if (root.isSecret) {
            if (inputField.text !== "" && root.service) {
              root.service.setConfig(root.key, inputField.text)
              inputField.text = ""
            }
          } else if (root.stagedMode) {
            if (!root.hasError && root.service && root.service.draftCount > 0 && root.service.draftErrorCount === 0) {
              root.service.applyDrafts()
            }
          } else if (inputField.text !== root.stringValue) {
            root.commitValue(inputField.text)
          }
        }

        onEditingFinished: {
          if (!root.controlEnabled) return
          if (!root.isSecret && !root.stagedMode && inputField.text !== root.stringValue) {
            root.commitValue(inputField.text)
          }
        }
      }

      Text {
        visible: root.hasError
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.validationError
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.urgent
      }

      Text {
        visible: !root.hasError && (root.depState.reason !== "" || Boolean(root.schema.description))
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.depState.reason !== "" ? root.depState.reason : (root.schema.description || "")
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.depState.reason !== "" ? root.warningColor : root.dim
      }
    }
  }
}
