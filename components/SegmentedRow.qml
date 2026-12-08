import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Equal-width row of bordered Omarchy buttons so segmented choices read as
// unmistakable interactive controls rather than floating text labels.
RowLayout {
  id: root

  // Each entry: { value, label, tooltip?, enabled?, dot? }
  property var options: []
  property string value: ""
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property real fontSize: Style.font.body

  signal selected(string value)

  spacing: Style.space(4)

  Repeater {
    model: root.options
    delegate: Button {
      required property var modelData
      Layout.fillWidth: true
      bordered: true
      focusable: true
      text: String(modelData.label || modelData.value || "") + (modelData.dot ? " •" : "")
      tooltipText: modelData.tooltip ? String(modelData.tooltip) : ""
      enabled: modelData.enabled !== false
      selected: String(modelData.value) === root.value
      foreground: root.foreground
      accent: root.accent
      fontFamily: root.fontFamily
      fontSize: root.fontSize
      onClicked: root.selected(String(modelData.value))
    }
  }
}
