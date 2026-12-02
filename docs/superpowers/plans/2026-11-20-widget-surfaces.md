# Widget Surfaces Implementation Plan (Plan B)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Placement becomes data: a persisted layout in `Config.layout`, the dock driven by it, and window/panel/popover surfaces that can host any registered widget.

**Architecture:** `LayoutConfig` (C++) persists one global `QVariantList surfaces`. `LayoutSchema.js` is the pure schema (migration, validation, detach/attach); `SurfaceLayout.qml` is the screenless singleton that composes it with `WidgetRegistry.js` and writes `GlobalConfig.layout.surfaces`. `FrameSurface`'s dock regions replace `Config.bar.entries` in `Bar.qml`; `WindowSurface` and `PanelSurface` render `surfaces` whose kind is window/panel; `PopoverBroker` owns one-open-at-a-time state and every hosting surface draws the popover from its own anchor.

**Tech Stack:** QML (Quickshell), Qt 6 C++ config backend, node for pure-JS tests, bash for structural gates.

**Spec:** `docs/superpowers/specs/2026-11-18-widget-surfaces-design.md` (Plan B row of the Delivery roadmap)

## Global Constraints

- Edit `shell/` (source of truth), then deploy with `./install.sh --update --no-install --on-conflict keep`. Never hand-edit `~/.config/quickshell/caelestia/`.
- C++ changes need `./install.sh --build` **before** deploying QML that reads the new property; a QML-first deploy fails at load.
- No `pragma ComponentBehavior: Bound` in `Bar.qml`, `WidgetHost.qml`, `WidgetFrame.qml`, or any file that loads inline components.
- A `Repeater` never takes a JS array model: use `ScriptModel { values: ... }` (repo rule, `Bar.qml` precedent).
- Hosts never branch on widget ids. Capabilities come from registry metadata (`wantsFocus`, `ownsPopover`, `minSize`, `role`).
- `qsTr`, never `Tr.*` (no I18n module in this fork). Palette tokens from `Colours.palette`.
- **Deviation (2026-11-21, Task 5):** the placement singleton is `SurfaceLayout`, not `Layout`. Every host imports `QtQuick.Layouts`, whose attached `Layout` type wins the unqualified name, so `Layout.itemsFor(...)` threw `TypeError: ... QQuickLayoutAttached ... is not a function` and the dock rendered empty. `tests/widget_test.sh` now fails on a bare `Layout.` in `Bar.qml`, and `tests/layout_service_test.sh` fails if `modules/surfaces/Layout.qml` comes back.
- Layout is global-only (`CONFIG_GLOBAL_PROPERTY`). The `SurfaceLayout` singleton is screenless, so it reads `GlobalConfig`, never bare `Config` (`tests/qml_config_scope_test.sh` enforces this).
- Lint with `/usr/lib/qt6/bin/qmllint`; an `[unresolved-alias]` warning is a failure (it took the shell down on 2026-11-18).
- Every assertion must be watched failing before the code that makes it pass.
- Run `bash tests/run.sh` before each commit; it must end `0 failed`.

### Runtime recipes (used by several tasks)

```bash
# plugin rebuild (after any shell/plugin change)
./install.sh --build
# deploy QML + configs, keep user-edited files
./install.sh --update --no-install --on-conflict keep
# restart safely
pkill -x qs; /tmp/opencode/start-shell.sh
# IPC
qs -c caelestia ipc call layout list
# what Hyprland thinks exists
hyprctl clients -j | python3 -c 'import json,sys; print([c["title"] for c in json.load(sys.stdin)])'
hyprctl layers -j | python3 -c 'import json,sys; d=json.load(sys.stdin); print([i.get("namespace") for m in d.values() for l in (m.get("levels") or {}).values() for i in l])'
# visual evidence
grim -o eDP-1 /tmp/opencode/shots/<name>.png
```

## Scope of this plan

Ships: `LayoutConfig`, `LayoutSchema` + node tests, the `SurfaceLayout` singleton + IPC, the dock reading the layout, a horizontal host, a popover broker used by the bar, window surfaces, layer panel surfaces, attached frame-slot panels, and popovers drawn inside window/panel hosts.

Leaves for Plan C: the Nexus drag-and-drop editor, `Stack`, and converting dashboard/sidebar/utilities/OSD/notifications into widget lists. Per-widget hover routing (the `checkPopout` id branches in `Bar.qml`) also moves in Plan C, when widgets can live outside the frame; B keeps it working through the broker without changing where hover is detected.

## Review Focus

1. **First load looks identical.** `fromBarEntries` must reproduce today's three dock regions exactly (`logo,workspaces` / `activeWindow` / `tray,clock,statusIcons,power`), or the bar silently changes on upgrade. Pinned in Task 2, checked by screenshot in Task 4.
2. **The C++ round-trip.** A JS array of nested objects assigned to `Config.layout.surfaces` must come back unchanged after a restart. A lost write means the layout silently reverts. Pinned in Task 3 (write, restart, read back).
3. **A malformed layout must not blank a surface.** Unknown ids, duplicate instances, a window with no items, a stale screen name — each must be refused or skipped, and the frame must fall back to bar entries. Pinned in Task 2 (`validate`) and Task 3 (`commit` returns false and logs).
4. **A detached widget keeps its host context.** `host.screen`, `host.visibilities`, `host.fullscreen`, `host.activeWindowMaxHeight`, `host.popovers` must exist on window/panel roots too; a missing one is a TypeError at creation and the shell-down failure class. Pinned in Task 7 (structural contract) and Task 7's runtime detach of `power` (reads `visibilities`).
5. **Closing a window surface is not deleting it.** SUPER+Q must persist `enabled: false`, survive restart, and reopen with the same items, without creating a second surface. Pinned in Task 7.

---

### Task 1: `LayoutConfig` in the C++ config backend

**Files:**
- Create: `shell/plugin/src/Caelestia/Config/layoutconfig.hpp`
- Modify: `shell/plugin/src/Caelestia/Config/config.hpp`, `config.cpp`, `shell/plugin/src/Caelestia/Config/CMakeLists.txt`
- Test: `tests/layout_config_test.sh` (new), `tests/run.sh`

