# Layout editor — drag-anywhere edit mode

**Date:** 2026-12-02
**Status:** design, awaiting approval
**Plan:** C1 of the widget-surfaces roadmap (Plan C: "editor & migration")

## Intent

Plan B made placement data: `Config.layout.surfaces` describes the dock's
regions, floating widget windows, layer panels and attached slots. The only way
to edit that data today is `shell.json` or the `layout` IPC verbs. This design
adds the visual editor the roadmap promised: a modal **edit mode** in which the
real desktop becomes the editing canvas.

The user asked for a visual drag-anywhere playground, not a settings list. That
is the intent: press a button (or `SUPER+E`), see every widget on this screen
outlined, drag a widget from a palette onto the actual bar, between two icons,
onto a panel strip, or onto empty desktop; drag an existing widget to reorder or
move it; drag it to a trash zone to remove it. The shell reflows as you drop.
Escape leaves.

## Goals

- Enter and leave edit mode from Nexus and from a `caelestia:arrange` global.
- Drop a widget from a palette into: the dock's start/center/end regions, an
  attached frame slot, a layer panel, a window surface, or empty desktop.
- Move an existing widget between any two of those targets, and reorder within
  a region.
- Create a layer panel by dropping on a screen edge, and a floating window by
  dropping on empty desktop.
- Remove a widget by dragging it to a trash zone.
- Undo and redo every edit, including drops and removals.
- Commit as you drop; no Apply button. The layout is always what you see.

## Non-goals

- Editing widget options (all `defaultOptions` are empty today).
- Editing `group` children; groups stay out of the palette until a nested
  editor exists.
- Resizing window or panel surfaces by dragging edges.
- Editing on more than the focused screen at once (other screens keep their
  layout and are simply not targets).
- Converting dashboard/sidebar/utilities/OSD/notifications into widgets (C2).
- Per-widget hover routing and the by-name popover anchor (C3).

## Anti-goals

- An editor that requires a second, mock rendering of the desktop. If the
  outlines do not track the real widgets, the feature has failed.
- An editor that can leave the layout invalid or the shell torn down. Every
  edit goes through `SurfaceLayout.commit`, which validates the whole layout.
- An editor that steals input permanently after a crash. Edit mode must be
  exited by Escape, by the global, by IPC, and by the shell losing its
  connection (state resets on load).
- A new code path per surface kind. Targets are geometry plus a descriptor;
  the drop resolver is one function.

## Constraints

- QML/Quickshell 0.3.1; no new C++ types. `Config.layout.surfaces` already
  round-trips.
- The `drawers` `ContentWindow` is a full-screen layer surface. Its layer can be
  `Overlay` (it already switches there for `showOverFullscreen`), and its `mask`
  can be the full screen (it already does that for the workspace overview).
- The dock is inside the drawers window, so its widget coordinates are already
  screen coordinates. Panels and floating windows are separate surfaces.
- `qsTr`, never `Tr.*`. Palette from `Colours.palette`.
- No `pragma ComponentBehavior: Bound` in files that load inline components.
- No `Repeater` over a JS array model; use `ScriptModel`.
- Every assertion is watched failing first. `bash tests/run.sh` must end
  `0 failed` before each commit.

## Approaches considered

1. **Edit-mode overlay over the real desktop** — chosen. A full-screen
   transparent layer hosts the outlines, palette, ghost and trash; drops hit
   real surfaces. Highest fidelity, highest risk in geometry and input capture.
2. **Hybrid** — real dragging on the dock only, a mock canvas in Nexus for
   windows and panels. Lower risk, but two mental models and no cross-surface
   drag.
3. **Canvas-only** — a mock desktop inside Nexus. Rejected: not drag-anywhere
   and needs a second rendering of every widget.

The user chose 1. The remaining design question inside 1 was where the overlay
lives.

