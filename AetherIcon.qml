import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property real iconSize: Style.font.icon
  property color color: Commons.Color.foreground
  property color accentColor: Commons.Color.accent
  property color badgeColor: Commons.Color.urgent
  property bool active: false
  property bool connecting: false
  property bool crossed: false
  property bool warning: false
  property bool routed: false

  width: iconSize
  height: iconSize
  implicitWidth: iconSize
  implicitHeight: iconSize

  readonly property real cx: width / 2
  readonly property real cy: height / 2

  onConnectingChanged: {
    if (!connecting) glyph.opacity = 1.0
  }

  Shape {
    id: glyph
    anchors.fill: parent
    layer.enabled: true
    layer.samples: 4

    // Outer geometric shield
    ShapePath {
      strokeColor: root.warning
        ? root.badgeColor
        : (root.active || root.connecting ? root.accentColor : root.color)
      strokeWidth: Math.max(1.8, root.iconSize * 0.11)
      fillColor: root.active ? Util.alpha(root.accentColor, 0.18) : "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin

      startX: root.cx
      startY: root.iconSize * 0.1

      PathLine { x: root.iconSize * 0.88; y: root.iconSize * 0.35 }
      PathLine { x: root.iconSize * 0.82; y: root.iconSize * 0.65 }
      PathLine { x: root.cx; y: root.iconSize * 0.92 }
      PathLine { x: root.iconSize * 0.18; y: root.iconSize * 0.65 }
      PathLine { x: root.iconSize * 0.12; y: root.iconSize * 0.35 }
      PathLine { x: root.cx; y: root.iconSize * 0.1 }
    }

    // Inner tunnel diamond
    ShapePath {
      strokeColor: "transparent"
      fillColor: root.active || root.connecting ? root.accentColor : root.color

      startX: root.cx
      startY: root.cy - root.iconSize * 0.16

      PathLine { x: root.cx + root.iconSize * 0.16; y: root.cy }
      PathLine { x: root.cx; y: root.cy + root.iconSize * 0.16 }
      PathLine { x: root.cx - root.iconSize * 0.16; y: root.cy }
      PathLine { x: root.cx; y: root.cy - root.iconSize * 0.16 }
    }

    SequentialAnimation on opacity {
      running: root.connecting && !Style.reduceMotion
      loops: Animation.Infinite
      NumberAnimation { to: 0.3; duration: Style.duration(450); easing.type: Easing.OutCubic }
      NumberAnimation { to: 1.0; duration: Style.duration(450); easing.type: Easing.OutCubic }
    }
  }

  // Disconnected slash
  Rectangle {
    visible: root.crossed && !root.active && !root.connecting
    anchors.centerIn: parent
    width: parent.width * 1.25
    height: Math.max(2, parent.height * 0.11)
    radius: height / 2
    color: root.color
    opacity: 0.85
    rotation: -45
  }

  // System-routing (TUN) dot, bottom-left
  BorderSurface {
    visible: root.routed
    width: Math.max(7, Math.round(parent.width * 0.38))
    height: width
    radius: width / 2
    color: root.accentColor
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    borderSpec: Border.flat(Commons.Color.popups.background, 1)
  }

  // Warning badge, bottom-right
  BorderSurface {
    visible: root.warning
    width: Math.max(8, Math.round(parent.width * 0.44))
    height: width
    radius: width / 2
    color: root.badgeColor
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    borderSpec: Border.flat(Commons.Color.popups.background, 1)

    Text {
      textFormat: Text.PlainText
      anchors.centerIn: parent
      text: "!"
      color: Commons.Color.background
      font.family: Style.font.family
      font.pixelSize: Math.max(7, Math.round(parent.height * 0.72))
      font.bold: true
    }
  }
}