**Interfaces:**
- Produces: `GlobalConfig.layout.surfaces` — `QVariantList`, global-only, default `[]`. Screen readers use `GlobalConfig`, never the attached `Config` (deliberate: there is no per-monitor layout, and `tests/qml_config_scope_test.sh` forbids bare `Config.*` in `shell/services`).

- [ ] **Step 1: Write the failing structural test**

`tests/layout_config_test.sh`, asserting: `layoutconfig.hpp` exists and declares `QML_ANONYMOUS` + `CONFIG_GLOBAL_PROPERTY(QVariantList, surfaces`; `config.hpp` has `Q_MOC_INCLUDE("layoutconfig.hpp")` and `CONFIG_SUBOBJECT(LayoutConfig, layout)`; `config.cpp` has exactly two `m_layout(new LayoutConfig(this))` (both constructors) and includes `layoutconfig.hpp`; `CMakeLists.txt` lists `layoutconfig.hpp`; the property is global-only (no `CONFIG_PROPERTY(QVariantList, surfaces`). Use the `pass()`/`fail()` counters of `tests/widget_test.sh`; exit non-zero when `FAIL > 0`.

Register `test_suite "layout_config_test" "tests/layout_config_test.sh"` in `tests/run.sh` after `widget_registry_test`.

- [ ] **Step 2: Run it and watch it fail**

Run: `bash tests/layout_config_test.sh`
Expected: every assertion FAILs on the missing file/property, exit 1.

- [ ] **Step 3: Implement the config class**

`layoutconfig.hpp`: a `ConfigObject` subclass with `Q_OBJECT`, `QML_ANONYMOUS`, one `CONFIG_GLOBAL_PROPERTY(QVariantList, surfaces, {})`, and the same inline `explicit LayoutConfig(QObject* parent = nullptr) : ConfigObject(parent) {}` as `BarPopouts`. No other properties — an empty list means "no layout written yet", which is how the in-memory fallback in Task 3 detects migration.

Wire it exactly like the other subobjects: forward declaration + `Q_MOC_INCLUDE` + `CONFIG_SUBOBJECT(LayoutConfig, layout)` **after** `paths` in `config.hpp`; `#include "layoutconfig.hpp"` and `m_layout(new LayoutConfig(this))` **after** `m_paths` in both constructors in `config.cpp` (member order must match declaration order); `layoutconfig.hpp` appended to `SOURCES` in the Config `CMakeLists.txt`.

- [ ] **Step 4: Prove it builds and loads**

Run, in order: `bash tests/layout_config_test.sh` → PASS; `./install.sh --build` → succeeds and installs the plugin; `pkill -x qs; /tmp/opencode/start-shell.sh`; then `grep -c 'Failed to load library\|is not a type\|Type .* unavailable' /tmp/opencode/qs2.log` → 0, and `python3 -c 'import json;json.load(open("'"$HOME"'/.config/caelestia/shell.json"))'` → no error. The `layout` key appears in `shell.json` on the next auto-save; Task 3 writes it deliberately.

- [ ] **Step 5: Commit**

```bash
git add shell/plugin/src/Caelestia/Config tests/layout_config_test.sh tests/run.sh
git commit -m "feat(config): add global LayoutConfig.surfaces"
```

---

### Task 2: `LayoutSchema.js` — the pure layout model

**Files:**
- Create: `shell/modules/surfaces/LayoutSchema.js`
- Test: `tests/layout_schema_test.js` (new), `tests/layout_schema_test.sh` (new), `tests/run.sh`

**Interfaces (exact names; later tasks call these):**
```
emptyLayout() -> {version:1, surfaces:[]}
frameSurface(layout) -> surface|null             // kind === "frame"
surfaceById(layout, id) -> surface|null
nextInstanceId(type, siblings) -> string         // "clock", "clock-2", "clock-3"
normalizeItem(raw, siblings) -> item             // {type, instance, enabled, options, children, region}
normalizeSurface(raw, index) -> surface
normalize(layout) -> layout                      // new object; input untouched
fromBarEntries(entries, regions, knownIds) -> layout
itemsFor(layout, surfaceId, region) -> [item]
windowsFor(layout, screenName) -> [surface]      // enabled only
panelsFor(layout, screenName) -> [surface]       // kind panel, mount layer
attachedFor(layout, screenName) -> [surface]     // kind panel, mount attached
validate(layout, knownIds) -> {ok:bool, errors:[{path,message}]}
addWindow(layout, type, screen, knownIds) -> layout
addPanel(layout, type, slot, screen, mount, knownIds) -> layout
detachItem(layout, type) -> layout               // frame region -> new window surface
attachItem(layout, surfaceId) -> layout          // each item back to frame.regions[item.region]
removeSurface(layout, id) -> layout              // items return to the frame; refuses "shell"
setSurfaceEnabled(layout, id, enabled) -> layout
KINDS, MOUNTS, PANEL_SLOTS = ["top","bottom","left","right"], FRAME_SLOTS (12: edge × start|center|end)
```
`regions` is the registry's map (`{start:[...],center:[...],end:[...]}`), passed in so this file has no dependency on `WidgetRegistry.js` and stays node-testable.

- [ ] **Step 1: Write the failing node test**

Mirror `tests/widget_registry_test.js` (read the file, strip `^\.pragma library`, `vm.runInContext`). Fixture = the shipped `Config.bar.entries` default (`logo, workspaces, spacer, activeWindow, spacer, tray, clock, statusIcons, power`) and `regions` = `{start:["logo","workspaces"], center:["activeWindow"], end:["tray","clock","statusIcons","power"]}`.

