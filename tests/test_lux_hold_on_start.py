"""2.17.0: after a daemon restart the popup must keep showing the last lux
while the first sample is still in flight. Reproduces the XPS blink at
13:24:12 (mode "no reading", luxNow null) that dropped " · N LX" until
the first reading arrived ~0.6 s later."""
import json, os, sys
from loop_harness import Loop

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)

# --- seed_live_from_state, no loop ---
tmp = Loop(lux=200, screen=650)
ab = tmp.ab
filt = ab.SensorFilter(4, ab.DEFAULTS)
now = 1_000_000.0
prior = {
    "ts": now - 2, "enabled": True, "mode": "auto",
    "lux": 199.0, "luxNow": 227.0, "screen": 66,
}
json.dump(prior, open(ab.STATE, "w"))
assert ab.seed_live_from_state(filt, now=now) and filt.live == 227.0
print("seed: fresh auto state keeps luxNow 227")

filt2 = ab.SensorFilter(4, ab.DEFAULTS)
json.dump({**prior, "luxNow": None}, open(ab.STATE, "w"))
assert ab.seed_live_from_state(filt2, now=now) and filt2.live == 199.0
print("seed: falls back to lux when luxNow is missing")

filt3 = ab.SensorFilter(4, ab.DEFAULTS)
json.dump({**prior, "ts": now - 40}, open(ab.STATE, "w"))
assert not ab.seed_live_from_state(filt3, now=now) and filt3.live is None
print("seed: stale file (>30 s) is not reused")

for mode in ("off", "lid closed", "not running"):
    filt_m = ab.SensorFilter(4, ab.DEFAULTS)
    json.dump({**prior, "mode": mode}, open(ab.STATE, "w"))
    assert not ab.seed_live_from_state(filt_m, now=now) and filt_m.live is None, mode
print("seed: off / lid closed / not running are not reused")

# --- full loop: first passes have no sample, like the background reader ---
loop = Loop(lux=200, screen=650, conf={"debugLog": True})
ab = loop.ab
# The previous daemon left a fresh reading. time.time in the loop is clock+1e9.
json.dump({
    "ts": loop.t0 + 1e9 - 1, "enabled": True, "mode": "auto",
    "lux": 199.0, "luxNow": 227.0, "screen": 66,
    "min": 1, "max": 100, "keyboard": True,
}, open(ab.STATE, "w"))

real_init = ab.SensorReader.__init__
def init(self, *a, **k):
    real_init(self, *a, **k)
    real_take = self.take
    def take(t):
        # No sample for the first 0.5 s (the in-flight first sysfs read).
        if loop.now() < 0.5:
            return None
        return real_take(t)
    self.take = take
ab.SensorReader.__init__ = init

# Cover the sensor as soon as the first sample can arrive, then uncover.
def cover(lp):
    lp.room(0)
def uncover(lp):
    lp.room(200)
loop.run(8, events={0.5: cover, 7.0: uncover})

early = [(t, d) for t, d in loop.states if t < 0.5]
assert early, "no state written before the first sample"
assert all(d.get("luxNow") == 227.0 for t, d in loop.states if t < 0.5), [
    (t, d.get("luxNow"), d.get("mode")) for t, d in loop.states if t < 0.5]
# HeroLines would keep " · 227 LX" during that gap
js_here = os.path.join(here, "..", "HeroLines.js")
# already covered by test_hero_lines; assert the state the popup would see
first = early[0][1]
assert first["luxNow"] == 227.0 and first["mode"] == "no reading"
print(f"loop: {len(early)} writes before first sample, luxNow stayed 227 (mode {first['mode']})")

# After the first sample (hand covering: 0 lx, no prior median in the new
# filter), the live reading may become 0 — that is a real dark reading, not a blink.
later = [(t, d) for t, d in loop.states if 0.5 <= t < 7.0]
assert later and any(d.get("luxNow") == 0 or d.get("luxNow") == 0.0 for t, d in later), [
    (t, d.get("luxNow")) for t, d in later[:8]]
print("loop: first sample after the gap can show 0 lx (a real dark reading)")
print("ok")
