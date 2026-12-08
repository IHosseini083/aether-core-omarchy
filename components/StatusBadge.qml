import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Compact semantic status badge (ok | warn | fail | muted | accent).
BorderSurface {
  id: root

  property string text: ""
  property string status: "muted" // "ok" | "accent" | "warn" | "fail" | "muted"
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color warningColor: Commons.Color.warning
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family

  readonly property color _tone: status === "fail" ? urgent
    : status === "warn" ? warningColor
    : (status === "ok" || status === "accent") ? accent
    : Qt.darker(foreground, 1.35)

  implicitWidth: label.implicitWidth + Style.space(12)
  implicitHeight: label.implicitHeight + Style.space(4)
  radius: Style.cornerRadius
  color: Util.alpha(_tone, status === "muted" ? 0.08 : 0.16)
  borderSpec: Border.flat(Util.alpha(_tone, status === "muted" ? 0.35 : 0.65), 1)

  Text {
    id: label
    textFormat: Text.PlainText
    anchors.centerIn: parent
    text: root.text
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
    color: root._tone
  }
}