Assertions (each one line, all must fail first):
- `fromBarEntries(...)` → exactly one surface, `kind === "frame"`, `id === "shell"`, `mount === "attached"`.
- Its regions map to `"logo,workspaces"`, `"activeWindow"`, `"tray,clock,statusIcons,power"`; every item carries `region`; no `spacer` survives.
- `fromBarEntries(undefined, ...)` → frame with three empty regions; unknown ids dropped.
- Migration is idempotent: `fromBarEntries(entries, ...)` twice deep-equals the first result.
- `normalize` fills `screen:"*"`, `size:{mode:"fit",width:0,height:0}`, `enabled:true`, `options:{}`, `children:[]`, `title:""`, `orientation:""`, and does not mutate its input.
- `validate` accepts the migrated layout and rejects, naming the path: duplicate surface ids; unknown `kind`; a window with `mount:"layer"`; a panel with no `slot`; a panel with an unknown slot; an unknown `item.type`; duplicate `instance`; a frame with `items` instead of `regions`.
- `detachItem(layout, "clock")` → window `window-1`, `title === "caelestia-window:window-1"`, one item `{type:"clock", region:"end"}`, clock gone from the frame's `end`; a second detach creates `window-2`.
- `attachItem(layout, "window-1")` → clock is back at the end of the frame's `end` region and `window-1` is gone.
- `removeSurface(layout, "window-1")` returns its items to the frame; `removeSurface(layout, "shell")` is a no-op.
- `setSurfaceEnabled(layout, "window-1", false)` → `windowsFor(layout, "eDP-1")` no longer lists it, the surface is still in `layout.surfaces`.
- `addWindow(layout, "clock", "eDP-1")` / `addPanel(layout, "clock", "top", "layer")` produce valid layouts (`validate(...).ok`), and `windowsFor`/`panelsFor` filter by screen name; `addPanel(..., "top-start", "attached")` lands in `attachedFor`.
- `nextInstanceId` → `clock`, `clock-2`, `clock-3`.

- [ ] **Step 2: Run it and watch it fail**

Run: `node tests/layout_schema_test.js`
Expected: `Cannot find module .../LayoutSchema.js`.

- [ ] **Step 3: Implement `LayoutSchema.js`**

