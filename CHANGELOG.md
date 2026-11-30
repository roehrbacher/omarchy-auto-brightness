# Changelog

Newest first. The version is `manifest.json` `version`; each commit subject starts with it.

## 2.17.0

The live lux sits next to the screen level, the version appears when you hover the header, and your brightness changes are logged once they settle.

- **Live lux in the SCREEN header.** The right-hand label is one flush-right string, `NOW 68% · 270 LX` (live `luxNow`, one decimal under 10 lx, otherwise an integer), with tabular digits so same-length numbers do not wobble. The line may shift only when the digit count changes. When there is no reading (service not running, turned off, or the lid is closed) the lux is dropped and the label is just `NOW 68%`. The tagline is one full-width line again and elides if it is long. "Following the light" and held states no longer repeat the lux (a hold says "Screen at N%" or "Reading the room"). A daemon start keeps the last reading in the state file, so " · N LX" does not blink out while the first sample is still in flight.
- **Version on hover.** Hovering the top row (big icon, heading, tagline, switch) fades in a small, dimmed `v2.17.0` next to the heading, in 140 ms with the same ease as the stock Reminder / Idle / Screen recorder indicators. It fades out after a 120 ms delay, and does not move the layout. The number comes from `manifest.json`.
- **Settled manual-change log.** A brightness-key hold, the stock slider or `brightnessctl`, and a keyboard-light key press, are one line in the quiet default log and in the debug log, 1.5 s after the last step: `event`, `what` (screen or keyboard), `from`, `to`, `offset` (screen), `lux`, `mode`. Auto still does not undo your keyboard level.
- Proof: `tests/test_hero_lines.py`, `tests/test_manual_change.py`, `tests/test_lux_hold_on_start.py`. Offscreen software render of the popup with a 3-digit, a 1-digit decimal and a 5-digit reading (no gap after the dot), without lux (off), a long full-width tagline, and the version hidden and shown.

## 2.16.6

The log is quiet by default. A debug log still has the detailed history when you want it.

- **Default log: faults and state only.** `decisions.jsonl` no longer stores every light reading, heartbeat or fade. Light readings show when you are at the laptop and when the lights are on, so they stay out of the log unless you ask. What remains: errors, sensor faults (an impossible-value quarantine, or a stuck-zero episode), and state changes (start, stop, mode). A stuck-zero episode is a run of exact 0 lx after a real reading, not a lights-off that went through 1 to 5 lx first; it is noted once after about 10 s and once when it ends.
- **Debug log, opt-in.** `omarchy-auto-brightness debug-log on` (or `"debugLog": true` in the settings file) writes the previous detailed log: every decision, with lux, heartbeats, fades, keyboard and memory. `debug-log off` goes back. The file is still capped at 1 MB with one older copy, either way.
- Proof: `tests/test_debug_log.py`. The default writes no per-reading lines; debug-on writes them; the size cap still rotates.

## 2.16.5

The light sensor is read once a second, so the screen no longer goes dark for minutes in a lit room.

- **Read once a second, always.** 2.16.0 read twice a second (four times with the popup open). On this XPS that left under 0.45 s between the end of one read and the start of the next, and the sensor firmware then answered 0 lx and kept answering 0 until a longer gap. Measured: 2 Hz went to 0 and stayed there (91 to 100 % zeros); 1 Hz was 0 % zeros and recovered from a stuck 0 on the next read. The daemon now reads once a second, including with the popup open and the fresh read on wake, and never starts a read until 0.9 s after the last one ended (`sampleSeconds` 1, `popupSampleSeconds` 1, `sampleMinGapSeconds` 0.9). The 2.16.4 zero rules stay as a safety net. The 4 s median still has about four samples. Live lux in the popup updates once a second, and a lamps-on may be about half a second slower. The loop still wakes every 0.25 s when not fading, so sliders stay live.
- Proof: `tests/test_sensor_read_gap.py` checks the gap never goes under 0.9 s at 1 Hz, with the popup interval, and after a wake flush. `tests/test_sensor_cadence.py` checks 1 Hz reads during a fade, with brightness writes still at 60 Hz. All earlier fixtures still hold; the three real lights-off replays dim as before.

## 2.16.4

No more dims in a dim, unchanged room, and the daemon reads one light sensor.

