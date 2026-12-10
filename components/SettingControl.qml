import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model

// Data-driven renderer for any single Model.SCHEMA entry.
// Supports: boolean (Toggle), enum (Dropdown), string/number/password (TextField),
// with automatic modified indicator, per-field Reset/Clear, and plain-text safety.
Column {
  id: root

  property var schema: null
  property var service: null
  property var strings: null
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family

  readonly property string key: schema ? String(schema.key) : ""
  readonly property string fieldType: schema ? String(schema.type) : "string"
  readonly property bool isSecret: fieldType === "password"
  readonly property color dim: Qt.darker(foreground, 1.5)

  // Re-evaluate whenever service.configRevision ticks.
  readonly property var rawValue: {
    var _rev = service ? service.configRevision : 0
    return (service && key !== "") ? service.settingValue(key) : undefined
  }
  readonly property bool secretConfigured: {
    var _rev = service ? service.configRevision : 0
    return (service && isSecret && key !== "") ? service.hasSecret(key) : false
  }
  readonly property bool isModified: key !== "" && Model.isSettingModified(key, rawValue, secretConfigured)
  readonly property string stringValue: rawValue !== undefined && rawValue !== null ? String(rawValue) : ""
  readonly property bool boolValue: rawValue === true || rawValue === "1" || rawValue === 1

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(4)

  // --- BOOLEAN ---
  Loader {
    active: root.fieldType === "boolean" && root.schema !== null
    visible: active
    width: parent.width
    sourceComponent: Toggle {
      width: parent.width
      label: root.schema.label + (root.isModified ? " •" : "")
      description: root.schema.description || ""
      checked: root.boolValue
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      onClicked: {
        if (root.service) root.service.setConfig(root.key, root.boolValue ? "0" : "1")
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
          text: root.schema.label + (root.isModified ? " •" : "")
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          color: root.isModified ? root.accent : root.dim
          elide: Text.ElideRight
        }

        Button {
          visible: root.isModified
          text: root.strings ? root.strings.t("settings.reset") : "Reset"
          fontSize: Style.font.caption
          verticalPadding: Style.space(2)
          horizontalPadding: Style.space(6)
          foreground: root.accent
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: if (root.service) root.service.resetConfig(root.key)
        }
      }

      Dropdown {
        width: parent.width
        showLabel: false
        value: root.stringValue
        options: root.schema.options || []
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onChanged: function(v) {
          if (root.service && v !== root.stringValue) {
            root.service.setConfig(root.key, v)
          }
        }
      }

      Text {
        visible: Boolean(root.schema.description)
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.schema.description || ""
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.dim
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
          text: root.schema.label + (root.isModified ? " •" : "")
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          color: root.isModified ? root.accent : root.dim
          elide: Text.ElideRight
        }

        Button {
          visible: !root.isSecret && root.isModified
          text: root.strings ? root.strings.t("settings.reset") : "Reset"
          fontSize: Style.font.caption
          verticalPadding: Style.space(2)
          horizontalPadding: Style.space(6)
          foreground: root.accent
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: if (root.service) root.service.resetConfig(root.key)
        }

        Button {
          visible: root.isSecret && root.secretConfigured
          text: root.strings ? root.strings.t("settings.clearSecret") : "Clear"
          fontSize: Style.font.caption
          verticalPadding: Style.space(2)
          horizontalPadding: Style.space(6)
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
        password: root.isSecret
        placeholderText: root.isSecret
          ? (root.secretConfigured ? "Configured · enter new value to replace" : (root.schema.placeholder || "Optional secret"))
          : (root.schema.placeholder || "")
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        foreground: root.foreground
        accent: root.accent

        Connections {
          target: root
          function onStringValueChanged() {
            if (!root.isSecret && !inputField.activeFocus && inputField.text !== root.stringValue) {
              inputField.text = root.stringValue
            }
          }
        }

        Connections {
          target: root.service
          function onActionInProgressChanged() {
            if (!root.service.actionInProgress && !root.isSecret && !inputField.activeFocus && inputField.text !== root.stringValue) {
              inputField.text = root.stringValue
            }
          }
        }

        Component.onCompleted: {
          if (!root.isSecret) inputField.text = root.stringValue
        }

        onEditingFinished: {
          if (!root.service) return
          if (root.isSecret) {
            if (inputField.text !== "") {
              root.service.setConfig(root.key, inputField.text)
              inputField.text = ""
            }
          } else if (inputField.text !== root.stringValue) {
            root.service.setConfig(root.key, inputField.text)
          }
        }
      }

      Text {
        visible: Boolean(root.schema.description)
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.schema.description || ""
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.dim
      }
    }
  }
}