Pure functions only, `.pragma library`, ES5-safe (`var`, no `let`/arrow/optional chaining — these files are also parsed by QML's JS engine). Every mutator returns a deep copy, never edits the argument. `detachItem` reads `layout.screenHint` when present and otherwise writes `screen:"*"`; the `SurfaceLayout` singleton sets that hint from the focused monitor (Task 3), so the schema stays free of QML types.

- [ ] **Step 4: Run the suite**

Run: `bash tests/layout_schema_test.sh; bash tests/run.sh`
Expected: all schema assertions pass; runner `22 passed, 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add shell/modules/surfaces/LayoutSchema.js tests/layout_schema_test.js tests/layout_schema_test.sh tests/run.sh
git commit -m "feat(layout): add pure layout schema with migration and validation"
```

---

### Task 3: `SurfaceLayout.qml` singleton, read IPC, and the write path

**Files:**
- Create: `shell/modules/surfaces/SurfaceLayout.qml`
- Test: `tests/layout_service_test.sh` (new), `tests/run.sh`

**Interfaces:**
```
SurfaceLayout.layout          -> normalized layout (persisted, else migrated from bar entries in memory)
SurfaceLayout.frame           -> the frame surface
SurfaceLayout.itemsFor(surface, region) -> [item]
SurfaceLayout.windowsFor(screen) / panelsFor(screen) / attachedFor(screen) -> [surface]
SurfaceLayout.commit(next) -> bool          // validates, then GlobalConfig.layout.surfaces = next.surfaces
SurfaceLayout.detach(type) -> bool
SurfaceLayout.attach(surfaceId) -> bool
SurfaceLayout.addWindow(type) -> bool
SurfaceLayout.addPanel(type, slot, mount) -> bool
SurfaceLayout.remove(surfaceId) -> bool
SurfaceLayout.show(surfaceId, on) -> bool
PopoverBroker registry: registerBroker(surfaceId, broker), unregisterBroker(surfaceId), popover(name, surfaceId), describeBroker(broker)  // used from Task 6 on
IpcHandler { target: "layout" } with list(), frame(), validate()
```
- Consumes: `LayoutSchema.*` (Task 2), `WidgetRegistry.REGIONS` + `registry()` + `validateItems()` (existing).

- [ ] **Step 1: Write the failing structural test**

Assert: `shell/modules/surfaces/SurfaceLayout.qml` exists with `pragma Singleton`; reads `GlobalConfig.layout.surfaces` and never bare `Config.`; builds the fallback with `LayoutSchema.fromBarEntries(GlobalConfig.bar.entries, Registry.REGIONS`; every persisted write goes through `commit(`; `commit` calls `LayoutSchema.validate(` **and** `Registry.validateItems(` per region (grep both inside the file); `IpcHandler` with `target: "layout"`; no `Repeater` with an array model.

- [ ] **Step 2: Run it and watch it fail**

Run: `bash tests/layout_service_test.sh`
Expected: FAIL — file missing.

- [ ] **Step 3: Implement the singleton**

Compose, don't duplicate: `layout` normalizes `{version:1, surfaces: storedSurfaces}` when non-empty, else `LayoutSchema.fromBarEntries(...)` — never write during read, so upgrading does not rewrite `shell.json` and `Config.bar.entries` keeps working until the first deliberate change. `commit` runs schema validation plus `Registry.validateItems` for each surface's items, logs `console.warn` with the first three errors, and returns false without touching config on failure. `detach` sets `layout.screenHint = Hypr.focusedMonitor?.name ?? "*"` before delegating. IPC `list()` prints `JSON.stringify(SurfaceLayout.layout)`.

- [ ] **Step 4: Verify the round-trip (the Review Focus #2 gate)**

Deploy, restart, then:
```bash
qs -c caelestia ipc call layout list          # -> {"version":1,"surfaces":[{"id":"shell",...}]}
qs -c caelestia ipc call layout validate      # -> {"ok":true,"errors":[]}
# write path: detach + reattach (no window surface is rendered yet, this only exercises config)
qs -c caelestia ipc call layout detach clock
python3 -c 'import json;d=json.load(open("'"$HOME"'/.config/caelestia/shell.json"));print(json.dumps(d["layout"],indent=1))'
```
Expected: `layout.surfaces` contains the frame **and** the new `window-1` with the clock item. Restart (`pkill -x qs; /tmp/opencode/start-shell.sh`), then `ipc call layout list` again → identical JSON. If the window is absent after restart, the `QVariantList` round-trip is broken: fix that before proceeding. Then `ipc call layout attach window-1` and confirm `layout.surfaces` has only the frame again.

- [ ] **Step 5: Commit**

```bash
git add shell/modules/surfaces/SurfaceLayout.qml tests/layout_service_test.sh tests/run.sh
git commit -m "feat(layout): add Layout singleton with persisted write path and read IPC"
```

---

### Task 4: The dock reads the layout

**Files:**
- Modify: `shell/modules/bar/Bar.qml` (the three `*Items` bindings), `tests/widget_test.sh`
- Test: `tests/widget_test.sh`

**Interfaces:**
- Consumes: `SurfaceLayout.itemsFor(SurfaceLayout.frame, "start"|"center"|"end")`, `SurfaceLayout.frame`.
- Produces: nothing new; the hosts and hit-testing are unchanged.

- [ ] **Step 1: Update the failing assertions**

In `tests/widget_test.sh`, replace the assertion that `Bar.qml` calls `fromBarEntries` with: `Bar.qml` binds all three regions through `SurfaceLayout.itemsFor(`; it no longer contains `Registry.fromBarEntries`; the `WidgetHost` ids still exist. Keep the existing tray/wheel assertions.

- [ ] **Step 2: Run and watch the new assertions fail**

Run: `bash tests/widget_test.sh`
Expected: FAIL on `SurfaceLayout.itemsFor` and on "no `Registry.fromBarEntries`".

- [ ] **Step 3: Switch the three bindings**

`startItems: SurfaceLayout.itemsFor(SurfaceLayout.frame, "start")` (same for center/end), add `import qs.modules.surfaces`, and drop the now-unused `WidgetRegistry.js` import (nothing else in `Bar.qml` uses it after this change). `WidgetHost` keeps calling `Registry.visibleItems` internally, so disabled entries still do not render.

- [ ] **Step 4: Prove parity**

Run: `bash tests/widget_test.sh; bash tests/run.sh` → both green. Then deploy, restart, screenshot the bar (`grim`), and confirm with your eyes against a pre-change screenshot: same order, same spacing, workspaces still scroll, tray still expands. `ipc call layout list` still shows the migrated frame, and `shell.json` has no `layout` key yet (nothing was written).

- [ ] **Step 5: Commit**

```bash
git add shell/modules/bar/Bar.qml tests/widget_test.sh
git commit -m "feat(bar): drive dock regions from the layout"
```

---

### Task 5: A horizontal widget host

**Files:**
- Create: `shell/modules/widgets/WidgetHostCore.qml`, `shell/modules/widgets/WidgetRowHost.qml`
- Modify: `shell/modules/widgets/WidgetHost.qml`, `tests/widget_test.sh`
- Test: `tests/widget_test.sh`

**Interfaces:**
- `WidgetHostCore` (QtObject): `property var repeater`, `readonly property var frames`, `hitTest(x, y) -> frame|null`, `frameFor(type) -> frame|null`.
- `WidgetRowHost` (RowLayout): same public surface as `WidgetHost` (`items`, `hostContext`, `orientation`, `frames`, `hitTest`, `frameFor`), laying frames out left-to-right.
- `WidgetHost` keeps its `ColumnLayout` root and public surface; both delegate to `WidgetHostCore`.

- [ ] **Step 1: Add failing structural assertions**

In `tests/widget_test.sh`: `WidgetHostCore.qml` exists and contains `function hitTest`; `WidgetHost.qml` and `WidgetRowHost.qml` each contain `WidgetHostCore {` and no `function hitTest` of their own; `WidgetRowHost.qml` root is `RowLayout`; both hosts use `ScriptModel`.

- [ ] **Step 2: Run and watch them fail**

Run: `bash tests/widget_test.sh` → FAIL on the missing files/duplicated logic.

- [ ] **Step 3: Extract the core and add the row host**

Move `frames`, `hitTest`, `frameFor` verbatim from `WidgetHost` into `WidgetHostCore`; each host keeps its own `Repeater` and sets `core.repeater = frameRepeater`. `WidgetHost`'s `frames`/`hitTest`/`frameFor` become one-line forwards so `Bar.qml`'s `findEntry`, `closeTray` and `frameFor` call sites keep working unchanged. `WidgetRowHost` mirrors `WidgetHost` with `RowLayout` and `spacing: Tokens.spacing.medium`.

- [ ] **Step 4: Prove the dock is untouched**

Run: `bash tests/widget_test.sh; bash tests/run.sh` → green; deploy, restart, screenshot → bar identical (the vertical path is the only live one). `qmllint` the three files and confirm no `unresolved-alias`.

- [ ] **Step 5: Commit**

```bash
git add shell/modules/widgets tests/widget_test.sh
git commit -m "feat(widgets): share host hit-testing and add a horizontal host"
```

---

### Task 6: `PopoverBroker` — one popover, one owner

**Files:**
- Create: `shell/modules/surfaces/PopoverBroker.qml`
- Delete: `shell/modules/bar/popouts/PopoutState.qml`
- Modify: `shell/modules/bar/popouts/Wrapper.qml`, `Content.qml`, `ClipWrapper.qml`, `shell/modules/bar/Bar.qml`, `shell/modules/drawers/Panels.qml`, `shell/modules/surfaces/SurfaceLayout.qml` (broker registry)
- Test: `tests/popover_broker_test.sh` (new), `tests/run.sh`

**Interfaces:**
```
PopoverBroker (QtObject):
  currentName: string, hasCurrent: bool
  anchorItem: Item, currentCenter: real     // derived from anchorItem for the frame renderer
  hoverDelay: int (150), detachedMode: string
  signal detachRequested(mode)
  request(name, anchorItem): void           // debounced; ignores a repeat of the pending name
  commitPending() / cancelPending() / closeSoon() / cancelClose() / close() / detach(mode)
```
- Consumes: `Wrapper.qml`'s rendering (the `Content.qml` popout names are unchanged).
- Produces: `Bar.popovers` (still an object with `currentName`, `hasCurrent`, `currentCenter`, `closeSoon`, `cancelClose`, `detach`, `hoverDelay`) so `ActiveWindow.qml` and every popout component keep compiling unchanged; `SurfaceLayout.registerBroker(surfaceId, broker)` + `SurfaceLayout.popover(name, surfaceId)` for IPC (`""` as the name closes).

**IPC arity.** Quickshell's `IpcHandler` rejects optional parameters (`surfaceId = ""` → `Type annotations are not supported (yet)` at load, and the function then answers `Function not found`), so the verbs are fixed-arity: `popover <name>` (the focused screen's frame), `popoverOn <surfaceId> <name>` (one surface), `popover ""` (close), plus `popoverState` / `popoverStateOn <surfaceId>` which answer `closed` or `open:<name>@<center>`. The state verb exists because a popover has no layer surface of its own: `hyprctl layers -j` does not change when one opens, and pixel diffs over a playing video say nothing.

- [ ] **Step 1: Write the failing structural test**

Assert: `PopoverBroker.qml` exists with `function request(`, `function commitPending(`, `function closeSoon(`, `property int hoverDelay: 150`; `PopoutState.qml` is **gone**; `Wrapper.qml` contains a `PopoverBroker` and no `PopoutState`; `Bar.qml` has no `popoutOpenTimer` (the timer moved); `Content.qml`'s required property type is `PopoverBroker` and it imports `qs.modules.surfaces`; `SurfaceLayout.qml` has `registerBroker(`, `function popover(`, `popoverOn(`, `popoverState(`; **`Bar.qml` declares `popovers` from `popouts.popovers`** (an unqualified identifier only resolves inside its own file, so `popovers.request(...)` without a declaration is a `ReferenceError` on every hover — this assertion watches that fail, then pass).

- [ ] **Step 2: Run and watch it fail**

Run: `bash tests/popover_broker_test.sh` → FAIL.

- [ ] **Step 3: Extract the broker**

Move `PopoutState`'s fields, close timer, `closeSoon`/`cancelClose`, and `Bar.qml`'s `pendingPopoutName`/`pendingPopoutCenter`/`popoutOpenTimer`/`requestPopout`/`cancelPendingPopout`/`commitPendingPopout` into `PopoverBroker`. `request(name, anchorItem)` stores the **item** (not a center function); `currentCenter` becomes a read-only binding of `anchorItem.mapToItem(barRoot, 0, anchorItem.implicitHeight/2).y`, which `ClipWrapper` already consumes — so the popout follows layout changes instead of freezing at open. `Bar.qml` passes the icon / tray item / window item it already computes; delete its timer and function bodies in favour of `popovers.request(...)`. `Wrapper.qml` holds `readonly property alias popovers: broker` and keeps every existing alias, so `Panels`/`Content`/`ActiveWindow` are unchanged. `Bar.popovers` remains the broker instance, so `ActiveWindow.qml:53-65` keeps working.

- [ ] **Step 4: Prove the frame path is unchanged**

Run: `bash tests/popover_broker_test.sh; bash tests/run.sh` → green. Deploy, restart, then `qs -c caelestia ipc call layout popover battery` → the battery popover opens next to the bar and `grim` shows it; `qs -c caelestia ipc call layout popoverState` → `open:battery@<y>`; the same open call again is a no-op; `ipc call layout popover ""` closes it (`popoverState` → `closed`). Then repeat the Phase A mouse checks with real pointer motion, reading `popoverState` after each move: hover the status icons (`open:network@…`, `open:battery@…`), hover the tray (`open:traymenu0@…` …), move away (`closed`), fullscreen hide (`hl.dsp.window.fullscreen`, bar gone, no popover). Wheel over workspaces is unobservable when `bar.scrollActions.*` are all `false`, as they are on this machine — `Bar.handleWheel` is untouched by the extraction; either enable one action for the run or record it as out of scope. These must behave exactly as before — this is the gate for the extraction.

- [ ] **Step 5: Commit**

```bash
git add shell/modules/surfaces/PopoverBroker.qml shell/modules/bar/popouts shell/modules/bar/Bar.qml shell/modules/drawers/Panels.qml shell/modules/surfaces/SurfaceLayout.qml tests/popover_broker_test.sh tests/run.sh
git commit -m "feat(popovers): extract the popover broker from the bar"
```

---

### Task 7: `WindowSurface` — a widget in a real toplevel

**Files:**
- Create: `shell/modules/surfaces/WindowSurface.qml`, `shell/modules/surfaces/Surfaces.qml`
- Modify: `shell/shell.qml`, `shell/services/Hypr.qml` (+ `drawers/ContentWindow.qml` reuse), `shell/modules/surfaces/SurfaceLayout.qml` (IPC verbs), `hyprland/.config/hypr/hyprland/rules.lua`
- Test: `tests/surface_window_test.sh` (new), `tests/run.sh`

**Interfaces:**
- `WindowSurface` (FloatingWindow): `required property var surface`, `required property ShellScreen screen`; the root itself is the host context, exposing `screen`, `visibilities`, `fullscreen`, `activeWindowMaxHeight`, `popovers` (a `PopoverBroker`).
- `Surfaces.qml`: `Variants { model: Screens.screens }` → one `WindowSurface` per `SurfaceLayout.windowsFor(screen)`, items in a `WidgetRowHost` (horizontal default, `surface.orientation` overrides).
- `Hypr.isFullscreenOn(screen) -> bool`: the special-workspace-aware expression currently inlined in `ContentWindow.hasFullscreen`.
- Produces: IPC `layout window <type>`, `layout remove <id>`, `layout enable <id>`, `layout hide <id>` (fixed arity — `show` is a Quickshell CLI command and swallows the argument).

- [ ] **Step 1: Write the failing structural test**

Assert: `WindowSurface.qml` uses `FloatingWindow`, sets `title: "caelestia-window:" + surface.id`, binds `visible: surface.enabled !== false`, and syncs `onVisibleChanged` back through `SurfaceLayout.show(`; it exposes all five host-contract properties (`screen`, `visibilities`, `fullscreen`, `activeWindowMaxHeight`, `popovers`); `Surfaces.qml` uses `Variants { model: SurfaceLayout.windowsFor(` (a window is not an `Item`, so `Repeater` cannot parent it, and `ScriptModel` is a plain list model with no delegate — `Variants` is the instantiator that takes any object type); `shell.qml` contains `Surfaces {}`; `rules.lua` has a rule matching `^(caelestia-window:.+)$` with both `float = true` and `center = true`; `SurfaceLayout.qml` has `function addWindow(` and an IPC `window` case; `Hypr.qml` has `function isFullscreenOn(` and `ContentWindow.qml` calls it (no second copy of the expression).

- [ ] **Step 2: Run and watch it fail**

Run: `bash tests/surface_window_test.sh` → FAIL — files absent.

- [ ] **Step 3: Implement the surface**

Add `Hypr.isFullscreenOn(screen)` by moving `ContentWindow.hasFullscreen`'s body into the service, then make `ContentWindow` bind to it (behaviour identical). Root of `WindowSurface` is the `FloatingWindow` so it can be handed to widgets as `host`: `visibilities` from the `DrawerVisibilities` attached object (`qs.components`), `fullscreen: Hypr.isFullscreenOn(screen)`, `activeWindowMaxHeight: Math.max(0, height * 0.5)`, `popovers: broker` where `broker` is a `PopoverBroker` registered with `SurfaceLayout.registerBroker(surface.id, broker)` on completion and unregistered on destruction (rendering arrives in Task 10). Content is a `ClipRect` + `WidgetRowHost { items: SurfaceLayout.itemsFor(surface, ""); hostContext: win; orientation: surface.orientation ?? "horizontal" }`, `implicitWidth/implicitHeight` from the host plus `Tokens.padding.large`, `color: "transparent"`, `surfaceFormat.opaque: false`. Focus only when the registry says so: `SurfaceLayout.itemsFor(surface, "").some(i => WidgetCatalog.meta(i.type)?.wantsFocus)` → `requestActivate()` in `Component.onCompleted`. `onVisibleChanged` false calls `SurfaceLayout.show(surface.id, false)`, which persists `enabled: false` (Review Focus #5).

`addWindow(type)` in `SurfaceLayout.qml`: `commit(LayoutSchema.addWindow(layout, type, Hypr.focusedMonitor?.name ?? "*", knownIds))`.

`LayoutSchema.attachItem` skips an item whose **type** already exists in the destination region. Two surfaces can hold the same widget type (detached twice, or the dock refilled while a window stayed open); inserting both trips `duplicate instance "clock"` on the next commit, so the window that owns the copy can never be removed — a dead end until the Nexus editor exists. The dock's copy wins and the redundant one is dropped; a *different* type still attaches normally.

Hyprland rule, two lines matching the file's one-property-per-line style.

- [ ] **Step 4: Verify end to end**

```bash
./install.sh --update --no-install --on-conflict keep
qs -c caelestia ipc call layout window clock
hyprctl clients -j | python3 -c 'import json,sys;print([c["title"] for c in json.load(sys.stdin)])'
```
Expected: `caelestia-window:window-1` in the list; `grim` shows a rounded floating clock, centered. Close it with SUPER+Q → window gone, `ipc call layout list` shows `"enabled": false`; restart the shell → it stays closed; `ipc call layout enable window-1` → the same clock reappears and there is still exactly one `window-1`. `ipc call layout window power` → same, and this one reads `host.visibilities` at creation, so a missing host property would fail visibly (Review Focus #4). Then `ipc call layout remove window-1` → the clock is back in the frame's `end` region.

- [ ] **Step 5: Commit**

```bash
git add shell/modules/surfaces shell/shell.qml shell/services/Hypr.qml shell/modules/drawers/ContentWindow.qml hyprland tests/surface_window_test.sh tests/run.sh
git commit -m "feat(surfaces): render window surfaces from the layout"
```

---

### Task 8: `PanelSurface` — a layer-shell panel

**Files:**
- Create: `shell/modules/surfaces/PanelSurface.qml`
- Modify: `shell/modules/surfaces/Surfaces.qml`, `shell/modules/surfaces/SurfaceLayout.qml` (IPC `panel`)
- Test: `tests/surface_panel_test.sh` (new), `tests/run.sh`

**Interfaces:**
- `PanelSurface` (extends `StyledWindow`, which is a `PanelWindow` with `WlrLayershell.namespace: "caelestia-" + name`): `required property var surface`, `required property ShellScreen screen`; `name: "panel-" + surface.id`; slot ∈ `top|bottom|left|right` → anchors (top/bottom stretch width; left/right stretch height); `implicitWidth`/`implicitHeight` from a `WidgetRowHost` (horizontal slots) or `WidgetHost` (vertical slots) plus padding; `WlrLayershell.exclusiveZone: 0`; `keyboardFocus: wantsFocus ? OnDemand : None`; same host-contract properties as `WindowSurface`.
- Produces: IPC `layout panel <type> <slot>` (layer) — positional, like every other verb, because `IpcHandler` rejects optional parameters and the CLI consumes `--flags`; attached slots are Task 9.

**Amendments from implementation:**
- `StyledWindow` lives in `qs.components.containers`, not `qs.components` — without that import the shell fails to load (`StyledWindow is not a type`).
- `Surfaces.qml` uses `Variants { model: SurfaceLayout.panelsFor(screen.name) }`, not `ScriptModel` (same reason as Task 7: a panel window is not an `Item` and `ScriptModel` has no delegate).
- The strip **hugs its edge**: the layer surface spans the whole edge, so `anchors.centerIn` floated a 72×560 workspaces strip in the middle of a 1180-tall left surface. Top/bottom strips centre horizontally and pin their own edge; left/right strips pin their edge and the top.
- `LayoutSchema.addPanel` refuses a bad slot by returning the layout unchanged, which `commit()` would happily write back and report `ok`. `SurfaceLayout.addPanel` compares the result against the current layout first and returns `false`, so `panel clock diagonal` answers `refused`.

- [ ] **Step 1: Write the failing structural test**

Assert: `PanelSurface.qml` roots on `StyledWindow` (a `PanelWindow`), sets `name: "panel-" + surface.id`, `WlrLayershell.exclusiveZone: 0`, uses both host orientations, `OnDemand` focus gated on `wantsFocus`, and all five host-contract properties; `Surfaces.qml` adds a `Variants` over `SurfaceLayout.panelsFor(`; `SurfaceLayout.qml` has `function addPanel(` and an IPC `panel` verb that refuses a slot outside `LayoutSchema.PANEL_SLOTS`.

- [ ] **Step 2: Run and watch it fail**

Run: `bash tests/surface_panel_test.sh` → FAIL.

- [ ] **Step 3: Implement**

One `StyledWindow` per layer surface per screen. Slot → anchors: `top`/`bottom` pin `anchors.top`/`bottom` on the **content strip** and centre it across the surface; `left`/`right` pin `anchors.left`/`right` and the top. The surface itself stretches along the edge (`left`+`right` for horizontal slots, `top`+`bottom` for vertical). Vertical slots use `WidgetHost`, horizontal slots `WidgetRowHost`. Broker registered exactly as in `WindowSurface`.

- [ ] **Step 4: Verify end to end**

```bash
qs -c caelestia ipc call layout panel clock top
hyprctl layers -j | python3 -c 'import json,sys; d=json.load(sys.stdin); print([i.get("namespace") for m in d.values() for l in (m.get("levels") or {}).values() for i in l])'
```
Expected: `caelestia-panel-panel-1` appears; `grim` shows the clock in a strip at the top, centred, with no reserved space (the window below is unaffected). `ipc call layout panel clock diagonal` → refused, layout unchanged. `ipc call layout remove panel-1` → the clock is back in the frame's `end`.

- [ ] **Step 5: Commit**

```bash
git add shell/modules/surfaces tests/surface_panel_test.sh tests/run.sh
git commit -m "feat(surfaces): render layer panel surfaces from the layout"
```

---

### Task 9: Attached panels in frame slots

**Files:**
- Create: `shell/modules/surfaces/FrameSlot.qml`
- Modify: `shell/modules/drawers/Panels.qml`, `shell/modules/surfaces/SurfaceLayout.qml` (accept `--mount attached` + `--slot <frame slot>`)
- Test: `tests/frame_slot_test.sh` (new), `tests/run.sh`

**Interfaces:**
- `FrameSlot` (Item): `required property var surface`; positions itself inside `Panels`'s already-inset area from the 12 `LayoutSchema.FRAME_SLOTS` names (`edge = slot.split("-")[0]`, `align = slot.split("-")[1]`), and hosts the surface's items in a `WidgetRowHost` (fallback `WidgetHost` for `left-*`/`right-*`).
- Produces: `SurfaceLayout.addPanel(type, slot, mount)` where `mount: "attached"` uses a frame slot instead of a layer edge. The IPC keeps two positional arguments: the **slot decides the mount** (`top-start` is attached, `top` is a layer edge), because the two name sets are disjoint and `IpcHandler` cannot take an optional third argument.

**Amendments from implementation:**
- `Panels.qml` gained `required property bool fullscreen` (passed from `ContentWindow`) and a `slotItem(slot)` registry, filled by each `FrameSlot` on completion, so the frame mask can find the slot rectangles.
- **The plan's mask claim was wrong.** It said "the frame mask already covers the interior, so a slot inside it receives clicks". `Regions` is a *pass-through* mask: the interior is excluded from input (that is why clicks reach the windows below), and drawers/panels are `Intersection.Subtract`ed so they *do* receive input. An attached slot therefore rendered but swallowed nothing — the first click test switched a browser tab. Fixed by adding one `S` region per frame slot to `Regions.qml`, mapped with `slotItem.mapToItem(win.contentItem, 0, 0)` and `Intersection.Subtract`ed like a drawer.
- **Removal could duplicate a dock widget.** `attachItem` deduped by type only inside the destination region. Adding a logo panel while the dock still owned the logo creates a fresh item whose home region is `end`; removing both panels then left one logo in `start` and one in `end`. `attachItem` now checks the **whole frame by instance** (a distinct instance such as `clock2` still attaches), with a node assertion for the cross-region case.

- [ ] **Step 1: Write the failing structural test**

Assert: `FrameSlot.qml` exists and computes `x`/`y` from `slot` (grep `slot.split("-")`); `Panels.qml` contains a `ScriptModel` over `SurfaceLayout.attachedFor(root.screen)` and a `FrameSlot`; a slot outside `FRAME_SLOTS` is rejected by `SurfaceLayout.addPanel`; `FrameSlot.qml` contains no `PanelWindow`; `Regions.qml` cuts all twelve slots out of the mask.

- [ ] **Step 2: Run and watch it fail**

Run: `bash tests/frame_slot_test.sh` → FAIL.

- [ ] **Step 3: Implement**

`FrameSlot` sets `x`/`y` from edge+align against `parent.width/height` and sizes to its host's `implicitWidth/implicitHeight`. `Panels.qml` gets one `Repeater` (ScriptModel) of `FrameSlot`s, placed before the existing panels so it sits under them in z-order, and registers each slot by name. `Regions.qml` subtracts every registered slot rectangle from the mask, or the widget is decoration only. No `Regions.qml` change was expected by the plan, but the click test proved one is required.

- [ ] **Step 4: Verify end to end**

```bash
qs -c caelestia ipc call layout panel clock top-start
grim -o eDP-1 /tmp/opencode/shots/slot.png
```
Expected: clock at the top-left inside the frame border, clear of the bar; layout JSON has `{kind:"panel", mount:"attached", slot:"top-start"}`; a click on an attached widget opens its action (verified with `logo` → launcher); `ipc call layout remove panel-1` removes it and restores the clock to the dock.

- [ ] **Step 5: Commit**

```bash
git add shell/modules/surfaces shell/modules/drawers/Panels.qml tests/frame_slot_test.sh tests/run.sh
git commit -m "feat(surfaces): mount attached panels in frame slots"
```

---

### Task 10: Popovers in window and panel surfaces

**Files:**
- Create: `shell/modules/surfaces/PopoverSurface.qml`
- Modify: `shell/modules/surfaces/WindowSurface.qml`, `PanelSurface.qml`, `Surfaces.qml`, `SurfaceLayout.qml` (route `popover` by surface id)
- Test: `tests/popover_surface_test.sh` (new), `tests/run.sh`

**Interfaces:**
- `PopoverSurface` (PopupWindow): `required property PopoverBroker broker`, `required property Item anchorItem`, `property bool horizontal`; draws the same popout content as the frame (`Content { popouts: broker }`) in a popup window anchored to `anchorItem` (below it for a row, beside it for a column), with the compositor flipping/sliding it when it would not fit.
- `WindowSurface`/`PanelSurface` each own one `PopoverBroker`, already registered with `Layout` (Task 7), and expose it as `popovers`; they render `PopoverSurface` when `broker.hasCurrent`.
- `SurfaceLayout.popover(name, surfaceId)`: empty `surfaceId` → the frame's broker; otherwise the registered broker for that surface; empty `name` closes.

**Amendments from implementation:**
- **A mapped `FloatingWindow` cannot grow.** Quickshell's `ProxyFloatingWindow::trySetWidth/trySetHeight` are no-ops while the backing window is visible ("Setting geometry while the window is visible makes the content item shrink but not the window, which is awful so we disable it for floating windows"). A fit window keeps the size it mapped with, so the planned "the window grows while a popover is open" is impossible. Writing `width`/`height` from an implicit-size handler is deprecated and equally ignored.
- **Growing a layer panel instead is not an option either.** A layer surface without a mask receives input across its whole rect, so a panel sized for a popover would leave a transparent band that swallows clicks along the edge while the popover is open.
- **`PopoverSurface` is therefore a `PopupWindow` (xdg_popup).** It is a surface of its own: it can extend past the host, its transparent padding costs no input, and the compositor positions it. It is anchored with `anchor.item`, `anchor.edges`/`anchor.gravity` (row → below, column → right) and `anchor.adjustment: PopupAdjustment.Flip | PopupAdjustment.Slide`.
- **The anchor property is `anchorItem`, not `anchor`.** `PopupWindow` already owns `anchor` (the `PopupAnchor` positioner); declaring a second `anchor` shadows it and every `anchor.*` write becomes a grouped assignment on the item, failing with `Cannot assign to non-existent property "adjustment"`.
- **A compositor dismiss must feed back into the broker.** `onClosed` calls `broker.close()`, and `visible` is applied on change rather than bound: Quickshell writes the backing property directly when the popup is dismissed, which breaks a binding, and the next open would then be a no-op.
- The hosts no longer grow: `implicitWidth`/`implicitHeight` are the widget strip plus padding, and the old `onImplicitWidthChanged` workaround and its debug logging are gone.

- [ ] **Step 1: Write the failing structural test**

Assert: `PopoverSurface.qml` roots on `PopupWindow`, anchors with `anchor.item`, and uses `Content {`; `WindowSurface.qml` and `PanelSurface.qml` each contain a `PopoverSurface` with `anchorItem:`/`horizontal:` and do **not** resize for `popover.open`; `SurfaceLayout.qml` has a broker map, `unregisterBroker(`, and `popover(` routing by surface id; no host branches on a widget id to decide popover ownership.

- [ ] **Step 2: Run and watch it fail**

Run: `bash tests/popover_surface_test.sh` → FAIL.

- [ ] **Step 3: Implement**

`PopoverSurface` anchors to the widget strip, applies `visible` when the broker opens and the content is ready, and closes the broker when the compositor dismisses it.

- [ ] **Step 4: Verify a popover outside the frame**

```bash
qs -c caelestia ipc call layout window statusIcons
qs -c caelestia ipc call layout popoverOn window-1 battery
qs -c caelestia ipc call layout popoverStateOn window-1   # open:battery@…
grim -o eDP-1 /tmp/opencode/shots/win-popover.png
```
Expected: a floating status-icon strip plus a battery popover **anchored to** that window (a popup surface, not drawn at the bar). `ipc call layout remove window-1` restores them. Then `ipc call layout popover battery` with the frame owning statusIcons again → the popover appears at the bar, as in Task 6.

- [ ] **Step 5: Commit**

```bash
git add shell/modules/surfaces tests/popover_surface_test.sh tests/run.sh
git commit -m "feat(popovers): anchor popovers to window and panel surfaces"
```

---

### Task 11: Live cutover and evidence

**Files:** none new; fixes only if a step fails.

- [x] **Step 1: Full gate** — `bash tests/run.sh` ends `29 passed, 0 failed`; qmllint on every changed file shows only the pre-existing `[unresolved-alias]` warnings for `qs.*` properties, which qmllint cannot resolve in this environment. No new alias was introduced.

- [x] **Step 2: Build and deploy in the right order** — the system plugin was rebuilt by the user (`sudo ./install.sh --build`), so `LayoutConfig` is in `/usr/lib/qt6/qml/Caelestia` and the shell runs as plain `qs -c caelestia`; `./install.sh --update --no-install --on-conflict keep --non-interactive` then deployed the QML. Every plan-touched file is byte-identical between `shell/` and `~/.config/quickshell/caelestia/` (`diff -q` loop; the deleted `PopoutState.qml` is gone from the deployed tree too).

- [x] **Step 3: Restart and read the log** — `Configuration Loaded` present once; no `Type .* unavailable`, no `is not defined`, no `Unable to assign`; `layout list` answers with the single `shell` frame.

- [x] **Step 4: Regression sweep** — bar renders as in Phase A with hover reveal; wifi/network, mic/audio, bluetooth and battery popouts open and close; the tray menu (`traymenu0`) opens on hover and closes on leave; moving into a popout keeps it open; a fast pointer exit during the open animation (0.14–0.40 s) no longer leaves a popup stuck at the top; the fullscreen-overview wheel actions are inert because `scrollActions.workspaces/volume/brightness` are all `false`; `Config.bar.persistent = false` makes the fullscreen hide indistinguishable from auto-hide. Launcher, dashboard and sidebar open and close through their `caelestia:*` globals.
  - The sweep found one regression and one pre-existing defect: the global shortcuts threw `TypeError … of null` because `Visibilities` was keyed by a transient monitor object and the new window/panel surfaces replaced the frame's entry in it. Fixed on this branch (`ff7565e7`, keyed by screen name, surfaces keep their object local).

- [x] **Step 5: Restore** — every test surface removed; `layout list` contains only the `shell` frame with the original `start`/`center`/`end` widgets; the shell is left running.

---

## Self-Review

- **Spec coverage:** `LayoutConfig` (T1) · migration `fromBarEntries` (T2–T4) · `WidgetHost` horizontal (T5) · popover broker with `request(name, anchorItem)` (T6) · window surface + title rule (T7) · layer panel (T8) · frame slots / attached panels (T9) · hosting surface draws its popover (T10) · IPC (T3, T6–T10) · `fit` default and `fixed` override (T2 schema) · capabilities from metadata, never ids (T5, T7, T8, T10 assertions). C's items (Nexus editor, `Stack`, panel conversions) are explicitly out.
- **Type consistency:** `PopoverBroker` is the type used by `Wrapper`, `Content`, `WindowSurface`, `PanelSurface` and `PopoverSurface`; `SurfaceLayout.itemsFor(surface, region)` is the only item accessor; `SurfaceLayout.show(id, on)` is both the close-persistence and the IPC verb; `registerBroker` is introduced in T6, `unregisterBroker` in T10.
- **Known gaps, documented:** per-widget hover routing (`checkPopout`'s id branches) stays in `Bar.qml` until Plan C; `activeWindow`/`tray` remain bar-shaped widgets and may look wrong in a window until C; a surface whose `screen` name no longer exists is simply not rendered.
