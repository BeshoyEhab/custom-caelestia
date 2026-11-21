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

    function addPanel(type, slot, mount): bool {
        return commit(LayoutSchema.addPanel(layout, type, slot, focusedScreenName(), mount || "layer", knownIds));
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
    }
}
