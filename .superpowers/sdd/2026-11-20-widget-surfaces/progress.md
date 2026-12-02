# SDD ledger — plan: docs/superpowers/plans/2026-11-20-widget-surfaces.md

Branch `widget-surfaces` from master `0d6082ef` in the `widget-foundation`
worktree. Executor: inline (executing-plans).

## Pre-flight scan

| Row | Producer → consumer | Finding |
|---|---|---|
| 1 | T2 `fromBarEntries(entries, regions, knownIds)` → T3 | Plan text in T3 calls it with two arguments. Ruling: T3 passes `Layout.knownIds`. — Cost if wrong: migration could keep an id the registry dropped; the host still rejects it at render, so the failure is a blank frame slot, not a crash. |
| 2 | T2 `detachItem` reads `layout.screenHint` → `normalize` | `normalize` must preserve `screenHint` or the hint is lost before `detachItem` sees it. Ruling: `normalize` copies `screenHint` through and the persisted JSON never includes it. — Cost if wrong: a detached window lands on `"*"` and does not render; T3's restart round-trip gate catches it. |
| 3 | T3 `Layout.itemsFor(surface, region)` → T4, T7, T8, T9 | Schema takes `(layout, surfaceId, region)`; the singleton takes the surface object. Ruling: the singleton adapts with `surface.id`. — Cost if wrong: a TypeError on every dock bind (shell down); caught immediately by the seed screenshot. |
| 4 | T6 broker registry → T7, T8, T10 | T10's text introduces `unregisterBroker`, but T7 removes surfaces long before T10. Ruling: `unregisterBroker` lands in T6 with `registerBroker`. — Cost if wrong: a removed surface leaves a broker entry and `popover(name, id)` calls a destroyed object. |
| 5 | T7/T8 host contract (`popovers`) → T10 `PopoverSurface` | Consistent: both surfaces own a broker from T7/T8, T10 only draws it. No action. |

Pre-flight: 5 shared-interface rows, all ruled, none blocking.

## Task 1: LayoutConfig

