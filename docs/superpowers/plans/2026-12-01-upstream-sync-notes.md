# Upstream sync 2026-12-01 — verification notes

Branch `chore/upstream-sync-2026-12-01`, based on `master` after the Plan B merge
(`53613939`). Vendored base refreshed from `~/caelestia@d88fc0a1`; 18 commits
triaged, 8 ported (Tasks 1–8), 4 deferred, 6 skipped (see the plan's scope table).

## Gate

| Step | Result |
|---|---|
| `bash tests/run.sh` | **29 passed, 0 failed** (before and after the last commit) |
| `bash tests/upstream_ports_test.sh` | 25 assertions, all passing; one per port |
| Deploy | `./install.sh --update --no-install --on-conflict keep --non-interactive`; every touched file byte-identical between `shell/` and `~/.config/quickshell/caelestia/` |
| Restart | `Configuration Loaded`, **0** lines matching `Type .* unavailable`, `is not defined`, `Unable to assign`, `ReferenceError` |

## Live behaviour

- **Utilities width (`e2d12b9c`)** — utilities open, then sidebar opened: the
  utilities panel keeps its full width (cards, toggles and the "Keep Awake" row
  stay laid out), no zero-width collapse.
- **Bluetooth `paired` (`fb870e26`)** — popout lists both paired devices
  (`Beshoy Ehab`, `SD-1001`) and each row shows the **trash/forget** control,
  which is `Loader { active: device.modelData.paired }`. With the old `bonded`
  that loader was inactive and the control was missing. The connected-state
  `link_off` icon could not be exercised: both devices are powered off and
  `bluetoothctl connect` fails with `br-connection-page-timeout`. The popout
  lists exactly the paired devices, so the filter fix is confirmed even though
  the connected branch is not.
- **Visualiser centre gap (`7188d480`)** — measured from screenshots against a
  white-noise source (so every band lights), counting bar pixels at the bottom
  row band and excluding the bright wallpaper art:
  - `centerGap 0.2` → gap 423 px, centred at 960 of 1920;
  - `centerGap 0.5` → gap 997 px, centred at 960.
  A config delta of 0.3 moved the gap by 0.302 of the drawing width, so the C++
  property, the QML binding and the config file all agree. The ~2 % excess over
  the nominal value is the per-slot `spacing` inset at the inner edge of each
  half. A third pass measured against a silence frame instead of by brightness
  (wallpaper-independent, and it also catches dimmer bars): `centerGap 0.2` →
  533 px of a 1897 px drawing = 0.281, centred at 960.
- **Idle inhibitor (`374d3ce3`)** — `ipc call idleInhibitor toggle` then
  `isEnabled` → `true`; toggling again clears it.
- **PAM messages (`a1cceed4`)** — wiring only, no lockout to reproduce:
  `onPamMessage` now feeds `lockMessage` for non-prompt messages, `PamError`
  feeds `passwordErrorMessage`, and the English `"The account is locked"`
  matcher is gone.
- **nmcli/VPN (`6e6577dd`, `284d111f`)** — covered by assertions; a live nmcli
  invocation was not forced.

## Additions beyond the port

- `Nexus → Wallpaper & style → Visualiser` gained a **Centre gap** slider. The
  upstream commit exposes the value in config only, which left the new property
  unreachable from the settings app; the slider maps 0–100 % onto `0–0.8`
  (1.0 would leave no bars at all).

## Open issues found during verification (not introduced by the sync)

1. **`layout popover <name>` paints at the top of the screen.** `PopoverBroker.
   openNamed()` deliberately sets no anchor, so `currentCenter` binds to `0` and
   `ClipWrapper` positions the content above the screen. Hover-opened popovers
   are unaffected. Fix: resolve the entry's widget item when the frame opens a
   popover by name.
2. **The gap slider's track writes the value on click, including 0 at the left
   edge.** This looks like a bug but is the normal `StyledSlider` contract: a
   click on the track jumps the knob there and emits `moved` / `interaction`.
   While verifying I clicked the track by synthetic input (`ydotool`) and the
   value became `0`; I initially misread that as the config layer dropping the
   property. It is not: with the file at `0.2`, the key survived a restart
   (`t+10s` and `t+35s`), opening the page did not rewrite it, and the
   difference-based measurement showed the gap live (0.281 of the drawing).
   No serialisation or load-path defect was observed — `rounding` and `spacing`
   round-trip the same way as `centerGap`.
   Residual risk worth a follow-up: `SliderRow` value is 0–0.8-normalised and
   the display string rounds to whole percent, so a user cannot dial in exactly
   0.2 from the UI — they get whatever the click maps to (e.g. 19 %, 21 %).
