"""Insert a local PanelStub component inside Panel {} and replace KeyboardPanel."""
from pathlib import Path
import sys

p = Path(sys.argv[1])
t = p.read_text()
stub = """
  component PanelStub: Item {
    property var anchorItem
    property var bar
    property var owner
    property bool open: true
    property var focusTarget
    property real contentWidth: 400
    property real contentHeight: 600
    width: contentWidth
    height: contentHeight
    function fittedContentWidth(w) { return w }
    function fittedContentHeight(h) { return h }
    Rectangle { anchors.fill: parent; color: "#1e1e2e"; z: -1 }
  }

"""
needle = "Panel {\n  id: root\n"
if needle not in t:
    raise SystemExit("Panel { id: root } not found")
t = t.replace(needle, needle + stub, 1)
if "KeyboardPanel {" not in t:
    raise SystemExit("KeyboardPanel not found")
t = t.replace("KeyboardPanel {", "PanelStub {", 1)
p.write_text(t)