- **A new `PanelWindow` on `WlrLayer.Overlay`.** Clean isolation, but every
  coordinate for the dock and its slots has to be mapped across windows, and the
  overlay duplicates the drawer's input/mask machinery.
- **The existing `drawers` `ContentWindow`, forced to `Overlay` with a
  full-screen mask while editing.** The dock, attached slots and all drawers are
  in the same item tree, so their rects are local; the layer/mask switches are
  already proven on this surface; there is one fewer full-screen surface. The
  editor renders as a sibling of `BarWrapper` inside `Panels`.

**Decision (mine):** use the existing drawers surface. It is the same feature
with less new surface area. The cost is that edit mode must own the window's
mask and layer while active, and must restore them on exit.

## Design

### Entry and lifecycle

`LayoutEditor.qml` (singleton) owns `active`, `screenName`, `drag`, `targets`.
Entering edit mode:

1. Closes Nexus, dashboard, sidebar, utilities, session, launcher, OSD and any
   open popover.
2. Refuses when a window on the focused workspace is fullscreen (message:
   exit fullscreen first). Editing the dock over a fullscreen app would paint
   outlines onto content it cannot show.
3. Sets `active = true`; the drawers window switches
   `WlrLayershell.layer` to `Overlay` and `mask` to `fullScreenRegion`.
4. Forces the dock visible (`BarWrapper` gains `forceVisible: LayoutEditor.active`)
   so auto-hide cannot hide the thing being edited.
5. Suspends hover popovers (`Bar.checkPopout` and `Interactions` no-op while
   active).

Leaving edit mode reverses 1–5 and clears the drag state. Escape, the
`caelestia:arrange` global, `layout edit off`, and closing the shell all leave.
The state is not persisted.

A palette card sits along the bottom edge, horizontally scrollable, showing every
registry entry whose `allowHelpers` is false. A trash circle sits bottom-right.
Region names (`start`, `center`, `end`, slot name) are drawn at the ends of each
region. Widget frames get a 1px accent outline on hover and a grab cursor.

### Geometry

`LayoutEditor` keeps a list of targets and their screen-space rects. Each
hosting surface publishes an origin and its widget rects:

- **Frame and attached slots** (inside the drawers tree): the host item's
  `mapToItem(editorRoot, …)`; origin is `(0, 0)` because the drawers window
  covers the screen.
- **Layer panels**: origin from the slot — top `(0, 0)`, bottom
  `(0, screenH - h)`, left `(0, 0)`, right `(screenW - w, 0)`. `w/h` are the
  panel's implicit size.
- **Window surfaces**: `hyprctl clients -j`, matched on
  `title == "caelestia-window:<id>"`, then `at - monitor origin`. Refreshed on
  entering edit mode, on a 250ms timer while editing, and after every commit.
  Not per-frame: the query spawns a process.

Targets are computed on demand (`refreshTargets()`), so an edit that adds a
panel immediately becomes a drop target.

### What each host publishes

`LayoutEditor` never imports the bar, panels or windows; they register
themselves, so there is no import cycle and no per-kind branch in the canvas:

- `BarWrapper` calls `LayoutEditor.registerRegionHost(screenName, region, host)`
  for its three `WidgetHost`s (`startHost`, `centerHost`, `endHost` inside
  `Bar`), and unregisters on destruction. The rects come from
  `host.frames` (live `WidgetFrame` delegates). This also means the editor must
  force the bar visible first, or the `Loader` unloads the hosts and there is
  nothing to outline.
- `FrameSlot` registers itself by slot (one widget).
- `PanelSurface` and `WindowSurface` register a `surfaceOrigin(surfaceId)`
  function returning the screen-local origin of their root.
- Panel origins are computed from the slot as described below; window origins
  from `hyprctl`.

A surface with an unknown origin (a panel on another screen, a window that is
not mapped) contributes no targets rather than guessed ones.

### Keyboard and errors

