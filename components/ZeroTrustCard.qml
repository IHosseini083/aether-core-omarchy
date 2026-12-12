import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../Model.js" as Model
import "." as Comp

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

  signal requestUnenrollTeam(string teamName)

  property string authMethod: "email" // "email" | "token" | "service"
  property bool forceReenroll: false
  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property string normalizedTeam: Model.normalizeTeamName(teamField.text)
  readonly property bool targetAlreadyEnrolled: normalizedTeam !== "" && service.enrolledTeams.indexOf(normalizedTeam) !== -1
  readonly property bool isBusy: service.enrollState === "starting" || service.enrollState === "verifying"
  readonly property bool isAwaitingCode: service.enrollState === "awaiting_code"

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(10)

  // Keep form defaults synced when config loads and user hasn't edited yet
  Connections {
    target: root.service
    function onConfigRevisionChanged() {
      if (!teamField.activeFocus && teamField.text === "" && service.team !== "") {
        teamField.text = service.team
      }
      if (!emailField.activeFocus && emailField.text === "" && service.accessEmail !== "") {
        emailField.text = service.accessEmail
      }
      if (!clientIdField.activeFocus && clientIdField.text === "" && service.accessId !== "") {
        clientIdField.text = service.accessId
      }
    }
    function onEnrollStateChanged() {
      if (service.enrollState === "awaiting_code") {
        codeField.text = ""
        codeField.forceActiveFocus()
      } else if (service.enrollState === "success") {
        tokenField.text = ""
        clientSecretField.text = ""
        codeField.text = ""
        root.forceReenroll = false
      }
    }
  }

  PanelSectionHeader {
    text: root.strings.t("zerotrust.sectionTitle").toUpperCase()
    foreground: root.foreground
    fontFamily: root.fontFamily
  }

  GridLayout {
    width: parent.width
    columns: root.wideLayout ? 2 : 1
    columnSpacing: Style.space(10)
    rowSpacing: Style.space(10)

  // ---------------------------------------------------------------
  // 1. Current Status & Enrolled Organizations Switcher
  // ---------------------------------------------------------------
  Comp.SectionCard {
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: 1
    cardPadding: Style.space(10)
    tone: service.team !== "" ? (service.teamEnrolled ? "accent" : "warning") : "normal"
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
        text: service.team === ""
          ? root.strings.t("zerotrust.modePersonal")
          : root.strings.t("zerotrust.modeTeam").arg(service.team)
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        color: service.team !== "" ? (service.teamEnrolled ? root.accent : root.warningColor) : root.foreground
        elide: Text.ElideRight
      }

      Comp.StatusBadge {
        text: service.team === ""
          ? root.strings.t("zerotrust.badgePersonal")
          : (service.teamEnrolled ? root.strings.t("zerotrust.badgeEnrolled") : root.strings.t("zerotrust.badgePending"))
        status: service.team === "" ? "muted" : (service.teamEnrolled ? "ok" : "warn")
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
      text: service.team === ""
        ? root.strings.t("zerotrust.personalHint")
        : (service.teamEnrolled
            ? root.strings.t("zerotrust.enrolledHint").arg(service.team)
            : root.strings.t("zerotrust.pendingHint").arg(service.team))
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      color: root.dim
    }

    // Saved organizations list (1-click switch between Personal WARP & enrolled teams)
    Column {
      visible: service.enrolledTeams.length > 0 || service.team !== ""
      width: parent.width
      spacing: Style.space(4)

      PanelSeparator { width: parent.width }

      Text {
        textFormat: Text.PlainText
        text: root.strings.t("zerotrust.savedOrgs").toUpperCase()
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.dim
      }

      // Personal WARP row
      BorderSurface {
        width: parent.width
        radius: Style.cornerRadius
        implicitHeight: Style.space(34)
        color: service.team === "" ? Style.selectedFillFor(root.foreground, root.accent) : "transparent"
        borderSpec: Border.controlSpec(service.team === "" ? "selected" : "normal", root.foreground, root.accent)

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: Style.space(8)
          anchors.rightMargin: Style.space(8)
          spacing: Style.space(6)

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: root.strings.t("zerotrust.personalWarp")
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: service.team === ""
            color: root.foreground
          }

          Button {
            bordered: true
            text: service.team === "" ? root.strings.t("settings.activeCore") : root.strings.t("settings.useCore")
            selected: service.team === ""
            enabled: service.team !== "" && !service.actionInProgress
            fontSize: Style.font.caption
            verticalPadding: Style.space(2)
            horizontalPadding: Style.space(8)
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.fontFamily
            onClicked: service.switchZeroTrustTeam("")
          }
        }
      }

      Repeater {
        model: service.enrolledTeams
        delegate: BorderSurface {
          required property string modelData
          width: parent.width
          radius: Style.cornerRadius
          implicitHeight: Style.space(34)
          color: service.team === modelData ? Style.selectedFillFor(root.foreground, root.accent) : "transparent"
          borderSpec: Border.controlSpec(service.team === modelData ? "selected" : "normal", root.foreground, root.accent)

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.space(8)
            anchors.rightMargin: Style.space(8)
            spacing: Style.space(6)

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: modelData + ".cloudflareaccess.com"
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: service.team === modelData
              color: root.foreground
              elide: Text.ElideMiddle
            }

            Button {
              bordered: true
              text: service.team === modelData ? root.strings.t("settings.activeCore") : root.strings.t("settings.useCore")
              selected: service.team === modelData
              enabled: service.team !== modelData && !service.actionInProgress
              fontSize: Style.font.caption
              verticalPadding: Style.space(2)
              horizontalPadding: Style.space(8)
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              onClicked: service.switchZeroTrustTeam(modelData)
            }

            Button {
              bordered: true
              text: root.strings.t("routing.remove")
              enabled: !service.actionInProgress
              fontSize: Style.font.caption
              verticalPadding: Style.space(2)
              horizontalPadding: Style.space(8)
              foreground: root.urgent
              accent: root.urgent
              fontFamily: root.fontFamily
              onClicked: root.requestUnenrollTeam(modelData)
            }
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------
  // 2. Interactive Enrollment Card (Email OTP / Browser JWT / Service Token)
  // ---------------------------------------------------------------
  Comp.SectionCard {
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: 1
    cardPadding: Style.space(10)
    tone: root.isAwaitingCode || service.enrollState === "success"
      ? "accent"
      : (service.enrollState === "error" ? "urgent" : "normal")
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
        text: root.strings.t("zerotrust.enrollTitle")
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        color: root.isAwaitingCode || service.enrollState === "success" ? root.accent : root.foreground
      }

      Comp.StatusBadge {
        visible: root.isAwaitingCode && service.enrollSecondsLeft > 0
        text: Model.formatDuration(service.enrollSecondsLeft)
        status: service.enrollSecondsLeft < 60 ? "warn" : "accent"
        foreground: root.foreground
        accent: root.accent
        warningColor: root.warningColor
        urgent: root.urgent
        fontFamily: root.fontFamily
      }
    }

    // Active Email OTP Code Input State
    Column {
      visible: root.isAwaitingCode
      width: parent.width
      spacing: Style.space(8)

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: root.strings.t("zerotrust.codePrompt")
          .arg(service.enrollEmail || emailField.text.trim())
          .arg(service.enrollAttempt > 0 ? service.enrollAttempt : 1)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.foreground
      }

      Text {
        visible: service.enrollError !== ""
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: service.enrollError
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.urgent
      }

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        TextField {
          id: codeField
          Layout.fillWidth: true
          placeholderText: root.strings.t("zerotrust.codePlaceholder")
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          foreground: root.foreground
          accent: root.accent
          onAccepted: service.submitZeroTrustCode(text)
        }

        Button {
          bordered: true
          text: root.strings.t("zerotrust.verifyCode")
          enabled: codeField.text.trim() !== ""
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: service.submitZeroTrustCode(codeField.text)
        }

        Button {
          bordered: true
          text: root.strings.t("zerotrust.cancel")
          foreground: root.dim
          accent: root.urgent
          fontFamily: root.fontFamily
          onClicked: service.cancelZeroTrustEnroll()
        }
      }
    }

    // Busy (starting / verifying) State
    Column {
      visible: root.isBusy
      width: parent.width
      spacing: Style.space(8)

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: service.enrollMessage || root.strings.t("zerotrust.enrolling")
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.foreground
      }

      Button {
        bordered: true
        text: root.strings.t("zerotrust.cancel")
        foreground: root.dim
        accent: root.urgent
        fontFamily: root.fontFamily
        onClicked: service.cancelZeroTrustEnroll()
      }
    }

    // Success State
    Column {
      visible: service.enrollState === "success"
      width: parent.width
      spacing: Style.space(8)

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        text: service.enrollMessage || root.strings.t("zerotrust.enrollSuccess")
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        color: root.accent
      }

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        Button {
          visible: !service.running && service.installed
          bordered: true
          text: root.strings.t("zerotrust.connectNow")
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: {
            service.clearZeroTrustEnrollFeedback()
            service.startAether()
          }
        }

        Button {
          bordered: true
          text: root.strings.t("tunnel.closeCustom")
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: service.clearZeroTrustEnrollFeedback()
        }
      }
    }

    // Form State (idle or error)
    Column {
      visible: !root.isAwaitingCode && !root.isBusy && service.enrollState !== "success"
      width: parent.width
      spacing: Style.space(8)

      Comp.SegmentedRow {
        width: parent.width
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        fontSize: Style.font.caption
        value: root.authMethod
        options: [
          { value: "email",   label: root.strings.t("zerotrust.methodEmail") },
          { value: "token",   label: root.strings.t("zerotrust.methodToken") },
          { value: "service", label: root.strings.t("zerotrust.methodService") }
        ]
        onSelected: function(v) {
          root.authMethod = v
          service.clearZeroTrustEnrollFeedback()
        }
      }

      // Team Name
      Column {
        width: parent.width
        spacing: Style.space(3)

        Text {
          textFormat: Text.PlainText
          text: root.strings.t("zerotrust.teamLabel")
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          color: root.dim
        }

        TextField {
          id: teamField
          width: parent.width
          text: service.team
          placeholderText: "my-team (or https://my-team.cloudflareaccess.com/warp)"
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          foreground: root.foreground
          accent: root.accent
        }
      }

      // Email OTP inputs
      Column {
        visible: root.authMethod === "email"
        width: parent.width
        spacing: Style.space(4)

        Text {
          textFormat: Text.PlainText
          text: root.strings.t("zerotrust.emailLabel")
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          color: root.dim
        }

        TextField {
          id: emailField
          width: parent.width
          text: service.accessEmail
          placeholderText: "you@company.com"
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          foreground: root.foreground
          accent: root.accent
          onAccepted: {
            if (root.normalizedTeam !== "" && text.trim() !== "") {
              service.startZeroTrustEnroll(teamField.text, "email", text, "", "", "", root.forceReenroll)
            }
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.strings.t("zerotrust.emailHint")
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.dim
        }
      }

      // Browser JWT inputs
      Column {
        visible: root.authMethod === "token"
        width: parent.width
        spacing: Style.space(6)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.strings.t("zerotrust.tokenHint")
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.dim
        }

        Button {
          bordered: true
          text: root.normalizedTeam !== ""
            ? root.strings.t("zerotrust.openLoginPage").arg(root.normalizedTeam)
            : root.strings.t("zerotrust.openLoginPageGeneric")
          enabled: root.normalizedTeam !== ""
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: service.openZeroTrustLoginPage(teamField.text)
        }

        TextField {
          id: tokenField
          width: parent.width
          echoMode: TextInput.Password
          placeholderText: "eyJhbGciOiJSUzI1NiIs…"
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          foreground: root.foreground
          accent: root.accent
          onAccepted: {
            if (root.normalizedTeam !== "" && text.trim() !== "") {
              service.startZeroTrustEnroll(teamField.text, "token", "", text, "", "", root.forceReenroll)
            }
          }
        }
      }

      // Service Token inputs
      Column {
        visible: root.authMethod === "service"
        width: parent.width
        spacing: Style.space(6)

        TextField {
          id: clientIdField
          width: parent.width
          text: service.accessId
          placeholderText: "CF-Access-Client-Id (….access)"
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          foreground: root.foreground
          accent: root.accent
        }

        TextField {
          id: clientSecretField
          width: parent.width
          echoMode: TextInput.Password
          placeholderText: "CF-Access-Client-Secret"
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          foreground: root.foreground
          accent: root.accent
          onAccepted: {
            if (root.normalizedTeam !== "" && clientIdField.text.trim() !== "" && text.trim() !== "") {
              service.startZeroTrustEnroll(teamField.text, "service", "", "", clientIdField.text, text, root.forceReenroll)
            }
          }
        }
      }

      // Error message + SSO fallback shortcut
      Column {
        visible: service.enrollState === "error" && service.enrollError !== ""
        width: parent.width
        spacing: Style.space(6)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: service.enrollError
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.urgent
        }

        Button {
          visible: service.enrollNeedsBrowserFallback
          bordered: true
          text: root.strings.t("zerotrust.switchToToken")
          foreground: root.foreground
          accent: root.accent
          fontFamily: root.fontFamily
          onClicked: {
            root.authMethod = "token"
            service.clearZeroTrustEnrollFeedback()
          }
        }
      }

      // Re-enroll toggle when team is already enrolled
      RowLayout {
        visible: root.targetAlreadyEnrolled
        width: parent.width
        spacing: Style.space(6)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: root.strings.t("zerotrust.forceReenroll").arg(root.normalizedTeam)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          color: root.dim
          wrapMode: Text.WordWrap
        }

        ToggleSwitch {
          checked: root.forceReenroll
          foreground: root.foreground
          accent: root.accent
          onToggled: root.forceReenroll = !root.forceReenroll
        }
      }

      // Primary Enroll Action Button
      Button {
        width: parent.width
        bordered: true
        text: {
          if (root.targetAlreadyEnrolled && !root.forceReenroll) {
            return root.strings.t("zerotrust.useSavedTeam").arg(root.normalizedTeam)
          }
          if (root.authMethod === "email") return root.strings.t("zerotrust.sendCode")
          if (root.authMethod === "token") return root.strings.t("zerotrust.enrollToken")
          return root.strings.t("zerotrust.enrollService")
        }
        enabled: {
          if (!service.installed || service.actionInProgress || root.normalizedTeam === "") return false
          if (root.targetAlreadyEnrolled && !root.forceReenroll) return true
          if (root.authMethod === "email") return emailField.text.trim().indexOf("@") !== -1
          if (root.authMethod === "token") return tokenField.text.trim() !== ""
          return clientIdField.text.trim() !== "" && clientSecretField.text.trim() !== ""
        }
        foreground: root.foreground
        accent: root.accent
        fontFamily: root.fontFamily
        onClicked: {
          if (root.targetAlreadyEnrolled && !root.forceReenroll) {
            service.switchZeroTrustTeam(root.normalizedTeam)
            return
          }
          service.startZeroTrustEnroll(
            teamField.text,
            root.authMethod,
            emailField.text,
            tokenField.text,
            clientIdField.text,
            clientSecretField.text,
            root.forceReenroll
          )
        }
      }
    }
  }
  }
}
