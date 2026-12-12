import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Theme-adaptive surface card used across Aether tabs.
// Supports "normal", "accent", "warning", and "urgent" tones so alerts,
// contextual cards, and standard info panels stay visually consistent across
// both light and dark Omarchy themes.
BorderSurface {
  id: root

  property string tone: "normal" // "normal" | "accent" | "warning" | "urgent"
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color warningColor: Commons.Color.warning
  property color urgent: Commons.Color.urgent
  property real cardPadding: Style.space(10)
  property alias contentSpacing: body.spacing

  default property alias content: body.data

  readonly property color _toneColor: tone === "urgent" ? urgent
    : tone === "warning" ? warningColor
    : tone === "accent" ? accent
    : foreground

  implicitWidth: body.implicitWidth + cardPadding * 2
  radius: Style.cornerRadius
  color: tone === "normal"
    ? Style.normalFillFor(foreground, accent)
    : Util.alpha(_toneColor, 0.11)
  borderSpec: tone === "normal"
    ? Border.controlSpec("normal", foreground, accent)
    : Border.flat(Util.alpha(_toneColor, 0.65), Math.max(1, Style.normalBorderWidth))

  implicitHeight: body.implicitHeight + cardPadding * 2

  Column {
    id: body
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: root.cardPadding
    anchors.rightMargin: root.cardPadding
    anchors.topMargin: root.cardPadding
    spacing: Style.space(8)
  }
}