- **An exact 0 lx never beats a non-zero reading, at any light level.** Before, zeros were only distrusted above 20 lx, so in a 6 to 20 lx room a dropout counted at once or the other sensor's 0.0 won while the first was ignored after an impossible value: the screen went to 1 % for 28 to 97 s, or dipped for 4 s, with the keyboard on. Now zeros wait `zeroDropoutSeconds` (60 s), unless a faint reading (1 to 5 lx, `faintLux`, was `zeroDropoutLux` 20) came just before: that is a real lights-off and still counts after `zeroTrustSeconds` (3.5 s). A zero with nothing before it (start, resume) is just the reading. Darkness that reads only exact 0 lx from the first sample, and a sensor covered in a lit room, take about 63 s to the first dim.
- **One sensor, read once.** The XPS lists the same chip twice: a plain light sensor and a colour view (colour temperature, chromaticity) that mostly reads 0.0 and often agrees with the plain one to the lux. The daemon now reads only the plain one, each time once, so the sensor hub gets half the requests and the log's `raw`, `median` and `readMs` are single numbers. `omarchy-auto-brightness sensors` shows the one it reads.
- **Removed what only existed for the second sensor:** the brighter-sensor vote, the "sensors disagree, using the lower" rule, the quarantined-lit-sensor override from 2.16.2 and its test, and the per-sensor lists in the filter and reader. The impossible-value quarantine (30 s, screen holds) and the 90 s glitch-episode rule stay.
- **Costs, measured on the replays:** after an impossible value the sensor is ignored for 30 s with no second sensor to carry the room, so lamps switched on during that time are followed up to 30 s late (the lights-off replay with a burst: 10 s instead of 5 s). An in-range garbage burst of over 10 s with no impossible value would no longer be vetoed by the other sensor. Waking in a dark room when the first reading is a stale 1 to 5 lx takes about 15 s to go dark (was 3 s) because the 0 after it now waits 3.5 s.
- Proof: `tests/test_xps_glitch_dims_3.py` (the 15:48, 15:53 and 16:00 glitches and the lamps-on) holds all three dims and follows the lamps in 4 s; `--old` with a 2.16.3 copy reproduces the logged dims. The six earlier lit-room glitches still hold; the three real lights-off replays dim, light the keyboard and reach 1 % exactly as before. `tests/test_sensor_choice.py` checks the plain sensor is chosen in any device order and that only its file is read; `tests/test_zero_dropout.py` checks the zero waits at 300, 20, 16, 7 and 6 lx and at 5 to 1 lx.

## 2.16.3

The service can no longer swell to almost 1 GB.

- **No swap for the service.** One long 2.16.1 run ended at a 960 MB memory peak with 796 MB in swap. The unit's `MemoryMax=64M` only capped RAM, so everything over it went to swap instead. The unit now sets `MemorySwapMax=0` and `MemoryHigh=48M` next to `MemoryMax=64M`. If anything grows past the cap now, the kernel kills it: a helper process like `hyprctl` gets killed and the daemon keeps running (`OOMPolicy=continue`); if it's the daemon, systemd restarts it after 10 s. A normal run uses about 20 MB.
- **Memory in the decision log.** Every decision line carries `memKB`: the daemon's RSS and swap, and the whole service's RAM and swap (helpers included). Growth shows up with its time and trigger. On the XPS, short soaks of fades, sensor reads, D-Bus writes and state writes all stayed flat, so what grew in that run is still open.
- **A stuck `brightnessctl` can't stall the loop.** The fallback after a failed logind call gives up after 5 s (it had no timeout).
- `tests/test_memory_guard.py`. Also new: `tests/test_xps_glitch_dims_3.py` with `tests/xps-glitch-dims-3.jsonl`. It replays three dim-room glitches (about 6 to 20 lx) that this version still lets through: a 3 s zero on sensor0, an impossible-value quarantine that left only sensor1's 0.0, and six minutes of bursts that sent the screen to 1 % three times. It also replays a real light change, lamps switched on (6 to 30 lx in one step), which must be followed within about 4 s. By default it checks that the replay matches the log. `--fixed` asserts the glitches are held, for when the sensor-side fix is decided. No sensor-side change in this version.

## 2.16.2

The screen and keyboard no longer go dark for a few seconds in a lit room.

