const fs = require("fs");
const vm = require("vm");

function assert(cond, msg) {
  if (!cond) throw new Error("FAIL: " + msg);
  console.log("  ok " + msg);
}
function eq(a, b, msg) {
  assert(JSON.stringify(a) === JSON.stringify(b), msg);
}

const ctx = { console };
vm.createContext(ctx);
vm.runInContext(
  fs.readFileSync(__dirname + "/../shell/modules/surfaces/LayoutSchema.js", "utf8").replace(/^\.pragma library\s*$/m, ""),
  ctx,
);
const L = ctx;

const ids = ["logo", "workspaces", "activeWindow", "tray", "clock", "statusIcons", "power", "spacer", "separator", "group"];
const regions = { start: ["logo", "workspaces"], center: ["activeWindow"], end: ["tray", "clock", "statusIcons", "power"] };
const entries = [
  { id: "logo", enabled: true }, { id: "workspaces", enabled: true },
  { id: "spacer", enabled: true }, { id: "activeWindow", enabled: true },
  { id: "spacer", enabled: true }, { id: "tray", enabled: true },
  { id: "clock", enabled: true }, { id: "statusIcons", enabled: true },
  { id: "power", enabled: true },
];
const types = list => list.map(i => i.type).join(",");

// ── Migration ────────────────────────────────────────────────────────────────
const migrated = L.fromBarEntries(entries, regions, ids);
assert(migrated.surfaces.length === 1, "migration produces exactly one surface");
const frame = migrated.surfaces[0];
assert(frame.kind === "frame", "the migrated surface is a frame");
assert(frame.id === "shell", "the frame id is shell");
assert(frame.mount === "attached", "the frame is attached");
assert(types(frame.regions.start) === "logo,workspaces", "start keeps logo+workspaces");
assert(types(frame.regions.center) === "activeWindow", "center keeps activeWindow");
assert(types(frame.regions.end) === "tray,clock,statusIcons,power", "end keeps four widgets in order");
assert(frame.regions.end.every(i => i.region === "end"), "migrated items carry their region");
assert(types(frame.regions.end) .indexOf("spacer") === -1, "no spacer survives migration");

const emptyMigrated = L.fromBarEntries(undefined, regions, ids).surfaces[0];
assert(emptyMigrated.regions.start.length === 0 && emptyMigrated.regions.end.length === 0, "missing entries -> empty regions");
assert(types(L.fromBarEntries([{ id: "nope" }, { id: "clock" }], regions, ids).surfaces[0].regions.end) === "clock", "unknown ids are dropped");
eq(L.fromBarEntries(entries, regions, ids), migrated, "migration is idempotent");

// ── Normalization ────────────────────────────────────────────────────────────
const raw = { surfaces: [{ id: "w", kind: "window", items: [{ type: "clock" }] }] };
const snapshot = JSON.stringify(raw);
const normalized = L.normalize(raw);
const nw = normalized.surfaces[0];
assert(nw.screen === "*", "normalize fills screen");
eq(nw.size, { mode: "fit", width: 0, height: 0 }, "normalize fills size with fit");
assert(nw.enabled === true, "normalize fills enabled");
assert(nw.title === "", "normalize fills title");
assert(nw.orientation === "", "normalize fills orientation");
eq(nw.items[0].options, {}, "normalize fills options");
eq(nw.items[0].children, [], "normalize fills children");
assert(JSON.stringify(raw) === snapshot, "normalize does not mutate its input");

