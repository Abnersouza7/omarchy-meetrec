import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// meetrec in the bar: state icon (idle / recording / stuck / down) and a panel
// with record/stop, the live transcript tail and past meetings.
Panel {
  id: root
  moduleName: "abner.meetrec"
  ipcTarget: "abner.meetrec"

  property string mstate: "idle"          // idle | rec | stale | down | missing
  property var current: null
  property var meetings: []
  property real now: Date.now()

  readonly property string statusScript: Qt.resolvedUrl("status.py").toString().replace("file://", "")
  readonly property string meetingsDir: Quickshell.env("HOME") + "/meetings"
  readonly property bool recording: mstate === "rec" || mstate === "stale"
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string setupUrl: "https://github.com/Abnersouza7/meetrec#-install"
  readonly property int elapsedMin: current ? Math.max(0, Math.floor((now - startedAt(current)) / 60000)) : 0

  function startedAt(m) {
    var d = m.date.split("-"), t = m.time.split(":")
    return new Date(+d[0], +d[1] - 1, +d[2], +t[0], +t[1]).getTime()
  }

  function refresh() { if (!proc.running) proc.running = true }
  function exec(argv) { Quickshell.execDetached(argv); refreshSoon.restart() }
  function signalMeetrec(sig) { exec(["systemctl", "--user", "kill", "-s", sig, "--kill-whom=main", "meetrec"]) }
  function startRec() { signalMeetrec("USR1") }
  function stopRec() { signalMeetrec("USR2") }
  function restartService() { exec(["systemctl", "--user", "restart", "meetrec"]) }
  function follow(m) { exec(["xdg-terminal-exec", "tail", "-n", "40", "-F", m.dir + "transcript.md"]) }
  function openDoc(m) { exec(["xdg-open", m.dir + (m.summary ? "summary.md" : "transcript.md")]) }
  function openDir(path) { exec(["xdg-open", path]) }
  // Both tracks mixed: mic.opus = me, sys.opus = everyone else.
  function play(m) {
    exec(["mpv", "--force-window", "--title=meetrec " + m.name, m.dir + "mic.opus",
          "--external-file=" + m.dir + "sys.opus", "--lavfi-complex=[aid1][aid2]amix[ao]"])
  }

  function stateLabel() {
    if (mstate === "rec") return strings.t("state.rec").arg(Commons.I18n.formatNumber(elapsedMin))
    return strings.t("state." + mstate)
  }

  function meetingMeta(m) {
    var parts = [m.time]
    if (m.minutes > 0) parts.push(strings.t("meta.minutes").arg(Commons.I18n.formatNumber(m.minutes)))
    if (m.lines > 0) parts.push(strings.tn("meta.lines", m.lines).arg(Commons.I18n.formatNumber(m.lines)))
    if (m.manual) parts.push(strings.t("meta.manual"))
    else if (m.apps) parts.push(m.apps)
    return parts.join(" · ")
  }

  function dayLabel(date) {
    var d = date.split("-")
    return new Date(+d[0], +d[1] - 1, +d[2]).toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), "ddd dd/MM")
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) {
    refresh()
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }

  Process {
    id: proc
    command: ["python3", root.statusScript]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var d = JSON.parse(text)
          root.mstate = d.state
          root.current = d.current
          root.meetings = d.meetings || []
        } catch (e) {
          root.mstate = "down"
        }
        root.now = Date.now()
      }
    }
  }

  Timer {
    interval: root.opened || root.recording ? 2000 : 5000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer { id: refreshSoon; interval: 1200; onTriggered: root.refresh() }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.mstate === "missing" ? "󰍭" : root.mstate === "down" || root.mstate === "stale" ? "󰀦" : root.recording ? "󰑊" : "󰍬"
    labelText: root.mstate === "rec" ? root.elapsedMin + "m" : ""
    slotSize: Style.bar.iconSlot * (labelText !== "" ? 2 : 1)
    readonly property bool quiet: root.mstate === "idle" || root.mstate === "missing"
    foreground: quiet ? root.barForeground : root.urgent
    property real pulse: 1
    opacity: quiet ? 0.5 : pulse
    tooltipText: root.opened ? "" : strings.t("tooltip.bar").arg(root.stateLabel())
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.MiddleButton) root.recording ? root.stopRec() : root.startRec()
      else root.toggle()
    }

    // REC light: slow pulse while recording.
    SequentialAnimation on pulse {
      running: root.mstate === "rec"
      loops: Animation.Infinite
      alwaysRunToEnd: true
      NumberAnimation { to: 0.45; duration: Style.duration(900); easing.type: Easing.InOutSine }
      NumberAnimation { to: 1; duration: Style.duration(900); easing.type: Easing.InOutSine }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(600))

    content: PanelKeyCatcher {
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "r" || t === "R") root.recording ? root.stopRec() : root.startRec()
        else if (t === "o" || t === "O") root.openDir(root.meetingsDir)
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(12)

          PanelHero {
            id: hero
            width: parent.width
            title: "meetrec"
            meta: root.stateLabel()
            detail: root.current ? (root.current.manual ? strings.t("current.manual") : root.current.apps) : ""
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: Component {
              Text {
                text: button.text
                color: button.quiet ? root.foreground : root.urgent
                opacity: button.quiet ? 0.6 : 1
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }
          }

          Text {
            visible: root.mstate === "missing"
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("missing.help")
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Button {
            visible: root.mstate === "missing"
            width: parent.width
            iconText: "󰖟"
            text: strings.t("button.setup")
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.exec(["xdg-open", root.setupUrl])
          }

          RowLayout {
            visible: root.mstate !== "missing"
            width: parent.width
            spacing: Style.space(8)

            Button {
              Layout.fillWidth: true
              visible: root.mstate !== "down"
              iconText: root.recording ? "󰓛" : "󰑊"
              text: root.recording ? strings.t("button.stop") : strings.t("button.record")
              foreground: root.recording ? root.urgent : root.foreground
              fontFamily: root.fontFamily
              tooltipText: root.recording ? strings.t("tooltip.stop") : strings.t("tooltip.record")
              onClicked: root.recording ? root.stopRec() : root.startRec()
            }
            Button {
              Layout.fillWidth: true
              visible: root.recording
              iconText: "󰈈"
              text: strings.t("button.follow")
              foreground: root.foreground
              fontFamily: root.fontFamily
              tooltipText: strings.t("tooltip.follow")
              onClicked: root.follow(root.current)
            }
            Button {
              Layout.fillWidth: true
              visible: !root.recording
              iconText: root.mstate === "down" ? "󰐥" : "󰑓"
              text: root.mstate === "down" ? strings.t("button.start") : strings.t("button.restart")
              foreground: root.mstate === "down" ? root.urgent : root.foreground
              fontFamily: root.fontFamily
              onClicked: root.restartService()
            }
            PanelActionButton {
              iconText: "󰉋"
              tooltipText: strings.t("tooltip.folder")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.openDir(root.meetingsDir)
            }
          }

          // Live: last lines Whisper wrote.
          Column {
            visible: root.current !== null
            width: parent.width
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              visible: root.current !== null && root.current.tail.length === 0
              width: parent.width
              text: strings.t("live.waiting")
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Repeater {
              model: root.current ? root.current.tail : []
              Text {
                required property var modelData
                textFormat: Text.PlainText
                width: parent.width
                text: modelData
                color: root.foreground
                opacity: 0.85
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
              }
            }
          }

          PanelSeparator { visible: root.mstate !== "missing"; foreground: root.foreground }

          PanelSectionHeader {
            visible: root.mstate !== "missing"
            text: strings.t("section.recordings")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            visible: root.meetings.length === 0 && root.mstate !== "missing"
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("recordings.empty")
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            horizontalAlignment: Text.AlignHCenter
          }

          Column {
            visible: root.mstate !== "missing"
            width: parent.width
            spacing: Style.space(4)
            Repeater {
              model: root.meetings
              MeetingRow {
                required property var modelData
                required property int index
                width: parent.width
                meeting: modelData
                showDay: index === 0 || root.meetings[index - 1].date !== modelData.date
              }
            }
          }
        }
      }
    }
  }

  component MeetingRow: Column {
    id: row
    property var meeting: null
    property bool showDay: false
    spacing: Style.space(2)

    Text {
      visible: row.showDay
      textFormat: Text.PlainText
      topPadding: Style.space(4)
      text: root.dayLabel(row.meeting.date)
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.capitalization: Font.AllUppercase
    }

    CursorSurface {
      width: parent.width
      hasCursor: mouse.containsMouse
      foreground: root.foreground
      implicitHeight: content.implicitHeight + Style.spacing.rowPaddingX

      MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openDoc(row.meeting)
      }

      RowLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Style.space(10)
        anchors.rightMargin: Style.space(6)
        spacing: Style.space(8)

        Text {
          text: row.meeting.summary ? "󰈙" : "󰦨"
          color: root.foreground
          opacity: row.meeting.summary ? 1 : 0.5
          font.family: root.fontFamily
          font.pixelSize: Style.font.icon
          Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(1)
          Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            text: row.meeting.title || (row.meeting.summary ? strings.t("recording.call").arg(row.meeting.time) : strings.t("recording.noSummary"))
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }
          Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            text: root.meetingMeta(row.meeting)
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }

        PanelActionButton {
          visible: row.meeting.audio
          iconText: "󰐊"
          tooltipText: strings.t("tooltip.play")
          foreground: root.foreground
          fontFamily: root.fontFamily
          onClicked: root.play(row.meeting)
        }
        PanelActionButton {
          iconText: "󰉋"
          tooltipText: strings.t("tooltip.openFolder")
          foreground: root.foreground
          fontFamily: root.fontFamily
          onClicked: root.openDir(row.meeting.dir)
        }
      }
    }
  }
}