- **Longer sensor dropouts held.** Both XPS sensors sometimes report exactly 0 lx for 27 to 45 s in a lit, unchanged room (100 to 260 lx). 2.16.1 believed zeros on their own after 20 s, so these dimmed the screen part-way or to 1 % and lit the keyboard, then sprang back. Exact zeros straight from a lit room now count only after 60 s (`zeroDropoutSeconds`). A real lights-off is unchanged: every one in the log read 1 to 5 lx first (the screen lights the room a little), so it still dims after about 3.5 s. Only darkness that reads exactly 0 lx on both sensors from the first sample waits longer: about 63 s to the first dim (was about 23 s).
- **A quarantined lit sensor beats a zero.** After one impossible value, a sensor is ignored for 30 s even though it keeps reading the room. When it read 259 lx while the other sensor read 0, 2.16.1 used the 0 and dimmed a 251 lx room to 37 %. Now its lit reading wins over an exact 0.
- Proof: `tests/test_xps_glitch_dims_2.py` replays six logged dims from `tests/xps-glitch-dims-2.jsonl` (2.16.1: 1 %, 1 %, 37 %, 37 %, 1 %, 1 %, keyboard on in four; now all held, keyboard off) and three logged real lights-off events (same dim, 1 % and keyboard timing as before). `tests/test_quarantined_lit.py` covers the quarantine case.

## 2.16.1

No hover tooltip on the bar icon any more, like the stock Omarchy bar icons;
the details are in the popup. The popup's on/off switch keeps its tooltip.
No daemon change.

## 2.16.0

No more dims in a lit, unchanged room, plus keyboard, wake and replacement fixes.

- **Unexpected dims fixed.** The XPS sensors report exactly 0 lx when a read gets no answer, sometimes for 6 to 17 s, and 2.15 believed it in three ways: after an impossible reading had cleared a sensor's history it forgot the room was lit and trusted zeros at once; the 3.5 s check lapsed once the 4 s median aged out; and with every sensor quarantined it fell back to their fresh 0. The dark-to-bright jump rule then held the false dim for 10 s more. Now each sensor remembers its last lit median across a quarantine; zeros are never trusted while any sensor reads a lit room; exact zeros on their own count only after 20 s (`zeroDropoutSeconds`), or after 3.5 s as before when a faint 1 to 20 lx reading came first (lights off, a hand over both sensors); all sensors quarantined holds the screen; and a jump back to the light from before a dim (within `returnSeconds`, 2 min) is followed at once. Replay of the three logged events: `tests/test_xps_glitch_dims.py` with `tests/xps-glitch-dims.jsonl` (2.15.3: 1 % with the keyboard at 2, 52 %, 71 %; now 81 %, 74 %, 100 %, held, keyboard off). Lasting darkness that reads only exact 0 on both sensors now takes about 23 s to the first dim (keyboard about 31 s).
- **Small manual changes stick:** a change of 0.5 % (at least 2 raw steps) counts as yours, so +1 % is no longer faded back. `tests/test_manual_small_step.py`.
- **Keyboard after a lock blank:** auto waits for Omarchy's `omarchy-brightness-keyboard restore` (up to 6 s, writes under its lock), so your level comes back, including off, and auto only changes it when the room crossed a keyboard line during the blank. Fixes the race with the restore and the off-then-bright flash. `tests/test_kbd_blank.py`.
- **Auto never sets keyboard level 2:** `kbdMaxLevel` 1 by default, like macOS (about 25 % in the dark); `set kbd-max 2` brings level 2 back. A key press to 2 still sticks. The low-battery cap and its "Low battery" line only apply with level 2 allowed.
- **Sensor reads 2 Hz** (4 Hz with the popup open) in a background thread instead of on every 60 Hz fade step; fades stay at 60 Hz and are no longer stalled by 0.2 to 0.5 s reads. In 48 h of XPS log, 30 % of the impossible readings fell during fades, which were 3.8 % of the time. Each decision line logs `readMs`. `tests/test_sensor_cadence.py`.
- **Screen wake like a MacBook:** after a blank the room is read fresh and followed with a 0.4 s fade (Apple US 8,743,161 / US 11,755,143); brightening in a dark room (under 10 lx) keeps the normal fade. `tests/test_screen_wake.py`.
- **Replaces other automatic brightness** like a `clonedFrom` plugin: `omarchy-brightness-auto.service`, `wluma.service` and `omarchy-brightness-keyboard-auto.service` are stopped for the session (never disabled or masked), and Omarchy's keyboard-auto toggle is set. `restore-replaced` (in `uninstall.sh`) undoes it. `tests/test_replace_upstream.py`.
- Tests that run the daemon loop share `tests/loop_harness.py`.