// ── Validation ───────────────────────────────────────────────────────────────
assert(L.validate(migrated, ids).ok === true, "the migrated layout is valid");
const errs = layout => L.validate(layout, ids).errors.map(e => e.path + ": " + e.message).join("\n");
const dupId = L.normalize(migrated);
dupId.surfaces.push(JSON.parse(JSON.stringify(frame)));
assert(/surfaces\[1\]\.id/.test(errs(dupId)), "duplicate surface id is reported with its path");
assert(/kind/i.test(errs({ surfaces: [{ ...frame, kind: "tile" }] })), "unknown kind is rejected");
assert(/mount/i.test(errs({ surfaces: [{ ...frame, kind: "window", mount: "layer", items: [{ type: "clock" }] }] })), "window with a layer mount is rejected");
assert(/slot/i.test(errs({ surfaces: [{ ...frame, kind: "panel", mount: "layer", slot: "", items: [{ type: "clock" }] }] })), "panel without a slot is rejected");
assert(/slot/i.test(errs({ surfaces: [{ ...frame, kind: "panel", mount: "layer", slot: "diagonal", items: [{ type: "clock" }] }] })), "panel with an unknown slot is rejected");
assert(/nope/.test(errs({ surfaces: [{ ...frame, kind: "window", mount: "toplevel", items: [{ type: "nope" }] }] })), "unknown widget type is rejected");
assert(/instance/i.test(errs({ surfaces: [{ ...frame, kind: "window", mount: "toplevel", items: [{ type: "clock" }, { type: "clock", instance: "clock" }] }] })), "duplicate instance is rejected");
assert(/regions/i.test(errs({ surfaces: [{ ...frame, items: [{ type: "clock" }] }] })), "a frame with items instead of regions is rejected");

// ── Detach / attach ──────────────────────────────────────────────────────────
const withHint = { ...migrated, screenHint: "eDP-1" };
const d1 = L.detachItem(withHint, "clock");
const w1 = L.surfaceById(d1, "window-1");
assert(w1 && w1.kind === "window", "detach creates a window surface");
assert(w1.title === "caelestia-window:window-1", "the window title is derived from its id");
assert(w1.screen === "eDP-1", "the detached window lands on the hinted screen");
eq(w1.items.map(i => [i.type, i.region]), [["clock", "end"]], "the detached item keeps its home region");
assert(!L.frameSurface(d1).regions.end.some(i => i.type === "clock"), "detach removes the item from the dock");
assert(L.surfaceById(L.detachItem(d1, "tray"), "window-2") !== null, "a second detach creates window-2");
assert(L.validate(d1, ids).ok === true, "a detached layout is valid");

const attached = L.attachItem(d1, "window-1");
assert(L.surfaceById(attached, "window-1") === null, "attach removes the window");
assert(types(L.frameSurface(attached).regions.end) === "tray,clock,statusIcons,power", "attach restores the dock order");

const removed = L.removeSurface(d1, "window-1");
assert(L.surfaceById(removed, "window-1") === null, "remove deletes the window");
assert(types(L.frameSurface(removed).regions.end) === "tray,clock,statusIcons,power", "remove returns the items to the dock");
eq(L.removeSurface(removed, "shell"), removed, "removing the frame is a no-op");

// Two surfaces can hold the same widget type (a clock detached twice, or the
// dock re-filled while a window stayed open). Re-attaching then collides with
// `duplicate instance "clock"` and the window can never be removed — a dead
// end with no editor to fix it. The copy already in the dock wins; the
// redundant one is dropped, and the removal succeeds.
const dupBase = L.detachItem(d1, "clock");
const dupRestored = L.attachItem(dupBase, "window-1"); // clock back in the dock, windows gone
assert(types(L.frameSurface(dupRestored).regions.end) === "tray,clock,statusIcons,power", "fixture: dock owns the clock again");
const dupLayout = {
    version: dupRestored.version,
    surfaces: dupRestored.surfaces.concat([{
        id: "window-9", kind: "window", mount: "toplevel", slot: "", title: "caelestia-window:window-9",
        screen: "eDP-1", enabled: true, orientation: "", size: { mode: "fit", width: 0, height: 0 },
        items: [{ type: "clock", instance: "clock", enabled: true, options: {}, children: [], region: "end", index: 2 }],
        regions: { start: [], center: [], end: [] }
    }])
};
assert(L.validate(dupLayout, ids).ok === true, "two surfaces may hold the same widget type");
const dupRemoved = L.removeSurface(dupLayout, "window-9");
assert(L.surfaceById(dupRemoved, "window-9") === null, "a colliding window is still removable");
assert(types(L.frameSurface(dupRemoved).regions.end).split(",").filter(t => t === "clock").length === 1, "the redundant duplicate is dropped, not added twice");
assert(L.validate(dupRemoved, ids).ok === true, "the cleaned layout validates");