Edit mode needs keys, so `ContentWindow`'s `WlrLayershell.keyboardFocus` gains
`|| LayoutEditor.active` (it already asks for `OnDemand` for the launcher,
session and overview), and the canvas root takes active focus. Escape cancels
an in-flight drag and only exits when no drag is active; Ctrl+Z / Ctrl+Shift+Z
undo and redo.

Operator errors (a refused drop, a duplicate singleton) are shown as an inline
banner at the top of the canvas for three seconds. Toasts live in the drawers
tree too, but they are part of what edit mode is editing, and a toast can sit
under the palette.

### Palette and edge space

The palette is a **centred card, at most 60 % of the screen width**, not a
full-width strip. A full-width strip would cover the bottom edge band and make
"drop here to create a bottom panel" impossible. The trash is a circle at the
bottom-right corner, outside the card.

### Z-order for overlapping targets

Two window surfaces can overlap. Targets carry Hyprland's `focusHistoryID`
(lower is more recent); resolution prefers the lowest value among targets whose
rect contains the pointer, so the editor picks the window the user can see on
top.

### Drag model

Pointer tracking in the editor canvas, not Qt drag-and-drop: the drop targets are
rects computed from other surfaces, not items in the canvas's tree, and Qt DnD is
per-window. On press over a widget frame or a palette chip the editor enters
`drag = { source: "palette" | "widget", type, instance, surfaceId, region,
startX, startY }`; on move it draws a ghost and resolves a target; on release it
commits.

Resolution order for the pointer:

1. Trash circle → remove.
2. Inside a known widget/surface rect → insertion point in that region (nearest
   gap by centre distance, clamped to the ends), or append for a window/panel.
3. Within 48px of a screen edge → create a layer panel on that edge.
4. Otherwise → create a floating window.

Same-region drops reorder. Cross-region drops move. Palette drops create a new
instance (`nextInstanceId`); widget drops reuse the existing instance so its
position is preserved.

### Schema operations

`LayoutSchema.js` gains pure functions, node-tested:

- `moveWidget(layout, ref, target)` — `ref = {surfaceId, region, instance}`;
  `target = {surfaceId, region, index}`. Frame regions use `region`; windows and
  panels use `items`.
- `addWidgetToFrame(layout, type, region, index)`.
- `removeWidget(layout, ref)` — frame item or a surface (when its last widget
  leaves, the surface goes too, except the frame).
- `insertIndexFor(rects, pointer, orientation)` — nearest gap; pure, so the drop
  math is testable without QML.

All of them normalize and return a new layout; `SurfaceLayout.commit` validates
and writes.

### History

`SurfaceLayout` keeps `history` (JSON snapshots, 50 deep) and `historyIndex`.
`commit` pushes only when the validated layout differs from the current one;
`undo`/`redo` write the neighbouring snapshot without pushing, and clear the
redo tail on a new edit. `layout undo` / `layout redo` are IPC verbs; the editor
also binds Ctrl+Z / Ctrl+Shift+Z.

### Drops that create surfaces

`addWindow(type)` and `addPanel(type, slot, mount)` already exist and pull the
widget out of the frame if present. Dropping from the palette passes a fresh
instance; the window is centred by the existing title rule (the drop point is
not honoured — the rule centres every `caelestia-window:*`). Layer panels reuse
the slot names `top|bottom|left|right`.

### IPC

Target `layout`, additions:

- `edit on|off`
- `undo`, `redo`
- `targets` — JSON of `{surfaceId, region, kind, x, y, w, h}` for the focused
  screen
- `move <fromSurface> <fromRegion> <instance> <toSurface> <toRegion> <index>`
- `add <type> <surface> <region> <index>`
- `drop <type|instance> <x> <y>` — runs the same resolver the pointer uses.
  This is the runtime test hook: the drag gesture itself cannot be exercised
  headlessly, the resolver can. It answers `no-target` when edit mode is off,
  because targets only exist while editing.

`edit on` is idempotent and `edit off` while already off is a no-op.