## 2.15.3

Docs only, no behaviour change. The README now says this is tuned for and only
tested on the Dell XPS 14, and has a Hardware section for what is generic,
what is XPS-specific, and which lux thresholds to tune on another laptop.
The GitHub repo description says the same.

## 2.15.2

No behaviour change. Comments, docs and tests no longer say when or where the recordings behind the tests were made; they keep what was seen. Two replay tests and their recording have neutral names now: `tests/test_kbd_dips.py`, `tests/test_screen_dips.py`, `tests/sensor-dips.txt`. The glitch replay uses seconds since the recording started instead of clock times.

## 2.15.1

Pre-release checks (poteto review, security audit, implicit state machines review, publishing hygiene). Two bug fixes and docs.

- "Service not running" now shows when the service has died or was stopped. Before, the state file stayed in `$XDG_RUNTIME_DIR` and the popup and `status` kept showing its last values as live (for example after a hand-edited settings file with `"min": "abc"` made every restart crash before the first write). The daemon now stamps the file on every pass (`ts`); a stamp older than 30 s means not running. Test: `tests/test_stale_state.py`.
- A popup click is no longer dropped when it repeats the value the popup sent last time and the setting was changed elsewhere in between (the CLI, or the popup on another monitor). Example: off in the popup, `omarchy-auto-brightness on` in a terminal, off in the popup again did nothing. Delivered values are now forgotten. Test: `tests/test_popup_pump.py`.
- LICENSE: the "Portions" line named the wrong project (a clipboard manager); it now names the Omarchy shell panels the popup follows.
- README: requirements, where the bar entry goes, and the walk-away flag explained without assuming a private plugin.

## 2.15.0

Keyboard backlight capped at level 1 on low battery.

