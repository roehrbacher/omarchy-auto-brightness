import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "HeroLines.js" as HeroLines

// Auto Brightness bar control. The work is done by the user service
// omarchy-auto-brightness; this shows its state and edits the settings.
// Layout follows the stock Bluetooth popup: PanelHero with the on/off
// switch, PanelSeparator, sections with PanelSectionHeader, 14 px apart.
Panel {
  id: root
  moduleName: "timon.auto-brightness"
  ipcTarget: "timon.auto-brightness"

  readonly property string tool: Quickshell.env("HOME") + "/.local/bin/omarchy-auto-brightness"
  readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
  // The daemon rewrites the state file on every pass. While the popup is
  // open it is re-read on each change (inotify), and the popup touches the
  // watch file every second so the daemon knows it is open. The sensor is
  // read once a second either way (2.16.5).
  readonly property string stateFile: runDir + "/omarchy-auto-brightness.json"
  readonly property string watchFile: runDir + "/omarchy-auto-brightness.watch"
  property var st: ({ enabled: false, min: 8, max: 100, keyboard: true, mode: "not running" })
  property bool stateMissing: false

  // Settings the user just changed, shown at once. They win over every read
  // until the state file reports the same value (or 3 s pass with nothing in
  // flight), so a read never pulls a slider back mid-drag or after release.
  property var local: ({})
  property real localUntil: 0
  property var wanted: ({})
  property var sent: ({})

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.4)
  readonly property string fontFamily: Style.font.menuFamily
  readonly property bool hasKeyboard: st.kbdMax !== undefined && st.kbdMax > 0
  // 2.17.0: version comes from manifest.json, the same file the daemon reads.
  property string pluginVersion: "0.0.0"
  readonly property bool luxVisible: HeroLines.showLux(st, nowMs / 1000)
  readonly property string luxText: HeroLines.luxLabel(st)
  property bool topRowHovered: false
  property bool versionShown: false

  function merged(s) {
    var out = {}
    for (var k in s) out[k] = s[k]
    for (var l in local) out[l] = local[l]
    return out
  }
  function apply(text, fromFile) {
    var s
    try { s = JSON.parse(text) } catch (e) { return }
    if (fromFile) {
      var left = {}
      var keep = Date.now() < localUntil || actionProc.running
      for (var k in local) if (s[k] !== local[k] && keep) left[k] = local[k]
      local = left
    }
    st = merged(s)
  }
  function setSetting(key, value) {
    var l = {}
    for (var k in local) l[k] = local[k]
    l[key] = value
    local = l
    localUntil = Date.now() + 3000
    st = merged(st)
    wanted[key] = value
    pump()
  }
  // One CLI call at a time, always with the newest value: during a drag
  // that is a write about every 60 ms, as fast as the CLI starts.
  function pump() {
    if (actionProc.running) return
    for (var k in wanted) {
      var v = wanted[k]
      // delivered: forget it, so the next click is sent even if a change
      // from elsewhere (CLI, another monitor's popup) put it back meanwhile
      if (sent[k] === v) { delete wanted[k]; delete sent[k]; continue }
      sent[k] = v
      if (k === "enabled") actionProc.command = [tool, v ? "on" : "off"]
      else if (k === "keyboard") actionProc.command = [tool, "set", "keyboard", v ? "on" : "off"]
      else actionProc.command = [tool, "set", k, String(v)]
      actionProc.running = true
      return
    }
  }
  function toggleEnabled() { setSetting("enabled", !st.enabled) }


  // Hero status line, see HeroLines.js. Like stock Bluetooth/Tailscale:
  // one fixed line for a special state, otherwise lines cycling every 2.8 s.
  property int clockHour: new Date().getHours()
  property real nowMs: Date.now()
  readonly property var heroLines: HeroLines.lines(st, clockHour, nowMs / 1000)
  property int phraseIndex: 0
  readonly property bool rotatingPhrases: heroLines.length > 1
  readonly property string heroMeta: heroLines[phraseIndex % heroLines.length]
  Timer {
    id: phraseTimer
    interval: 2800
    running: root.opened && root.rotatingPhrases
    repeat: true
    onTriggered: phraseSwap.restart()
  }
  SequentialAnimation {
    id: phraseSwap
    PropertyAnimation { target: hero; property: "metaOpacity"; to: 0.0; duration: Style.duration(180); easing.type: Easing.OutQuad }
    ScriptAction { script: { root.clockHour = new Date().getHours(); root.phraseIndex = (root.phraseIndex + 1) % Math.max(1, root.heroLines.length) } }
    PropertyAnimation { target: hero; property: "metaOpacity"; to: 1.0; duration: Style.duration(260); easing.type: Easing.InQuad }
  }
  onRotatingPhrasesChanged: if (!rotatingPhrases) { phraseSwap.stop(); phraseIndex = 0; if (hero) hero.metaOpacity = 1.0 }
  onTopRowHoveredChanged: {
    if (topRowHovered) { versionHideTimer.stop(); versionShown = true }
    else versionHideTimer.restart()
  }
  Timer { id: versionHideTimer; interval: 120; onTriggered: root.versionShown = false }

  FileView {
    id: stateView
    path: root.stateFile
    blockLoading: true
    printErrors: false
    watchChanges: root.opened
    onFileChanged: reload()
    onLoaded: { root.stateMissing = false; root.apply(text(), true) }
    onLoadFailed: root.stateMissing = true
  }
  // Only when the state file is missing (service never ran this session):
  // the CLI also reads the saved settings. Once on load and on each open.
  Process { id: statusProc; command: [root.tool, "status"]; stdout: StdioCollector { onStreamFinished: root.apply(text, false) } }
  Process {
    id: actionProc
    stdout: StdioCollector { onStreamFinished: root.apply(text, false) }
    onExited: root.pump()
  }
  FileView { id: watchView; path: root.watchFile; printErrors: false }
  Timer {
    interval: 1000; running: root.opened; repeat: true; triggeredOnStart: true
    onTriggered: { root.nowMs = Date.now(); watchView.setText(String(root.nowMs)) }
  }
  Timer {
    // Closed: the bar icon's on/off colour, a file read every 10 s. Open: retry
    // the file once a second only while it is missing.
    interval: root.opened ? 1000 : 10000; running: true; repeat: true
    onTriggered: { root.nowMs = Date.now(); if (!root.opened || root.stateMissing) stateView.reload() }
  }
  function refreshOnOpen() {
    stateView.reload()
    if (stateMissing && !statusProc.running) statusProc.running = true
  }
  onOpenedChanged: if (opened) { clockHour = new Date().getHours(); refreshOnOpen() }
  Component.onCompleted: if (stateMissing) statusProc.running = true
  FileView {
    id: manifestView
    // Qt.resolvedUrl is file:///path; FileView wants a filesystem path.
    path: {
      var u = String(Qt.resolvedUrl("manifest.json"))
      return u.indexOf("file://") === 0 ? u.slice(7) : u
    }
    blockLoading: true
    printErrors: false
    onLoaded: {
      try {
        var m = JSON.parse(text())
        if (m && m.version) root.pluginVersion = m.version
      } catch (e) {}
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // No hover tooltip on the bar icon (like the stock Omarchy icons): the
  // details are in the popup. Left-click: popup, right-click: on/off.
  BarIconButton {
    id: button
    bar: root.bar
    text: "󰃡"
    foreground: root.st.enabled ? (root.bar ? root.bar.barForeground : Color.foreground) : root.dim
    onPressed: function(b) {
      if (b === Qt.RightButton) root.toggleEnabled()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onActivateRequested: root.toggleEnabled()

      Column {
        id: column
        objectName: "abColumn"
        anchors.fill: parent
        spacing: Style.space(14)

        Item {
          id: heroWrap
          objectName: "abHeroWrap"
          width: parent.width
          implicitHeight: hero.implicitHeight

          HoverHandler {
            onHoveredChanged: root.topRowHovered = hovered
          }

          // Invisible probes so the version lines up with PanelHero's title
          // (icon + 14 px, then the heading).
          Text {
            id: titleProbe
            visible: false
            textFormat: Text.PlainText
            text: "Auto Brightness"
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
          }
          Text {
            id: iconProbe
            visible: false
            textFormat: Text.PlainText
            text: "󰃡"
            font.family: root.fontFamily
            font.pixelSize: Style.font.display
          }
          Text {
            id: metaProbe
            visible: false
            textFormat: Text.PlainText
            text: "A"
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1.2
          }

          PanelHero {
            id: hero
            objectName: "abHero"
            width: parent.width
            title: "Auto Brightness"
            meta: root.heroMeta
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconOpacity: root.st.enabled ? 1.0 : 0.5
            iconComponent: Component {
              Text {
                objectName: "abHeroIcon"
                textFormat: Text.PlainText
                text: "󰃡"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }
            trailingControl: Component {
              ToggleSwitch {
                id: powerSwitch
                objectName: "abPower"
                checked: !!root.st.enabled
                foreground: root.foreground
                onToggled: root.toggleEnabled()

                PanelToolTip {
                  visible: powerSwitch.containsMouse
                  text: root.st.enabled ? "Turn auto brightness off" : "Turn auto brightness on"
                  fontFamily: root.fontFamily
                }
              }
            }
          }

          // v2.17.0 next to the heading: colour-dimmed, fade in on top-row hover.
          Text {
            id: versionLabel
            objectName: "abVersion"
            textFormat: Text.PlainText
            text: root.pluginVersion ? "v" + root.pluginVersion : ""
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            opacity: root.versionShown ? 1 : 0
            x: iconProbe.implicitWidth + Style.space(14) + titleProbe.implicitWidth + Style.space(8)
            y: (hero.height - titleProbe.height - Style.space(2) - metaProbe.height) / 2 + (titleProbe.height - height) / 2
            Behavior on opacity {
              NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
            }
          }

        }

        PanelSeparator { objectName: "abRule1"; foreground: root.foreground }

        // ---------- Screen: min and max of the curve ----------
        Column {
          objectName: "abScreen"
          width: parent.width
          spacing: Style.space(10)

          Item {
            width: parent.width
            implicitHeight: Math.max(screenHeader.implicitHeight, screenNow.implicitHeight)
            PanelSectionHeader {
              id: screenHeader
              objectName: "abScreenHeader"
              text: "SCREEN"
              foreground: root.foreground
              fontFamily: root.fontFamily
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
            }
            // 2.17.0: one flush-right string, "NOW 68% · 270 LX" (or just
            // "NOW 68%" when there is no reading). Tabular digits so the
            // line only shifts when the digit count changes.
            Text {
              id: screenNow
              objectName: "abScreenNow"
              textFormat: Text.PlainText
              visible: text !== ""
              text: HeroLines.screenNow(root.st, root.nowMs / 1000)
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: true
              font.features: ({ "tnum": 1 })
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(6)
            Item {
              width: parent.width
              implicitHeight: minLabel.implicitHeight
              Text { id: minLabel; objectName: "abMinLabel"; textFormat: Text.PlainText; text: "Minimum"; color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body }
              Text { objectName: "abMinValue"; anchors.right: parent.right; textFormat: Text.PlainText; text: root.st.min + "%"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.body }
            }
            PanelSlider {
              objectName: "abMinSlider"
              width: parent.width; bar: root.bar
              minimum: 1; maximum: 100; step: 1; integer: true; value: root.st.min
              onMoved: function(v) { root.setSetting("min", Math.min(v, root.st.max)) }
              onReleased: function(v) { root.setSetting("min", Math.min(v, root.st.max)) }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(6)
            Item {
              width: parent.width
              implicitHeight: maxLabel.implicitHeight
              Text { id: maxLabel; textFormat: Text.PlainText; text: "Maximum"; color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body }
              Text { objectName: "abMaxValue"; anchors.right: parent.right; textFormat: Text.PlainText; text: root.st.max + "%"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.body }
            }
            PanelSlider {
              objectName: "abMaxSlider"
              width: parent.width; bar: root.bar
              minimum: 1; maximum: 100; step: 1; integer: true; value: root.st.max
              onMoved: function(v) { root.setSetting("max", Math.max(v, root.st.min)) }
              onReleased: function(v) { root.setSetting("max", Math.max(v, root.st.min)) }
            }
          }
        }

        PanelSeparator { visible: root.hasKeyboard; foreground: root.foreground }

        // ---------- Keyboard backlight: one row, like a stock device row ----------
        Item {
          objectName: "abKeyboard"
          visible: root.hasKeyboard
          width: parent.width
          implicitHeight: Math.max(kbdLabels.implicitHeight, kbdSw.implicitHeight)
          Column {
            id: kbdLabels
            anchors.left: parent.left; anchors.right: kbdSw.left; anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)
            Text {
              objectName: "abKbdLabel"
              width: parent.width
              textFormat: Text.PlainText
              text: "Keyboard backlight"
              elide: Text.ElideRight
              color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body
            }
            Text {
              objectName: "abKbdSub"
              width: parent.width
              textFormat: Text.PlainText
              text: "Turns on automatically in the dark"
              elide: Text.ElideRight
              color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall
            }
          }
          ToggleSwitch {
            id: kbdSw
            objectName: "abKbdAuto"
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            checked: !!root.st.keyboard; foreground: root.foreground
            onToggled: root.setSetting("keyboard", !root.st.keyboard)
          }
        }
      }
    }
  }
}