### Files

| File | Change |
|---|---|
| `shell/modules/surfaces/LayoutEditor.qml` | new singleton: state, targets, drag, resolution |
| `shell/modules/surfaces/LayoutEditorCanvas.qml` | new: outlines, palette, ghost, trash, pointer handling |
| `shell/modules/surfaces/SurfaceLayout.qml` | history, new IPC verbs, `edit` forwarding |
| `shell/modules/surfaces/LayoutSchema.js` | `moveWidget`, `addWidgetToFrame`, `removeWidget`, `insertIndexFor` |
| `shell/modules/drawers/ContentWindow.qml` | layer + mask override while editing |
| `shell/modules/drawers/Panels.qml` | instantiate the canvas |
| `shell/modules/surfaces/FrameSlot.qml` | register the slot's widget rect |
| `shell/modules/surfaces/PanelSurface.qml` | register its screen-local origin |
| `shell/modules/surfaces/WindowSurface.qml` | register its surface id for `hyprctl` matching |
| `shell/modules/bar/BarWrapper.qml` | `forceVisible`, register the three region hosts, suppress popovers |
| `shell/modules/bar/Bar.qml` | `checkPopout` no-op while editing |
| `shell/modules/Shortcuts.qml` | `caelestia:arrange` |
| `shell/modules/nexus/pages/PanelsPage.qml` | "Arrange widgets" row |
| `tests/layout_edit_test.js` / `.sh` | schema + history |
| `tests/layout_editor_test.sh` | structural gates |
| `tests/run.sh` | register suites |
| `AGENTS.md` | editor section, IPC additions |

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| Window rects lag or mismatch (Hyprland is authoritative) | 250ms refresh + refresh after commit; the editor draws `caelestia-window:*` clients only, so a stale rect disappears rather than pointing at a random window |
| A drop leaves the layout invalid | every op returns a layout; `commit` validates; a refused commit is surfaced as a toast and no history entry |
| The mask/layer override is not restored | single `active` binding in `ContentWindow` (`active ? fullScreenRegion : regions`), plus a test that the non-editing mask is the old expression |
| Input trapped after an error | Escape handled on the canvas root, global toggles, `layout edit off`; `active` is session state only |
| Palette drop duplicates a singleton (`activeWindow`) | registry refuses a second enabled instance; the resolver surfaces the validation error |
| Edit mode fights Nexus (Nexus renders below the Overlay layer) | entering closes Nexus; the editor's own palette replaces it |

## Open questions (builder may settle)

- Whether trash on a frame widget should delete the item or move it to a
  "removed" list. Decision: delete, undo restores; no hidden state.
- Whether dropping onto the bar's centre region should replace `activeWindow`
  or sit beside it. Decision: insert; singleton validation refuses a second
  enabled instance, so the drop is rejected with a message rather than silently
  swapping.
- Palette scroll direction on a narrow screen. Decision: horizontal scroll with
  wheel mapped to the horizontal axis; no paging.

## Delivery

One plan, gated by a spike (Task 1): prove screen-space rects for all four
surface kinds, prove the layer/mask override captures input, and prove a
scripted drop reflows the dock. If any of those fails, stop and return to the
hybrid approach before building the canvas UI.

Spike acceptance, in order:

1. `layout edit on` switches the drawers layer to Overlay and the mask to full
   screen (readable from `hyprctl layers -j` and a screenshot), and `edit off`
   restores the old mask.
2. `layout targets` lists the dock's seven widgets with rects that match a
   screenshot of the bar (the clock's rect is inside the clock icon).
3. `layout window clock` then `layout targets` shows the window's rect matching
   `hyprctl clients -j` (title `caelestia-window:window-N`).
4. `layout drop clock <x> <y>` at a dock gap reorders the frame, `layout undo`
   restores it, and `layout list` shows the change.
5. Escape and `layout edit off` both leave, with the bar's normal hover and
   popovers working again.