// The same collision across regions: a logo panel added while the dock still
// owned the logo creates a fresh item whose home region is `end`. Removing it
// must not leave two logos in one dock (one in `start`, one in `end`).
const addFirst = L.addPanel(migrated, "logo", "top-start", "eDP-1", "attached", ids);
const addSecond = L.addPanel(addFirst, "logo", "top-start", "eDP-1", "attached", ids);
assert(L.surfaceById(addSecond, "panel-2") !== null, "fixture: a second logo panel is created");
const cleaned = L.removeSurface(L.removeSurface(addSecond, "panel-1"), "panel-2");
const logoCount = ["start", "center", "end"]
    .flatMap(r => L.frameSurface(cleaned).regions[r])
    .filter(i => i.type === "logo").length;
assert(logoCount === 1, "removing panels does not duplicate a widget the dock still holds");
assert(L.validate(cleaned, ids).ok === true, "the deduplicated layout validates");

// ── Visibility and adding surfaces ───────────────────────────────────────────
assert(L.windowsFor(d1, "eDP-1").length === 1, "windowsFor lists the window on its screen");
const hidden = L.setSurfaceEnabled(d1, "window-1", false);
assert(L.windowsFor(hidden, "eDP-1").length === 0, "a disabled window is not listed");
assert(L.surfaceById(hidden, "window-1") !== null, "hiding keeps the surface in the layout");

const aw = L.addWindow(migrated, "clock", "eDP-1", ids);
assert(L.validate(aw, ids).ok === true, "addWindow produces a valid layout");
assert(L.windowsFor(aw, "eDP-1").length === 1, "addWindow lands on the given screen");
assert(!L.frameSurface(aw).regions.end.some(i => i.type === "clock"), "addWindow moves the dock widget instead of copying it");
assert(L.windowsFor(aw, "OTHER").length === 0, "windows are filtered by screen");

const ap = L.addPanel(migrated, "clock", "top", "eDP-1", "layer", ids);
assert(L.validate(ap, ids).ok === true, "addPanel produces a valid layer layout");
assert(L.panelsFor(ap, "eDP-1").length === 1, "panelsFor lists the layer panel");

const aa = L.addPanel(migrated, "clock", "top-start", "eDP-1", "attached", ids);
assert(L.validate(aa, ids).ok === true, "addPanel produces a valid attached layout");

const badSlot = L.addPanel(migrated, "clock", "diagonal", "eDP-1", "layer", ids);
assert(JSON.stringify(badSlot) === JSON.stringify(L.normalize(migrated)),
    "addPanel refuses an unknown slot by leaving the layout untouched");
assert(L.attachedFor(aa, "eDP-1").length === 1, "attachedFor lists the attached panel");
assert(L.panelsFor(aa, "eDP-1").length === 0, "an attached panel is not a layer panel");

// ── Items and ids ────────────────────────────────────────────────────────────
assert(types(L.itemsFor(migrated, "shell", "start")) === "logo,workspaces", "itemsFor reads a frame region");
assert(L.itemsFor(migrated, "shell", "nope").length === 0, "itemsFor returns nothing for an unknown region");
assert(L.nextInstanceId("clock", []) === "clock", "first instance is the type");
assert(L.nextInstanceId("clock", [{ instance: "clock" }]) === "clock-2", "second instance gets -2");
assert(L.nextInstanceId("clock", [{ instance: "clock" }, { instance: "clock-2" }]) === "clock-3", "third instance gets -3");

console.log("\nlayout_schema_test: all assertions passed");
