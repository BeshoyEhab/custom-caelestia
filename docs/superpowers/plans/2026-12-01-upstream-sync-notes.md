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
  half.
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
2. **`background.visualiser.centerGap` does not survive a save.** The running
   shell rewrites `centerGap: 0` into `~/.config/caelestia/shell.json` even when
   the file says `0.2`, and the visualiser then renders with no gap. Confirmed
   by `grep centerGap shell.json` after two different restarts: the key is
   absent in no case, and the value is `0` again within a minute of startup.
   Pre-existing behaviour for other keys is unaffected (`rounding`/`spacing`
   round-trip correctly), so the top suspect is the newly added property or the
   new slider row, not the config loader in general.
