import Quickshell
import QtQuick
import QtQuick.Window
import qs.Commons
import qs.Ui

// Offscreen software render of the real Panel.qml popup (not a sub-component).
// KeyboardPanel is replaced with PanelStub in the temp copy so this can run
// without a compositor or a live bar.
ShellRoot {
  id: shell
  property var panel: null
  property var column: null
  property int shot: 0
  property string outDir: Quickshell.env("OUTDIR") || "/tmp/ab-render"

  function find(item, name, out) {
    if (!item) return
    if (item.objectName === name) out.push(item)
    var kids = item.children || []
    for (var i = 0; i < kids.length; i++) find(kids[i], name, out)
    if (item.contentItem && item.contentItem !== item) find(item.contentItem, name, out)
  }

  function first(name) {
    var out = []
    find(win.contentItem, name, out)
    return out.length ? out[0] : null
  }

  function findMeta(hero) {
    var found = null
    function walk(item) {
      if (!item || found) return
      if (item.textFormat !== undefined && item.letterSpacing === 1.2 && item.elide !== undefined)
        found = item
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) walk(kids[i])
      if (item.contentItem && item.contentItem !== item) walk(item.contentItem)
    }
    walk(hero)
    return found
  }

  function report(label) {
    var hero = first("abHero")
    var tag = findMeta(hero)
    var now = first("abScreenNow")
    var ver = first("abVersion")
    var hdr = first("abScreenHeader")
    function box(it) {
      if (!it) return "missing"
      var g = it.mapToItem(column, 0, 0)
      return "x=" + Math.round(g.x) + " y=" + Math.round(g.y) + " w=" + Math.round(it.width) + " h=" + Math.round(it.height)
        + " text=" + JSON.stringify(String(it.text || ""))
        + " implicitW=" + Math.round(it.implicitWidth || 0)
        + " op=" + Number(it.opacity).toFixed(2)
        + (it.visible === false ? " hidden" : "")
        + (it.truncated ? " truncated" : "")
    }
    var nowText = now ? String(now.text || "") : ""
    var tight = (nowText.indexOf("  ") < 0 && nowText.indexOf("·  ") < 0 && nowText.indexOf("  ·") < 0) ? " tight" : " GAP-IN-TEXT"
    var widthMatch = (now && Math.round(now.width) === Math.round(now.implicitWidth)) ? " natural-width" : " padded-width"
    var colRight = column ? Math.round(column.width) : -1
    var nowRight = now ? Math.round(now.mapToItem(column, now.width, 0).x) : -1
    var flush = (now && nowRight === colRight) ? " flush-right" : " not-flush"
    var overlap = ""
    if (hdr && now && now.visible) {
      var hr = hdr.mapToItem(column, hdr.width, 0).x
      var nx = now.mapToItem(column, 0, 0).x
      overlap = hr <= nx ? " header-no-overlap" : " HEADER-OVERLAP"
    }
    console.log("SHOT " + label + " tagline[" + box(tag) + "] screenNow[" + box(now) + "]"
      + tight + widthMatch + flush + " nowRight=" + nowRight + " colRight=" + colRight + overlap
      + " luxVisible=" + panel.luxVisible + " versionShown=" + panel.versionShown
      + " pluginVersion=" + panel.pluginVersion + " heroMeta=" + JSON.stringify(hero ? String(hero.meta) : ""))
  }

  function snap(name, next) {
    report(name)
    column.grabToImage(function(r) {
      var path = shell.outDir + "/" + name + ".png"
      var ok = r.saveToFile(path)
      console.log((ok ? "IMG_OK " : "IMG_FAIL ") + path)
      next()
    })
  }

  QtObject {
    id: fakeBar
    property color foreground: "#cdd6f4"
    property color barForeground: "#cdd6f4"
    property color urgent: "#f38ba8"
    property bool vertical: false
    property int barSize: 36
    property bool foregroundAnimationEnabled: false
    property string fontFamily: "sans-serif"
    function showTooltip(t, s) {}
    function hideTooltip(t) {}
    function registerClickTarget(t) {}
    function unregisterClickTarget(t) {}
  }

  Window {
    id: win
    width: 440
    height: 560
    visible: true
    color: "#1e1e2e"
  }

  Component.onCompleted: {
    var c = Qt.createComponent("plugin/Panel.qml")
    if (c.status !== Component.Ready) {
      console.log("IMG ERR " + c.errorString())
      Qt.exit(0)
      return
    }
    panel = c.createObject(win.contentItem, { manageIpc: false, x: 20, y: 20, bar: fakeBar })
    if (!panel) { console.log("IMG ERR create failed"); Qt.exit(0); return }
    // Hide the bar button; we want the popup column only.
    var btns = []; find(panel, "", btns)
    if (panel.children) {
      for (var i = 0; i < panel.children.length; i++) {
        var ch = panel.children[i]
        if (ch && ch.toString && String(ch).indexOf("BarIconButton") >= 0) ch.visible = false
      }
    }
    ready.start()
  }

  Timer {
    id: later
    interval: 250
    property var callback: null
    onTriggered: if (callback) callback()
  }

  Timer {
    id: ready
    interval: 400
    onTriggered: {
      var cols = []
      find(panel, "abColumn", cols)
      column = cols.length ? cols[0] : null
      if (!column) { console.log("IMG ERR no abColumn"); Qt.exit(0); return }
      goThreeDigit()
    }
  }

  function baseState(extra) {
    var s = {
      enabled: true, min: 8, max: 100, keyboard: true,
      lux: 60, luxNow: 60, screen: 51, target: 51, offset: 0,
      mode: "auto", fadeTo: null, videoHold: false, waking: false,
      dark: false, lowBattery: false, kbdLevel: 0, kbdMax: 2, ts: Date.now() / 1000
    }
    for (var k in extra) s[k] = extra[k]
    return s
  }

  function prep(extra) {
    panel.st = baseState(extra)
    panel.phraseIndex = 0
    panel.clockHour = 14
    panel.nowMs = Date.now()
    panel.versionShown = false
    panel.topRowHovered = false
  }

  function goThreeDigit() {
    prep({ lux: 243, luxNow: 243, screen: 66, target: 66 })
    later.callback = function() { snap("01-3-digit", goDecimal) }; later.start()
  }

  function goDecimal() {
    prep({ lux: 0.4, luxNow: 0.4, screen: 8, target: 8, dark: true })
    later.callback = function() { snap("02-1-digit-decimal", goFiveDigit) }; later.start()
  }

  function goFiveDigit() {
    prep({ lux: 32000, luxNow: 32000, screen: 100, target: 100 })
    later.callback = function() { snap("03-5-digit", goOff) }; later.start()
  }

  function goOff() {
    prep({ enabled: false, mode: "off", lux: 243, luxNow: 243, screen: 66, target: 66 })
    later.callback = function() { snap("04-off-no-lux", function() { console.log("RENDER_OK"); Qt.exit(0) }) }; later.start()
  }
}