- On battery (status Discharging) below `kbdLowBatteryPercent` (default 15, 0 = off), auto sets the keyboard backlight to level 1 at most and lowers its own level 2 to 1. Only what auto sets is capped: a key press to 2 still sticks, as before. The charger lifts the cap. The screen curve is unchanged.
- The battery comes from `/sys/class/power_supply` (the laptop's own battery; peripheral batteries with scope Device are ignored), read at most every 10 s.
- Why 15 %: Omarchy has no percentage-based battery saver. `omarchy-powerprofiles-set` switches the profile when the charger is plugged in or out, and the shell's battery service only warns at 10 %.
- State file: `lowBattery` (the cap is active). Status line: "Low battery · Keyboard backlight N" replaces "Dark room · Keyboard backlight N" while it applies.
- Test: `tests/test_kbd_low_battery.py`.

## 2.14.0

Fewer status lines, keyboard backlight as one row.

- Removed status lines: "Waiting for the sensor", "Paused · screen off", "Held by walk-away" and "The room can't decide". The daemon still holds on a blanked screen and on the walk-away flag; while held (or before the first reading) the popup shows plain facts that stay true: "Room at N lx" and "Screen at N%" (or "Reading the room" when it has neither).
- The `restless` state field and its tracking are gone.
- Keyboard section is one row: "Keyboard backlight" with the switch on the right and a dim "Turns on automatically in the dark" under it (body / bodySmall, 1 px apart like a stock Bluetooth device row). No section title. Status lines say "Keyboard backlight N".
- Popup height 309 -> 283 px.

## 2.13.0

Status line round 3, keyboard section without help text.

- Sensor glitch handling no longer shows in the popup ("Ignoring a sensor glitch" is gone, and the state file no longer carries `glitch`). It is still in the decision log.
- The keyboard section is just its title and the "Follow the room light" switch.
- New status lines for edge cases. Fixed (they change what the screen does): "Always full blast" (min = max = 100 %), "Max 1% · vampire mode" (min = max = 1 %), "Locked at N% · sensor on a break" (min = max otherwise, or min > max from a hand-edited file; not while a brightness-key offset moves it), "Woke up in the dark · going easy" (resume or lid open in a dark room). In the rotation: "Your keys maxed it out" / "Your keys dimmed it all the way" (offset pinned the screen at 100 % / 1 %), "Dark in here · keyboard is yours" (dark room, keyboard follow off), and one fun fact: "Direct sunlight · shades on" (20000 lx or more), "Pitch black · night owl hours" / "Pitch black in here" (under 1 lx, 22:00 to 06:00 or otherwise), "The room can't decide" (the settled lux moved 4+ times in a minute, new state field `restless`), else "Reading the room". At most four lines cycle.
- The lines live in `HeroLines.js` (installed with the plugin). `tests/test_hero_lines.py` prints the line for every state (needs node).
- Not added: battery vs charger, because the daemon does not read the power supply and this round adds no new data sources.

## 2.12.0

Popup round 2: a live status line, a simpler keyboard section, live sliders and live lux.

- Status line under the title works like stock Bluetooth/Tailscale. In normal operation it cycles every 2.8 s with the same fade: "Following the light · N lx", "Screen at N %" or "Your +N % held", "Dark room · Keyboard light N" when the light is on, and "Reading the room". Special states show one line: "Dimming to N %", "Brightening to N %", "Holding for video", "Ignoring a sensor glitch", "Awake · matching the room", "Held by walk-away", "Paused · screen off", "Paused · lid closed", "Waiting for the sensor", "Turned off", "Service not running". The state file has the new fields for this: `luxNow`, `fadeTo`, `glitch`, `videoHold`, `waking`, `dark`.
- Keyboard section: the Off/1/2 buttons are gone (the laptop has a key for that; `kbd-level` stays in the CLI). One switch, "Follow the room light", for the existing `keyboard` setting, with help text on what auto does.
- Sliders are live. Before, the value label only moved after release, the knob jumped back to the old value on release until the CLI answered, and the screen only changed after the daemon's next 0.5 s pass plus a normal 1.5 to 10 s fade. Measured offscreen (drag min 8 -> 40 % in 2 s): label never moved during the drag, screen first changed 2.3 s after the drag started and reached 40 % 1.76 s after release. Now the label follows every move (median 0 ms, max 20 ms), the knob never jumps back, the screen starts moving after 134 ms, trails the finger by about 5 points (0.3 s) and reaches 40 % 135 ms after release. The popup sends the newest value, one CLI call at a time. The daemon follows a min/max change with 0.15 s fades for 2 s (`previewSeconds`, `previewFadeSeconds`). Reads of the state file never override a value you just set until the daemon reports it.
- Live lux. The popup showed the settled lux the screen follows, 4 to 5 s behind the room, and on a big drop first a part-way value (200 -> 40 lx showed 89.8 lx after 4.7 s). It now shows `luxNow`: the current sample with the glitch rules (range, quarantine, 0 lx drop-outs, sensors disagreeing, glitch episode) but without the 4 s median. Measured: 4 to 61 ms after the sensor change (14 changes). Test: `tests/test_popup_state.py`.
- With the popup open the daemon samples at 10 Hz (popup touches `$XDG_RUNTIME_DIR/omarchy-auto-brightness.watch` every second; stale after 2.5 s). The popup re-reads the state file on change (inotify) instead of every 0.25 s; closed, every 10 s, no process started.
- Popup font is `Style.font.menuFamily`; "NOW N %" is `Style.font.bodySmall` instead of caption.

## 2.11.0

New popup layout, manual keyboard light levels, and the popup no longer lags.

- The popup uses Omarchy's own building blocks, like the stock Bluetooth popup: `PanelHero` header (big icon, bold title, caps status line, on/off switch on the right), `PanelSeparator`, and sections with `PanelSectionHeader` 14 px apart, all flush left, 380 px wide. Body text is `Style.font.body`, help text `Style.font.bodySmall`, dim text `Qt.darker(foreground, 1.4)`.
- Keyboard light buttons Off, 1 and 2 under "Keyboard light (manual)". The selected button is the current level. A manual level works like a key press: the daemon is not told, so it changes the light again only when the room gets dark or bright enough for another level, the screen comes back on after a hold, the lid opens or the laptop wakes. The section is hidden on machines without a keyboard backlight. New CLI command `kbd-level N` (clamped to the keyboard's levels).
- The state file and `status` now include `kbdLevel` and `kbdMax`.
- Popup lag fixed. The popup ran `omarchy-auto-brightness status` (a Python start) every 1.5 s while open, so a change showed up to 1.5 s late (measured offscreen: median 743 ms, max 1483 ms after the daemon wrote it). Before 2.11.0 the keyboard level was not shown at all, and after a click the switches waited for the next poll. The popup now reads the state file directly every 0.25 s while open (median 226 ms, max 257 ms) and every 10 s while closed, with no process started. After a click, the new settings and keyboard level show at once.
- Note: the lux shown is the settled value the screen follows, so it still moves only after the 4 s sensor median and 2 s settle time. That delay is part of the filtering, not the popup.

## 2.10.2

Pre-release checks (security audit and implicit state machines review). One bug fix.

- Pressing brightness up while the screen was only part-way dimmed no longer gets undone. Your offset was anchored to the part-way value (about 13 lx after lights off at 200 lx). When the full dim reached 0 lx about 6 s later, that looked like the light moving 14x, so the offset was cleared and the screen faded to the minimum. The README says the offset stays until the room light moves more than 2.5x from where you set it, and the room had not changed after the press. A key press during the part-way dim now accepts the darkness the dim was heading for, so your level stays. When the lights come back on, the 2.5x rule still clears the offset. Test: `tests/test_manual_during_dim.py`.
- The part-way dim is now one explicit state, the lux it is heading for (`staged_to`), instead of a separate on/off flag.

## 2.10.1

Quality pass. Two bug fixes, no other behaviour change.

- A 2 s burst of garbage from one light sensor no longer brightens the screen when it arrives during a fade. The daemon reads the sensors 60 times a second while fading and twice a second otherwise. The per-sensor median counted readings, so the burst outvoted the calm readings before it. In a 300 lx room the screen went from 66 % to 91 % and took about 9 s to come back. The median now weighs each reading by how long it lasted. Test: `tests/test_fade_cadence_burst.py`.
- Turning the lights off in an already dim room (3 to 5 lx) now takes the keyboard light to level 2. The part-way dim stopped at about 1.2 lx, the real 0 lx reading was inside the 2 lx deadband, and the keyboard stayed at level 1. The part-way dim now finishes at the real reading. The screen was already at its minimum, so it does not change. Test: `tests/test_dim_room_to_dark.py`.
- `tests/simulate.py` is now `tests/test_simulate.py` and passes again. Its timings were from before 2.6.0, and its keyboard level 2 check had caught the bug above.
- Code cleanup: config values are read from `DEFAULTS` without second fallback values that disagreed with them (`zeroTrustSeconds` 8 s against 3.5 s, for example). State that was created on first use is set up in the constructors. A leftover `if True:` block is gone. The module docstring and the comment on `dimSeconds` describe the current behaviour.
- The version history moved from the README to this file. The README lists only current behaviour and settings that exist (`curve` and `floor` never did).

## 2.10.0

Ignores the light sensors' short drop-outs to exactly 0 lx (seen in a real session: the screen dimmed and came back in an unchanged room). An exact 0 from a lit sensor only counts once it holds 3.5 s, so real darkness still dims.

## 2.9.0

Smoother fades. Brightness now changes about 60 times a second during a fade (was 10) and moves in even perceived steps (log scale, like macOS) instead of straight lines, so no step is visible: brightening 5% -> 80% used to jump up to 39% at once, now at most ~5% (relative) per 1/60 s. Writes go to logind over one kept D-Bus connection (brightnessctl as fallback).

## 2.8.1

Fixes another full-brightness jump seen in a real session: when the two sensors glitched one after the other, the sensor still reading the real dark room was ignored and the other one's 43000 lx won. The sensor cross-check now always includes every sensor, and for 90 s after any impossible reading a dark -> sunlight jump is not believed at all.

## 2.8.0

One light sensor alone sending garbage (~43000 lx or impossible 170000 lx in a dark room, for 10+ s) no longer maxes the screen: a sensor that reports an impossible value is ignored for 30 s, and when one sensor says sunlight while the other says dark, the lower one is used. Every brightness decision is now logged (raw and filtered lux, target, current, mode, trigger) to `~/.local/state/omarchy-auto-brightness/decisions.jsonl`, capped at 1 MB with one older copy.

## 2.7.0

Waking from suspend or opening the lid reads the sensor fresh and follows it at once for 3 s (0.4 s fades, keyboard light without the 3 s wait), so a dark room is dark within ~3 s. Fixes the keyboard light never turning on when the dark reading landed inside the 2 lx deadband after a part-way dim.

## 2.6.1

No behaviour change. Confirms (with a test) that brightness keeps following the light on the lock screen; the README wrongly said it held while locked. Removed the unused lock check.

## 2.6.0

Apple-style timing, copied from Apple's patents (no habit learning, light sensor only).

- Fade length follows the size of the change (US 2012/0019493): dimming 1.5x or 3x takes
  ~5 s, 10x or more ~10 s; brightening 1.5x takes ~5 s, 2x or more 1.5 s. Eyes adapt
  slower to darkness, so the screen never dims faster than it brightens.
- In the dark it waits longer before dimming further (US 10,235,970): the settle wait
  doubles at 0 lx and is normal from 10 lx up. Brightening back stays quick.
- Already in place: a change must last (settle, spike median, jump rule) and be big
  enough (12 % / 2 lx deadband); readings outside 0-60000 lx are ignored; keyboard light
  only in low light; the keyboard's own firmware idle-off is left alone.

Not 1:1: Apple's actual lux curve is unpublished; True Tone and per-frame ramps don't
exist here; Apple's curve learning is left out on purpose. `omarchy-auto-brightness`
with `"appleRamps": false` in the config goes back to the 2.5.0 fades.

## 2.5.0

Faster dimming. A big drop (sensor covered, lights off) now dims part-way after ~5 s (`dimQuickSeconds` 2.5 s after the 4 s sensor median: half the drop, counted in log-lux) and fully after ~10 s (`dimHoldSeconds` 8, was 12); fades down take 4 s (`dimSeconds`, was 7). Covering the sensor at 300 lx: first dim after 5 s, fully dark after ~14 s (was 14.5 s / ~21 s). Cost: dips of 4-7 s now dim part-way (in the recorded dip replay down to ~37 % instead of staying at ~65 %) and come back within ~1.5 s; 2 s dips still do nothing. Brightening and the spike/burst protection are unchanged. The keyboard light waits for the full dim (on after ~13 s of darkness).

## 2.4.0

The screen gets the same wait: a drop to under half the light (`dimBigRatio`) must hold for 12 s (`dimHoldSeconds`, every sample) before the screen dims, so 2-7 s dips (250 -> 0 lx) no longer fade it 67% -> 1%. Smaller dims and all brightening stay quick. The keyboard wait (`kbdOnSeconds`) is now 3 s on top of that, so a really dark room still lights the keys after ~15-17 s.

## 2.3.0

Keyboard light like a MacBook: it only turns on (or goes to level 2) after the darkness has lasted 15 s (`kbdOnSeconds`), and turns off as soon as it is bright again. Short 0 lx dips (shadows, sensor dropouts of 2-7 s in a 200-400 lx room) no longer switch it on.

## 2.2.2

Implausible jumps (from under 50 lx to over 5x+500 lx, or over 20000 lx) must hold for 10 s with every sample high, so the XPS sensors' bogus 6 s bursts (0 -> 41008 lx in a dark room) no longer flash the screen to 100%. Normal brightening stays fast.

## 2.2.1

Dark-end hysteresis: lux changes under 2 lx are ignored and the curve treats 0-2 lx as dark, so the sensor's 0 <-> 1 lx wobble no longer fades the screen 1% <-> 13%.

## 2.2.0

Keeps adjusting on the lock screen (only pauses while the screen is DPMS-off) and re-applies the keyboard level after a pause; a 4 s per-sensor median drops the XPS 14 light sensors' bogus 1-2 s bursts (dark room suddenly reading ~40000 lx).

## 2.1.1 and earlier

- 2.1.1: your min is the real floor (no hard 8 %); keyboard thresholds calibrated to the XPS 14 sensors.
- 2.1.0: Apple-style keyboard levels with hysteresis.
- 2.0.0: MacBook-style offset instead of a pause, log-lux curve, fast brighten and slow dim, 2 s spike filter, no dimming during fullscreen video, fresh reading on resume and lid open.
- 1.0.0: ambient light sensors drive the screen and keyboard light; user service; bar control.
