import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Compact metric readout tile with optional click-to-copy affordance.
BorderSurface {
  id: root

  property string label: ""
  property string value: "--"
  property color valueColor: Commons.Color.popups.text
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property bool copyable: false
  property string copyHint: "Copy"

  signal clicked()

  readonly property bool _interactive: copyable && value !== "" && value !== "--"
  readonly property bool _hot: _interactive && hoverHandler.hovered

  radius: Style.cornerRadius
  color: _hot ? Style.hoverFillFor(foreground, accent) : "transparent"
  borderSpec: _hot ? Border.controlSpec("hover-cursor", foreground, accent) : Border.none()
  implicitHeight: col.implicitHeight + Style.space(8)

  Behavior on color { ColorAnimation { duration: Style.duration(100) } }

  Column {
    id: col
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: Style.space(4)
    anchors.rightMargin: Style.space(4)
    spacing: Style.space(2)

    Row {
      width: parent.width
      spacing: Style.space(4)

      Text {
        textFormat: Text.PlainText
        text: root.label.toUpperCase()
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: Qt.darker(root.foreground, 1.45)
      }

      Text {
        visible: root._hot
        textFormat: Text.PlainText
        text: "· " + root.copyHint
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.accent
      }
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: root.value
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
      color: root.valueColor
      elide: Text.ElideRight
    }
  }

  HoverHandler {
    id: hoverHandler
    enabled: root._interactive
  }

  MouseArea {
    anchors.fill: parent
    enabled: root._interactive
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