- RED: `tests/layout_config_test.sh` → 1 passed, 8 failed (the one pass is the negative per-monitor guard).
- GREEN: `layoutconfig.hpp` (`CONFIG_GLOBAL_PROPERTY(QVariantList, surfaces, {})`), registered in `config.hpp`/`config.cpp` (both ctors, after `paths`) and `CMakeLists.txt` → 9 passed, 0 failed.
- Build gate: user ran `./install.sh --build` (sudo, no TTY here). Verified independently: `/usr/lib/qt6/qml/Caelestia/Config/libcaelestia-configplugin.so` rebuilt at 18:35 and the installed `.qmltypes` names `LayoutConfig`.
- Runtime gate: `qs` restarted (pid 31035), `Configuration Loaded`, 0 load errors, `shell.json` still parses and has no `layout` key yet (nothing written — the fallback is in-memory by design).
- Runner: 22 passed, 0 failed.
Task 1: complete (commits 0d6082e..39b09d9, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 2: LayoutSchema.js

- RED: `node tests/layout_schema_test.js` → ENOENT on `shell/modules/surfaces/LayoutSchema.js`.
- GREEN: 48 assertions pass covering migration (`fromBarEntries` → frame `shell`, regions `logo,workspaces` / `activeWindow` / `tray,clock,statusIcons,power`, no spacer, idempotent, unknown ids dropped), normalization defaults (`screen:"*"`, `size.fit`, `enabled:true`, `title:""`, `orientation:""`, options/children, input untouched), validation (duplicate id path `surfaces[1].id`, unknown kind, window-with-layer mount, panel slot missing/unknown ×2, unknown widget type, duplicate instance, frame-with-items), detach/attach/remove ordering, `setSurfaceEnabled`, `addWindow`/`addPanel` (layer + attached), `itemsFor`, `nextInstanceId`.
- Two implementation corrections during GREEN: `emptySurface` no longer derives a window title (normalize default must be `""`; only detach/add set `caelestia-window:<id>`), and the frame `items` check requires a non-empty array (every surface carries `items: []`).
- Runner: 23 passed, 0 failed.
Task 2: complete (commits 39b09d9..ecf58eb, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 3: Layout singleton

- RED: `tests/layout_service_test.sh` → 2 passed, 11 failed (file absent).
- GREEN: 15 assertions — `pragma Singleton`, `import Caelestia.Config`, `GlobalConfig.layout.surfaces`, no bare `Config.*`, `fromBarEntries(GlobalConfig.bar.entries, Registry.REGIONS, …)`, exactly one persisted write, `commit(` + `LayoutSchema.validate(` + `Registry.validateItems(`, 8 `commit(` sites, `IpcHandler { target: "layout" }`, `validate()`, no `Repeater`, `shell.qml` forces the singleton.
- Three real defects found by the runtime gates, each now covered by an assertion:
  1. `ipc call layout list` → `Target not found` — QML singletons are lazy, so the IPC handler did not exist until something bound to `Layout`. Fix: `shell.qml` imports `modules/surfaces` and binds `Layout.layout` once.
  2. `ReferenceError: GlobalConfig is not defined` — `qs.services` does not export it. Fix: `import Caelestia.Config` (assertion added).
  3. `layout validate` answered `ok:true` while `layout list` failed, because validating `undefined` returns an empty ok. The list gate is the real one; kept both.
- Round-trip gate (Review Focus #2): `layout detach clock` → `shell.json` `layout.surfaces` = frame + `window-1` (screen `eDP-1`, item `clock` region `end`); restart; `layout list` byte-identical (`round-trip identical: True`); `layout attach window-1` → surfaces `['shell']`, frame end back to `tray,clock,statusIcons,power`, persisted file matches.
- No runtime errors in `/tmp/opencode/qs2.log`; runner 24 passed, 0 failed.
Task 3: complete (commits ecf58eb..439f1ef, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 4: dock reads the layout

- RED: `tests/widget_test.sh` → 47 passed, 3 failed (`Layout.itemsFor` absent, `fromBarEntries` still called).
- GREEN: `Bar.qml` drops the `WidgetRegistry.js` import for `qs.modules.surfaces`, and the three regions bind `Layout.itemsFor(Layout.frame, …)` → 50 passed, 0 failed; no `unresolved-alias`.
- Parity (Review Focus #1), data gate: computed the legacy path (`Registry.fromBarEntries`) from the live `shell.json` entries and compared with `ipc call layout list` → both `{start:[logo,workspaces], center:[activeWindow], end:[tray,clock,statusIcons,power]}`; `PARITY: true`.
- Parity, pixels: `bar.persistent=false` + `showOnHover=true`, so the bar is hidden unless hovered. Revealed it with `ydotool mousemove` (real pointer motion — `hyprctl`'s Lua `cursor.move` produces no hover event), shot the bar-strip A/B: deployed the pre-change `Bar.qml` from `439f1ef9`, hovered, shot; restored the repo version and redeployed. Both strips show the same widgets in the same order at the same rows. Pixel-perfect diff is impossible here: the bar is translucent and the app behind it changed between shots.
- Runtime: 0 load errors; layout still the migrated frame; deploy byte-identical after restore.
Task 4: complete (commits 439f1ef..3760d5b, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 5: horizontal host + the SurfaceLayout rename

- RED: `tests/widget_test.sh` → 50 passed, 12 failed (missing core/row host, duplicated hit-testing).
- GREEN: `WidgetHostCore.qml` owns `frames`/`hitTest`/`frameFor`; `WidgetHost` (ColumnLayout) and `WidgetRowHost` (RowLayout, `Tokens.spacing.medium`) expose them as `readonly property var hitTest: core.hitTest` so call sites are unchanged → 63 passed, 0 failed; no `unresolved-alias`.
- **Critical regression found by the visual gate, not by the tests:** with the singleton named `Layout`, `layout list` was correct but the dock rendered **empty**. `/tmp/opencode/qs2.log` had `TypeError: Property 'itemsFor' of object QQuickLayoutAttached ... is not a function` — `Bar.qml` imports `QtQuick.Layouts`, whose attached `Layout` type wins the unqualified name. Fix: renamed the singleton to `SurfaceLayout` (`git mv`), updated `Bar.qml`/`shell.qml`/tests, and added two guards:
  - `tests/widget_test.sh` fails on any bare `Layout.` in `Bar.qml` (watched failing by re-introducing it, then reverted);
  - `tests/layout_service_test.sh` fails if `modules/surfaces/Layout.qml` exists.
- Method-value semantics verified before relying on them: a throwaway `qs -p` shell printed `MVTEST typeof=function call=hit:3 frame=frame:clock` for `readonly property var f: core.method`.
- Runtime after the rename: `Configuration Loaded`, `TypeError` count 0, hovered bar shows logo / workspaces 1–5 with icons / active-window title / tray / clock / status icons / power — i.e. the full pre-change dock.
- Plan amended (commit `17cead1d`) so Tasks 6–11 say `SurfaceLayout`.
Task 5: complete (commits 3760d5b..17cead1, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 6: PopoverBroker

- GREEN (structure): `tests/popover_broker_test.sh` → 30 passed, 0 failed; `tests/qml_test.sh` needed `PopoutState.qml` dropped from its explicit popout file list (the enum is a banister, not a test of existence) → 7 passed, 0 failed.
- Three real defects, all invisible to the structural test and each found by a runtime gate:
  1. **Hover was dead: `ReferenceError: popovers is not defined`** (`modules/bar/Bar.qml[69]`). An unqualified identifier resolves only against its own file's scope, so `popovers.request(...)` in `Bar.qml` could not reach `Wrapper`'s broker even though the property existed. Fix: `Wrapper` exposes `readonly property alias popovers: popoutState` and `Bar.qml` declares `readonly property PopoverBroker popovers: popouts.popovers`. Guarded by two new assertions (`Bar declares popovers from the wrapper's broker`, `Bar does not reach for the wrapper's internal id`), watched RED first: 34 passed / 1 failed with the declaration removed, 35 / 0 with it back.
  2. **The shell would not start: `Type annotations are not supported (yet)`** at `SurfaceLayout.qml[207]`. Quickshell's `IpcHandler` refuses optional parameters, so `function popover(name: string, surfaceId: string = "")` failed at load (`Type SurfaceLayout unavailable` → `Type PopoverBroker unavailable` → `Type Wrapper unavailable` → shell-down). Verified the second half separately: with the annotation dropped but the default kept, the shell loads and the verb answers `Function not found`. Fix: fixed-arity verbs — `popover <name>` (focused screen's frame), `popoverOn <surfaceId> <name>`, `popover ""` closes, plus `popoverState` / `popoverStateOn <surfaceId>`.
  3. **Deploy kept a stale `Network.qml`** (`1 added, 10 updated, 5 kept`). Its `.deploy-manifest` line is the old two-field form (`rel<TAB>mtime`, no sha256), so `--on-conflict keep` treats it as user-edited; the deployed file still required `PopoutState` while the rest of the tree had moved to `PopoverBroker`. Caught by `diff -q` per file before restarting; fixed by copying that one file and deleting the now-dead deployed `modules/bar/popouts/PopoutState.qml`. Worth remembering: `install.sh --check`/`--update` on a pre-sha256 manifest silently keeps files.
- **`popoverState` exists because the old gate was unmeasurable.** A popover has no layer surface of its own: `hyprctl layers -j` is byte-identical with one open, and pixel diffs over the crop are dominated by the video playing behind the bar (a y-sweep with a 3000px threshold produced phantom "hits" at 995–1070 that were pure video motion). `ipc call layout popoverState` → `closed` | `open:<name>@<y>` makes hover deterministic, and the `@<y>` proves the anchor binding tracks the item rather than freezing at open.
- Runtime gate (real pointer motion via `ydotool`, `popoverState` read after each move):
  - `popover battery` → `open:battery@0` (IPC open has no anchor), battery popover drawn at the bar (screenshot), repeat call → still `open:battery@0` (no reopen), `popover ""` → `closed`.
  - Hover sweep over the dock column, 8px steps: `open:traymenu0@704`, `traymenu1@736`, `traymenu2@768`, `traymenu3@800`, `open:mic@1005`, `open:kblayout@1035`, `open:network@1064`, `open:bluetooth@1094`, `open:battery@1124` — every anchor equals the icon's centre, so `currentCenter` follows layout.
  - Leaving the bar → `closed` within the 150 ms delay; hovering `network` again → `open:network@1064`. Screenshot `task6-hover-battery.png` shows the battery popover aligned to the icon.
  - Fullscreen (`hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })`, `fullscreen 2`): the bar is gone at the screen edge and no popover opens; toggle back → `fullscreen 0`, hover works again.
  - Wheel over workspaces: **not observable** — `Config.bar.scrollActions` is `{brightness:false, volume:false, workspaces:false}` on this machine, so `Bar.handleWheel` has nothing to do. `handleWheel` is untouched by this task's diff; recorded as out of scope rather than claimed as verified.
- Lint: `qmllint` cannot resolve **any** `qs.*` import in this checkout (there is no `qmldir` anywhere, so every `import qs.…` reports "Failed to import"), which is why `Wrapper.qml`'s six aliases into `PopoverBroker` report `[unresolved-alias]`. Upstream only escaped this because `PopoutState.qml` sat in the same directory. The aliases are exercised at runtime by every path above (the workspaces preview writes `workspacePreviewId`/`currentCenter` through them).
- Runner: 25 passed, 0 failed (new `popover_broker_test` suite registered after `widget_test`).
Task 6: complete (commits 17cead1..HEAD, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 7: WindowSurface

- RED: `tests/surface_window_test.sh` → 4 passed, 35 failed (files absent). GREEN: 38 passed, 0 failed after the two corrections below.
- **`Surfaces.qml` uses `Variants`, not `ScriptModel { values: … }`.** The plan assumed ScriptModel could instantiate windows; `quickshell-core.qmltypes` shows `ScriptModel` as a `QAbstractListModel` with `values`/`objectProp`/`comparisonMode` and **no delegate**, and a `Repeater` cannot parent a non-`Item` toplevel. `Variants` instantiates any object type once per model entry (the background already relies on this), so `Variants { model: Screens.screens }` → `Scope` → `Variants { model: SurfaceLayout.windowsFor(screen.name) }` → `WindowSurface { required property var modelData }`. Plan amended; test asserts `model: SurfaceLayout.windowsFor(` and that `WindowSurface` is instantiated.
- **IPC verb `show` is unusable.** `qs -c caelestia ipc call layout show window-1` → `show: The following argument was not expected: window-1` (exit 109): the Quickshell CLI owns a `show` command and consumes the argument before the IPC call. Renamed to `enable <id>` (opens) + `hide <id>` (closes). `window`, `remove`, `enable`, `hide` all verified against the running shell.
- **`LayoutSchema.attachItem` dead end (found by the gate, fixed in the schema).** After a window's widget had already been returned to the dock by another removal, `remove window-1` was refused with `[layout] refused: [{"path":"surfaces[0].regions.end[1].instance","message":"duplicate instance \"clock\""}]` — and the window could then never be removed at all (the refusal *is* the removal). Fix: `attachItem` skips an item whose **type** is already present in the destination region (the dock's copy wins; a different type still attaches). Covered by two new node assertions, watched RED (`the redundant duplicate is dropped, not added twice`) then GREEN.
- **`Hypr.isFullscreenOn(screen)`** moved out of `ContentWindow.hasFullscreen`; `ContentWindow` now binds `hasFullscreen: Hypr.isFullscreenOn(screen)`. `hasSpecialWorkspace`/`hasFullscreenOnNormalWs` stay (the layer choice still uses them).
- Runtime gate (all against the deployed shell, `popoverState`-style evidence where pixels are ambiguous):
  - `layout window clock` → `hyprctl clients` shows `caelestia-window:window-1`, `org.quickshell`, floating, `[924,525] 72×151` — horizontally and vertically centred by the new rule; screenshot shows a rounded floating clock panel.
  - Compositor close (`hl.dsp.window.close()`, the SUPER+Q dispatcher) → window gone, `layout list` shows `window-1 … DISABLED`; restart → still absent; `layout enable window-1` → exactly one `window-1` again (`count 1`).
  - `layout window power` → 64×56 window, **0** `ReferenceError`/`TypeError` in the log, and it renders (screenshot) — this is the Review Focus #4 check, because the power widget reads `host.visibilities` at creation.
  - `layout remove window-1` → frame `end` back to `tray, clock, statusIcons, power` and only `shell` left in `layout list`.
- Side effect to remember: the test churn left the dock's clock at index 0 and two clock surfaces in the persisted layout. Reset by deleting the `layout` key from `~/.config/caelestia/shell.json` (backup at `/tmp/opencode/shell.json.bak`) and restarting: the in-memory fallback re-derived the frame as `tray, clock, statusIcons, power` with no windows — i.e. the documented upgrade path, not a manual JSON edit.
- Runner: 26 passed, 0 failed (`surface_window_test` registered after `popover_broker_test`; `qml_cliprect_test`'s ClipRect site count 15 → 16 for the new window shape).
Task 7: complete (commits HEAD..HEAD, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 8: PanelSurface

- GREEN (structure): `tests/surface_panel_test.sh` → 33 passed, 0 failed (30 at first green, +1 for the `qs.components.containers` import, +1 for the refused-add guard, +1 for the edge-anchor assertion). Registered in `tests/run.sh`; runner 27 passed, 0 failed (`qml_cliprect_test`'s site count 16 → 17 for the panel shape).
- Three defects the structural test could not see, each found by restarting the deployed shell:
  1. **`StyledWindow is not a type`** — it lives in `qs.components.containers`, not `qs.components`. Caught as `Type Surfaces unavailable` → `Type PanelSurface unavailable`; the shell would not load at all.
  2. **`ReferenceError: inner is not defined`** (×2) — `implicitWidth: inner.implicitWidth` while the shape is `id: shape`. The panel still appeared (layer-shell sized it 1900×100 from the content) but logged on every resize; fixed to `shape.implicitWidth`/`implicitHeight`.
  3. **A refused add answered `ok`.** `LayoutSchema.addPanel` refuses an unknown slot by returning the layout unchanged, and `commit()` then wrote that unchanged layout back and returned `true`. `panel clock diagonal` → `ok`, no panel. Fixed in `SurfaceLayout.addPanel`: compare `next.surfaces` with the current layout first and return `false`. Guarded in both suites (`addPanel refuses an unknown slot by leaving the layout untouched`, `a refused add is reported as refused, not committed`).
- Second visual defect: **the strip floated mid-screen.** The layer surface spans the whole edge (a left panel is 72×1180), so `anchors.centerIn` put a 560-tall workspaces column in the middle of the screen. Now the strip hugs its edge: horizontal slots centre across and pin their own edge, vertical slots pin their edge and the top. Verified by screenshot (`panel-left-crop.png` before → workspaces starting ~440px down; after → strip at y=10).
- Runtime gates (deployed shell, `hyprctl layers -j` + `grim`):
  - `layout panel clock top` → `ok`; `caelestia-panel-panel-1` at `10,10 1900×165`; screenshot shows the vertical clock pill at the top centre and the window below untouched (`exclusiveZone: 0`).
  - `layout panel clock diagonal` → `refused`; layout unchanged, no layer surface.
  - `layout panel battery left` → `refused` — `battery` is a popover, not a widget id (`unknown widget type "battery"`), so the registry check works through the panel path too.
  - `layout panel workspaces left` → `ok`; `caelestia-panel-panel-2` at `10,10 72×1180`; screenshot shows the workspaces column pinned to the left edge.
  - `layout remove panel-2`, `layout remove panel-1` → both `ok`; `layout list` is back to one `shell` frame with `start: logo, workspaces`, `center: activeWindow`, `end: tray, clock, statusIcons, power`, and no `caelestia-panel-*` namespaces remain. **The test widgets were returned to the bar** (they were removed, not left in the panels).
- Note for future visual gates: the dock is **not** a layer surface (it lives inside `caelestia-drawers`) and `Config.bar.persistent` is `false` on this machine, so it only paints while hovered. An empty left edge after a restart is auto-hide, not a regression — confirm with `layout list` before reading it as a crash.
Task 8: complete (commits HEAD..HEAD, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 9: Attached panels in frame slots

- RED: `tests/frame_slot_test.sh` → 3 passed, 24 failed (files absent). GREEN: 30 passed, 0 failed after the two corrections below; runner 28 passed, 0 failed.
- **The plan's mask claim was false, and only the pointer test could show it.** `Regions` is a *pass-through* mask: the interior is excluded from input, and drawers are `Intersection.Subtract`ed so they receive it. An attached slot rendered but received no clicks — the first attempt at `panel logo top-start` clicked a browser tab instead. Fix: `Panels` keeps `slotItem(slot)` (registered by each `FrameSlot`), and `Regions.qml` declares one `S` region per frame slot, mapped with `slotItem.mapToItem(win.contentItem, 0, 0)` and subtracted like a drawer. After the fix, clicking the attached logo opened the launcher (screenshot `launcher2.png`), and clicking the dock logo did too (`dock-launcher.png`) — the dock logo the user reported was only hidden by `Config.bar.persistent: false` (auto-hide until hovered), not broken.
- **Removal could duplicate a dock widget.** `attachItem` deduped by type inside the destination region only. Two `panel logo` adds while the dock still owned the logo produced a fresh item whose home region is `end`; removing both panels left `start: [logo, workspaces]` **and** `end: [logo, tray, …]`. Fixed: `attachItem` now checks the whole frame by **instance** (a distinct `clock2` still attaches). Node assertion `removing panels does not duplicate a widget the dock still holds` (RED before the change: 2 logos). Test churn reset by deleting the `layout` key (`/tmp/opencode/shell.json.bak2`) and restarting: frame re-derived as `start: logo, workspaces / center: activeWindow / end: tray, clock, statusIcons, power`.
- Mount is inferred from the slot: `top-start` → attached, `top` → layer, so the IPC stays two-argument (`panel <type> <slot>`). `LayoutSchema.FRAME_SLOTS` is the source of truth.
- Runtime gates:
  - `panel clock top-start` → clock strip at the frame's top-left (screenshot `slot-crop.png`), layout `{kind:"panel", mount:"attached", slot:"top-start"}`.
  - `panel power bottom-end` → power at the frame's bottom-right (screenshot `slot-end-crop.png`), proving `center`/`end` alignment.
  - `panel logo top-center` + real click → launcher opens; `Esc` closes.
  - `remove panel-1` → clock back in `end`, no attached surfaces left.
- Known limits (recorded, not fixed here): a widget in an attached slot still gets the frame's popover broker, so hover popovers inside a slot anchor to the bar's hit-testing (Task 10's subject); keyboard focus follows `ContentWindow`'s `keyboardFocus`, which is `OnDemand` only for launcher/session/overview, so a `wantsFocus` widget in a slot has no keys yet.
Task 9: complete (commits HEAD..HEAD, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 10: Popovers in window and panel surfaces

- GREEN (structure): `tests/popover_surface_test.sh` → 34 passed, 0 failed. Registered in `tests/run.sh`; runner 29 passed, 0 failed (`qml_cliprect_test`'s ClipRect site count 17 → 18 for the popup background).
- **The plan's Item renderer was impossible; a mapped window cannot grow.** `ProxyFloatingWindow::trySetWidth/trySetHeight` are no-ops while the backing window is visible, and the `width`/`height` setters are deprecated no-ops, so a fit `FloatingWindow` keeps the size it mapped with. Writing `width` from `onImplicitWidthChanged` produced log churn and no growth.
- **Growing the panel instead would have broken input.** A layer surface without a mask takes input across its whole rect; a panel sized for a popover would leave a transparent band swallowing clicks along the edge while the popover is open.
- `PopoverSurface` is therefore a **`PopupWindow` (xdg_popup)** anchored to the widget strip: `anchor.item: anchorItem`, `anchor.edges`/`anchor.gravity` (row → below, column → right), `anchor.adjustment: PopupAdjustment.Flip | PopupAdjustment.Slide`, `grabFocus: true` so Wayland gives it the popup role and an outside click dismisses it.
- **The anchor property had to be `anchorItem`.** `PopupWindow` already owns `anchor` (the `PopupAnchor` positioner); a second `anchor` declaration shadowed it and every `anchor.*` write became a grouped assignment on the item, failing with `Cannot assign to non-existent property "adjustment"`.
- **Two rendering defects, both only visible at runtime:**
  1. `visible: broker.hasCurrent` alone opened the popup before the `Loader` had an item, so it mapped 0×0 and never resized. Visibility is now applied on change (`applyVisible()`) and requires `content.status === Loader.Ready`; `onClosed` feeds a compositor dismiss back into `broker.close()` because Quickshell writes the backing `visible` property directly and would break a binding.
  2. **Nothing painted.** The popout `Content` has no background — the frame's `ContentWindow` draws `popoutBg` behind `Popouts.Wrapper`. A popup is its own surface, so it now paints a `ClipRect` (`Tokens.rounding.extraLarge`, `Colours.tPalette.m3surface`) behind the content. The red-pixel probe before this change found 0 red pixels in the popup rect; after it the popup renders.
- Runtime gates (deployed shell, `grim` + `layout`/`hyprctl` evidence):
  - `layout window statusIcons` → 72×80 `caelestia-window:window-1`; `layout popoverOn window-1 battery` → `open:battery@0`, popup visible at `16,123 282×195` and the battery popover renders in the screenshot.
  - `layout panel statusIcons top` → `caelestia-panel-panel-1`; `layout popoverOn panel-1 battery` → `open:battery@0` and the popover renders below the strip.
  - `layout remove window-2`, `remove panel-1` → `layout list` back to one `shell` frame with `start: logo, workspaces / center: activeWindow / end: tray, clock, statusIcons, power`; no `caelestia-window:*` clients remain. **The test widgets were returned to the bar.**
  - `layout popover battery` with the frame owning statusIcons → `open:battery@0`, popover at the bar (Task 6 path unchanged).
  - Restart with the final files: no `ReferenceError`/`TypeError`, layout intact, frame popover still opens.
- Debug scaffolding removed: `WindowSurface`'s geometry `Timer`, all `[popover]`/`[win]` logging, and `color: "red"`. `tests/popover_surface_test.sh` now denies both log prefixes and the `onImplicitWidthChanged` workaround, so they cannot come back.
Task 10: complete (commits HEAD..HEAD, tests: bash tests/run.sh → ═══════════════════════════════════════════)
## Task 11: Live cutover and evidence

- Gate: `bash tests/run.sh` → 29 passed, 0 failed. qmllint on the changed files shows only the pre-existing `[unresolved-alias]` warnings (Bluetooth/Network/Wrapper/Panels alias `qs.*` properties; qmllint cannot resolve the `qs.*` imports here). The plan's "no `[unresolved-alias]`" cannot be met literally by this environment; no new alias was added (`currentCenter` stays an alias because the broker test asserts the forwarding form).
- Deploy: `./install.sh --update --no-install --on-conflict keep --non-interactive`; every plan-touched file is byte-identical between `shell/` and `~/.config/quickshell/caelestia/` (the loop also caught the deleted `PopoutState.qml`, which was removed from the deployed tree).
- The system plugin now carries `LayoutConfig` (the user ran `sudo ./install.sh --build`); the shell runs as plain `qs -c caelestia`, no `QML_IMPORT_PATH` needed, and `layout list` answers.
- Restart: `Configuration Loaded` present; no `Type .* unavailable`, `is not defined`, `Unable to assign`; layout is the single `shell` frame.
- **Regression found by the hover sweep: a popover could outlive the bar and snap to the top-left.** The frame's popout broker/renderer (`Panels` → `ClipWrapper` → `Wrapper`) is a sibling of the bar's `Loader`, not a child. `PopoverBroker.close()` only cleared `hasCurrent`, while `Content`'s `Popout.shouldBeActive` keys off `currentName`; so the content stayed active. A fast pointer exit during the open animation could unload the bar before the hover close timer ran; the content then painted against a destroyed anchor (`currentCenter` → 0) and appeared stuck at the top of the screen. Reproduced by moving from the wifi icon to the browser in one jump; `layout popoverState` read `closed` while the popup was still painted.
  - Fixes: `close()` clears `currentName`; the close timer calls `close()`; `Wrapper.close()` goes through the broker; `BarWrapper` closes the popover when the bar hides (`onShouldBeVisibleChanged`); `Interactions.onContainsMouseChanged(false)` closes immediately instead of arming a cancellable timer; `ClipWrapper` freezes the last live anchor centre while closing so a destroyed anchor cannot yank the popover to y=0.
  - Verified: normal hover → open/leave → closed; leave during the open animation at 0.14/0.16/0.18/0.20/0.24/0.30/0.40 s → `closed`, no dark popup in the top-left; moving into the popover keeps it open; leaving the surface closes it; the tray menu opens on hover and closes on leave; window-surface popover (`layout popoverOn window-1 battery`) still renders.
- **Regression found by the sweep, fixed on this branch: the global shortcuts (`caelestia:launcher` / `dashboard` / `sidebar`) threw `TypeError: Cannot read property 'dashboard' of null`.** `Visibilities.screens` was a `Map` keyed by the Hyprland monitor object, filled by `load()` with `Hypr.monitorFor(screen)` — which can be null during startup, so the entry could be keyed by `undefined` and never match `focusedMonitor`. The new window and panel surfaces also called `Visibilities.load(screen, this)`, replacing the frame's long-lived object with a short-lived one on every mount, which breaks every shortcut even after the keying is fixed.
  - Fix: key the map by `screen.name` (`screens.set(screen.name, …)`, `screens.get(monitor.name)`), fall back to the single loaded entry while focus is unresolved, and have `WindowSurface`/`PanelSurface` keep their `DrawerVisibilities` local instead of registering it. Only `ContentWindow` (the frame) registers.
  - Verified: dispatching all three globals opens dashboard and sidebar and closes them again on the second dispatch, with zero `TypeError` lines in the log; `tests/surface_window_test.sh` + `tests/surface_panel_test.sh` now assert that a window/panel never calls `Visibilities.load` and that the map is keyed by name.

## Task 11 sign-off

- All five steps are ticked in the plan with the evidence inline. The only deviations are documented: qmllint cannot resolve `qs.*` here (pre-existing alias warnings remain), and the wheel/fullscreen checks are not meaningful under this config (`scrollActions` all false, `bar.persistent = false`).
- Two fixes landed during the cutover: `a3e8a57b` (a popover cannot outlive its host) and `ff7565e7` (drawer visibilities keyed by screen name; surfaces no longer register globally).
- End state: `bash tests/run.sh` → 29 passed, 0 failed; `layout list` → one `shell` frame with `logo`, `workspaces`, `activeWindow`, `tray`, `clock`, `statusIcons`, `power`; shell running, log clean.

## Whole-branch review (inline)

- The dispatched reviewer hit the provider's free-usage limit, so the review was done in the coordinator session against `046c6e9c..fd33fef0`.
- Found one latent crash: `BarWrapper.cancelPendingPopout()` still forwarded to `Bar.cancelPendingPopout()`, which the broker extraction deleted. It only bit when the bar was loaded and the cursor left the drawer with a non-tray popover open; with the bar already unloaded the `?.` short-circuit hid it. Fixed by forwarding to the broker (`Wrapper.cancelPending()`), with assertions in `popover_broker_test.sh`.
- Contract gap, not fixed: `FrameSlot` does not expose `popovers`, so a widget in an attached slot has every host property except that one. No widget reads it today (hover routing is still `Bar.checkPopout`), and per-widget routing is Plan C; recorded here so the contract list in `AGENTS.md` and the code are known to differ.
- `AGENTS.md` gained a "Widget surfaces" section (kinds, file map, host contract, IPC, the five surface rules) and the Bar Rendering section now describes the layout-driven frame.
- Gate after the fixes: `bash tests/run.sh` → 29 passed, 0 failed; shell restarted with zero `TypeError`/`is not defined`/`Unable to assign` lines and `layout list` still the single `shell` frame.
