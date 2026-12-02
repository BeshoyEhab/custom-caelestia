pragma Singleton

import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.services
import "../widgets/WidgetRegistry.js" as Registry
import "LayoutSchema.js" as LayoutSchema

// The one place placement lives. Reads `GlobalConfig.layout.surfaces`; when that
// list is empty it derives the frame from `GlobalConfig.bar.entries` in memory,
// so upgrading never rewrites shell.json and the bar keeps working until the
// first deliberate change. Mutators build the next layout with LayoutSchema and
// hand it to commit(), which validates before writing.
//
// Named SurfaceLayout, not Layout: every host imports QtQuick.Layouts, whose
// attached `Layout` type wins the unqualified name, so a singleton called
// `Layout` makes `Layout.itemsFor(...)` throw and the dock render empty.
Singleton {
    id: root

    readonly property var knownIds: Registry.registry().map(widget => widget.id)

    // No write on read: a stored layout is normalized, an empty one is migrated
    // from the dock entries without touching the config file.
    readonly property var layout: {
        const stored = GlobalConfig.layout.surfaces;
        if (stored && stored.length > 0)
            return LayoutSchema.normalize({ version: 1, surfaces: stored });
        return LayoutSchema.fromBarEntries(GlobalConfig.bar.entries, Registry.REGIONS, knownIds);
    }

    readonly property var frame: LayoutSchema.frameSurface(layout)

    function focusedScreenName(): string {
        const monitor = Hypr.focusedMonitor;
        return monitor && monitor.name ? monitor.name : "*";
    }

    function itemsFor(surface, region): var {
        if (!surface)
            return [];
        return LayoutSchema.itemsFor(layout, surface.id, region || "");
    }

    function windowsFor(screenName): var {
        return LayoutSchema.windowsFor(layout, screenName);
    }

    function panelsFor(screenName): var {
        return LayoutSchema.panelsFor(layout, screenName);
    }

    function attachedFor(screenName): var {
        return LayoutSchema.attachedFor(layout, screenName);
    }

    // ── Popover brokers ──────────────────────────────────────────────────────
    // Every hosting surface registers its broker here so IPC can address one by
    // surface id. The dock's frame registers as "shell:<screen name>", so the
    // focused screen answers `popover <name>` with no id.
    property var brokers: []

    function registerBroker(surfaceId, broker): void {
        const next = [];
        for (var i = 0; i < brokers.length; i++) {
            if (brokers[i].id !== surfaceId)
                next.push(brokers[i]);
        }
        next.push({ id: surfaceId, broker: broker });
        brokers = next;
    }

    function unregisterBroker(surfaceId): void {
        const next = [];
        for (var i = 0; i < brokers.length; i++) {
            if (brokers[i].id !== surfaceId)
                next.push(brokers[i]);
        }
        brokers = next;
    }

    function brokerFor(surfaceId): var {
        for (var i = 0; i < brokers.length; i++) {
            if (brokers[i].id === surfaceId)
                return brokers[i].broker;
        }
        return null;
    }

    function frameBroker(): var {
        const focused = "shell:" + focusedScreenName();
        var fallback = null;
        for (var i = 0; i < brokers.length; i++) {
            if (brokers[i].id === focused)
                return brokers[i].broker;
            if (!fallback && brokers[i].id.indexOf("shell:") === 0)
                fallback = brokers[i].broker;
        }
        return fallback;
    }

    // `surfaceId` empty means the dock frame; `name` empty closes.
    function popover(name, surfaceId): string {
        const broker = surfaceId ? brokerFor(surfaceId) : frameBroker();
        if (!broker)
            return "no-broker";
        if (!name || name.length === 0) {
            broker.close();
            return "closed";
        }
        broker.openNamed(name);
        return "ok";
    }

    // One line per broker: open/closed, the name, and the anchor the renderer
    // is using, so hover can be verified without reading pixels.
    function describeBroker(broker): string {
        if (!broker)
            return "no-broker";
        if (!broker.hasCurrent)
            return "closed";
        return "open:" + broker.currentName + "@" + Math.round(broker.currentCenter);
    }

    // Widget-level validation is the registry's job; this only checks that every
    // surface's items survive it, so a refused commit never loses a widget.
    function widgetErrors(next): var {
        const errors = [];
        const surfaces = next.surfaces || [];
        const regionNames = ["start", "center", "end"];
        for (var i = 0; i < surfaces.length; i++) {
            const surface = surfaces[i];
            if (surface.kind === "frame") {
                for (var r = 0; r < regionNames.length; r++) {
                    const region = regionNames[r];
                    const items = surface.regions ? surface.regions[region] : [];
                    const result = Registry.validateItems(items);
                    for (var e = 0; e < result.errors.length; e++)
                        errors.push(surface.id + ".regions." + region + ": " + result.errors[e]);
                }
            } else {
                const result = Registry.validateItems(surface.items || []);
                for (var j = 0; j < result.errors.length; j++)
                    errors.push(surface.id + ".items: " + result.errors[j]);
            }
        }
        return errors;
    }

    function commit(next): bool {
        const schema = LayoutSchema.validate(next, knownIds);
        if (!schema.ok) {
            console.warn("[layout] refused:", JSON.stringify(schema.errors.slice(0, 3)));
            return false;
        }
        const itemErrors = widgetErrors(next);
        if (itemErrors.length > 0) {
            console.warn("[layout] refused:", JSON.stringify(itemErrors.slice(0, 3)));
            return false;
        }
        GlobalConfig.layout.surfaces = next.surfaces;
        return true;
    }

    function detach(type): bool {
        const base = LayoutSchema.normalize(layout);
        base.screenHint = focusedScreenName();
        return commit(LayoutSchema.detachItem(base, type));
    }

    function attach(surfaceId): bool {
        return commit(LayoutSchema.attachItem(layout, surfaceId));
    }

    function addWindow(type): bool {
        return commit(LayoutSchema.addWindow(layout, type, focusedScreenName(), knownIds));
    }

    // The slot name decides the mount: the twelve frame slots are attached to
    // the dock, the four edge names are layer surfaces. The two sets are
    // disjoint, so nobody has to type a mount (and get it wrong) on the CLI.
    function mountForSlot(slot): string {
        return LayoutSchema.FRAME_SLOTS.indexOf(slot) !== -1 ? "attached" : "layer";
    }

    function addPanel(type, slot, mount): bool {
        const next = LayoutSchema.addPanel(layout, type, slot, focusedScreenName(), mount || mountForSlot(slot), knownIds);
        // The schema refuses a bad slot by returning the layout untouched;
        // committing that would answer "ok" for a panel that was never added.
        if (JSON.stringify(next.surfaces) === JSON.stringify(root.layout.surfaces))
            return false;
        return commit(next);
    }

    function remove(surfaceId): bool {
        return commit(LayoutSchema.removeSurface(layout, surfaceId));
    }

    function show(surfaceId, on): bool {
        return commit(LayoutSchema.setSurfaceEnabled(layout, surfaceId, on !== false));
    }

    IpcHandler {
        target: "layout"

        function list(): string {
            return JSON.stringify(root.layout);
        }

        function frame(): string {
            return JSON.stringify(root.frame);
        }

        function validate(): string {
            return JSON.stringify(LayoutSchema.validate(root.layout, root.knownIds));
        }

        function detach(type: string): string {
            return root.detach(type) ? "ok" : "refused";
        }

        function attach(id: string): string {
            return root.attach(id) ? "ok" : "refused";
        }

        // Surfaces. Fixed arity again, so `enable <id>` opens and `hide <id>`
        // closes instead of `show <id> [false]`. Not `show`: the Quickshell CLI
        // has its own `show` command and answers "argument was not expected".
        function window(type: string): string {
            return root.addWindow(type) ? "ok" : "refused";
        }

        function enable(id: string): string {
            return root.show(id, true) ? "ok" : "refused";
        }

        function hide(id: string): string {
            return root.show(id, false) ? "ok" : "refused";
        }

        function remove(id: string): string {
            return root.remove(id) ? "ok" : "refused";
        }

        // `panel clock top` adds a layer strip; `panel clock top-start` adds an
        // attached one in a frame slot (the slot decides the mount). The slot
        // is validated by the schema, so a typo is a refusal rather than a
        // panel pinned to an edge that does not exist.
        function panel(type: string, slot: string): string {
            return root.addPanel(type, slot, "") ? "ok" : "refused";
        }

        // `popover battery` reaches the dock frame of the focused screen;
        // `popoverOn window-1 battery` a specific hosting surface; an empty
        // name closes. Two verbs because Quickshell's IPC needs fixed arity.
        function popover(name: string): string {
            return root.popover(name, "");
        }

        function popoverOn(surfaceId: string, name: string): string {
            return root.popover(name, surfaceId);
        }

        // Observability for the runtime gates: hover is otherwise invisible
        // from outside (the popover has no layer of its own).
        function popoverState(): string {
            return root.describeBroker(root.frameBroker());
        }

        function popoverStateOn(surfaceId: string): string {
            return root.describeBroker(root.brokerFor(surfaceId));
        }
    }
}
