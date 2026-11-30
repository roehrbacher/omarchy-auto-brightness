"""2.17.0: one settled manual-change log line for a key hold or slider drag,
in both the quiet default log and the debug log. Keyboard key presses are
logged the same way and still not overridden. Own fades never count."""
import json, os
import loop_harness

HERE = os.path.dirname(os.path.abspath(__file__))
MANIFEST = json.load(open(os.path.join(HERE, "..", "manifest.json")))


def manuals(lp):
    return [r for r in lp.log() if r.get("event") == "manual change"]


def step_events(lp):
    return [r for r in lp.log() if str(r.get("event", "")).startswith("manual change to")]


def bump_raw(raw):
    def fn(lp):
        lp.set_level(lp.bl, raw)
    return fn


def kbd_off(lp):
    assert lp.level() == 1, f"auto had not set kbd 1 yet: {lp.level()} writes={lp.kbd_writes()}"
    lp.set_level(lp.kb, 0)


# Version is the manifest, not a second copy in the daemon
lp0 = loop_harness.Loop(lux=300, screen=500)
assert lp0.ab.VERSION == MANIFEST["version"] == "2.17.0", (lp0.ab.VERSION, MANIFEST["version"])
print(f"version {lp0.ab.VERSION} from manifest")


def check_record(r, what, frm, to, mode="auto"):
    assert r["event"] == "manual change" and r["what"] == what, r
    assert r["from"] == frm and r["to"] == to, r
    assert r["mode"] == mode, r
    assert "trigger" not in r, r
    assert "raw" not in r and "memKB" not in r, r
    if what == "screen":
        assert "offset" in r
    else:
        assert "offset" not in r


# A burst of screen steps in under 1 s is one quiet line after 1.5 s
lp = loop_harness.Loop(lux=300, screen=500)
lp.run(40, {
    20: lambda lp: setattr(lp, "before_pct", round(lp.screen() / 10, 1)),
    25: bump_raw(600),
    25.4: bump_raw(700),
    25.8: bump_raw(800),
})
# 1000 raw = 100 %, so /10 is percent
got = manuals(lp)
assert len(got) == 1 and not step_events(lp), [r.get("event") for r in lp.log()]
# from is the auto level before the first bump (at 25 s, last_set was before_pct)
# before_pct is captured at 20 s; last_set may still equal that at 25 s if stable
check_record(got[0], "screen", lp.before_pct, 80.0)
assert got[0]["lux"] == 300.0, got[0]
print(f"quiet screen burst: {got[0]['from']} -> {got[0]['to']} offset {got[0]['offset']} at {got[0]['lux']} lx")


# The same burst with the debug log: still one settled line, plus heartbeats
lp = loop_harness.Loop(lux=300, screen=500, conf={"debugLog": True})
lp.run(40, {
    20: lambda lp: setattr(lp, "before_pct", round(lp.screen() / 10, 1)),
    25: bump_raw(600),
    25.4: bump_raw(700),
    25.8: bump_raw(800),
})
got = manuals(lp)
assert len(got) == 1 and not step_events(lp), [r.get("event") for r in lp.log() if "manual" in str(r.get("event"))]
check_record(got[0], "screen", lp.before_pct, 80.0)
assert any("raw" in r or "stable" in r for r in lp.log()), "debug log lost detailed lines"
print(f"debug screen burst: one settled line, detailed log kept")


# Two gestures more than 1.5 s apart are two lines
lp = loop_harness.Loop(lux=300, screen=500)
lp.run(50, {
    20: lambda lp: setattr(lp, "first", round(lp.screen() / 10, 1)),
    25: bump_raw(600),
    32: bump_raw(800),
})
got = manuals(lp)
assert len(got) == 2, got
check_record(got[0], "screen", lp.first, 60.0)
check_record(got[1], "screen", 60.0, 80.0)
print(f"two gestures: {got[0]['from']}->{got[0]['to']} then {got[1]['from']}->{got[1]['to']}")


# Own fade is not a manual change (quiet or debug)
for conf in ({}, {"debugLog": True}):
    lp = loop_harness.Loop(lux=300, screen=200, conf=conf or None).run(40, {10: lambda lp: lp.room(3000)})
    assert not manuals(lp) and not step_events(lp), "own fade counted as manual"
print("own fades are not logged as manual")


# Keyboard: auto turns it to 1 in the dark; a key press to 0 is logged and sticks
lp = loop_harness.Loop(lux=0, screen=200, kbd=0)
lp.run(50, {30: kbd_off})
got = [r for r in manuals(lp) if r.get("what") == "keyboard"]
# After 30 s the auto level should already be 1; the press to 0 settles ~31.5
assert got, lp.log()
assert got[-1]["from"] == 1 and got[-1]["to"] == 0 and got[-1]["what"] == "keyboard", got
assert "trigger" not in got[-1]
# no auto write back after the press
after = [v for v, t in lp.kbd_writes() if t > 30]
assert 1 not in after, after
assert lp.level() == 0
print(f"quiet keyboard: {got[-1]['from']} -> {got[-1]['to']}, auto did not write back ({after})")

lp = loop_harness.Loop(lux=0, screen=200, kbd=0, conf={"debugLog": True})
lp.run(50, {30: kbd_off})
got = [r for r in manuals(lp) if r.get("what") == "keyboard"]
assert got and got[-1]["from"] == 1 and got[-1]["to"] == 0
assert lp.level() == 0
print("debug keyboard: same settled line, still not overridden")
print("ok")
