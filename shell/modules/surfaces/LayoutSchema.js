.pragma library

// Pure layout schema. No QML types here so it can be unit-tested with node
// (tests/layout_schema_test.js), the same way WidgetRegistry.js is.
//
// A layout is `{version, surfaces}`. A surface is a frame (the dock regions),
// a window (a floating toplevel), a panel (a layer strip or a frame slot) or a
// popover. Items are `{type, instance, enabled, options, children, region,
// index}`; `region`/`index` record where an item came from so detach/attach
// round-trips without consulting the registry.
//
// Every mutator returns a deep copy: callers can keep the old layout for
// comparison, and a rejected validation never leaves a half-written object.

var VERSION = 1;

var KINDS = ["frame", "window", "panel", "popover"];
var MOUNTS = ["toplevel", "layer", "attached"];
var PANEL_SLOTS = ["top", "bottom", "left", "right"];
var REGION_NAMES = ["start", "center", "end"];
var FRAME_SLOTS = [
    "top-start", "top-center", "top-end",
    "bottom-start", "bottom-center", "bottom-end",
    "left-start", "left-center", "left-end",
    "right-start", "right-center", "right-end"
];

function copyValue(value) {
    if (value === null || typeof value !== "object")
        return value;
    return JSON.parse(JSON.stringify(value));
}

function copyObject(value) {
    var out = {};
    var source = value || {};
    for (var key in source) {
        if (Object.prototype.hasOwnProperty.call(source, key))
            out[key] = copyValue(source[key]);
    }
    return out;
}

function nextInstanceId(type, siblings) {
    var used = {};
    for (var i = 0; i < (siblings || []).length; i++)
        used[siblings[i].instance] = true;
    if (!used[type])
        return type;
    var n = 2;
    while (used[type + "-" + n])
        n++;
    return type + "-" + n;
}

function nextSurfaceId(prefix, surfaces) {
    var used = {};
    for (var i = 0; i < (surfaces || []).length; i++)
        used[surfaces[i].id] = true;
    var n = 1;
    while (used[prefix + "-" + n])
        n++;
    return prefix + "-" + n;
}

function defaultMount(kind) {
    if (kind === "frame")
        return "attached";
    if (kind === "panel")
        return "layer";
    return "toplevel";
}

function normalizeSize(raw) {
    var source = raw || {};
    return {
        mode: source.mode || "fit",
        width: source.width || 0,
        height: source.height || 0
    };
}

function normalizeItem(raw, siblings) {
    var source = raw || {};
    var children = [];
    var rawChildren = source.children || [];
    for (var i = 0; i < rawChildren.length; i++)
        children.push(normalizeItem(rawChildren[i], children));
    return {
        type: source.type,
        instance: source.instance || nextInstanceId(source.type, siblings || []),
        enabled: source.enabled === undefined ? true : source.enabled,
        options: copyObject(source.options),
        children: children,
        region: source.region === undefined ? "" : source.region,
        index: typeof source.index === "number" ? source.index : 0
    };
}

function cloneItem(item) {
    return normalizeItem(item, []);
}

function emptySurface(kind, id, mount, slot, screen) {
    var surface = {
        id: id,
        kind: kind,
        mount: mount || defaultMount(kind),
        slot: slot || "",
        title: "",
        screen: screen || "*",
        enabled: true,
        orientation: "",
        size: { mode: "fit", width: 0, height: 0 },
        items: [],
        regions: { start: [], center: [], end: [] }
    };
    return surface;
}

function normalizeSurface(raw, index) {
    var source = raw || {};
    var kind = source.kind || "window";
    var id = source.id || (kind === "frame" ? "shell" : kind + "-" + (index + 1));
    var surface = emptySurface(kind, id, source.mount, source.slot, source.screen);
    surface.title = source.title || surface.title;
    surface.enabled = source.enabled === undefined ? true : source.enabled;
    surface.orientation = source.orientation || "";
    surface.size = normalizeSize(source.size);

    if (kind === "frame") {
        var rawRegions = source.regions || {};
        for (var r = 0; r < REGION_NAMES.length; r++) {
            var regionName = REGION_NAMES[r];
            var rawItems = rawRegions[regionName] || [];
            var items = [];
            for (var i = 0; i < rawItems.length; i++) {
                var item = normalizeItem(rawItems[i], items);
                item.region = regionName;
                items.push(item);
            }
            surface.regions[regionName] = items;
        }
    } else {
        var rawItems = source.items || [];
        for (var j = 0; j < rawItems.length; j++)
            surface.items.push(normalizeItem(rawItems[j], surface.items));
    }
    return surface;
}

function normalize(layout) {
    var source = layout || {};
    var surfaces = [];
    var rawSurfaces = source.surfaces || [];
    for (var i = 0; i < rawSurfaces.length; i++)
        surfaces.push(normalizeSurface(rawSurfaces[i], i));
    var out = { version: source.version || VERSION, surfaces: surfaces };
    if (source.screenHint !== undefined)
        out.screenHint = source.screenHint;
    return out;
}

function emptyLayout() {
    return { version: VERSION, surfaces: [] };
}

function surfaceById(layout, id) {
    var surfaces = (layout && layout.surfaces) || [];
    for (var i = 0; i < surfaces.length; i++) {
        if (surfaces[i].id === id)
            return surfaces[i];
    }
    return null;
}

function frameSurface(layout) {
    var surfaces = (layout && layout.surfaces) || [];
    for (var i = 0; i < surfaces.length; i++) {
        if (surfaces[i].kind === "frame")
            return surfaces[i];
    }
    return null;
}

function matchesScreen(surface, screenName) {
    return !screenName || surface.screen === "*" || surface.screen === screenName;
}

function fromBarEntries(entries, regions, knownIds) {
    var frame = emptySurface("frame", "shell", "attached", "", "*");
    var list = entries || [];

    for (var r = 0; r < REGION_NAMES.length; r++) {
        var regionName = REGION_NAMES[r];
        var allowed = (regions && regions[regionName]) || [];
        var items = [];
        for (var i = 0; i < list.length; i++) {
            var entry = list[i] || {};
            if (entry.id === "spacer")
                continue;
            if (allowed.indexOf(entry.id) === -1)
                continue;
            if (knownIds && knownIds.indexOf(entry.id) === -1)
                continue;
            var item = normalizeItem({
                type: entry.id,
                instance: nextInstanceId(entry.id, items),
                enabled: entry.enabled === undefined ? true : entry.enabled,
                options: entry.options,
                region: regionName,
                index: items.length
            }, items);
            items.push(item);
        }
        frame.regions[regionName] = items;
    }

    return { version: VERSION, surfaces: [frame] };
}

function itemsFor(layout, surfaceId, region) {
    var surface = surfaceById(layout, surfaceId);
    if (!surface)
        return [];
    if (surface.kind === "frame")
        return (surface.regions && surface.regions[region]) || [];
    return surface.items || [];
}

function windowsFor(layout, screenName) {
    return filterSurfaces(layout, function (surface) {
        return surface.kind === "window" && surface.enabled !== false && matchesScreen(surface, screenName);
    });
}

function panelsFor(layout, screenName) {
    return filterSurfaces(layout, function (surface) {
        return surface.kind === "panel" && surface.mount === "layer" && surface.enabled !== false && matchesScreen(surface, screenName);
    });
}

function attachedFor(layout, screenName) {
    return filterSurfaces(layout, function (surface) {
        return surface.kind === "panel" && surface.mount === "attached" && surface.enabled !== false && matchesScreen(surface, screenName);
    });
}

function filterSurfaces(layout, predicate) {
    var out = [];
    var surfaces = (layout && layout.surfaces) || [];
    for (var i = 0; i < surfaces.length; i++) {
        if (predicate(surfaces[i]))
            out.push(surfaces[i]);
    }
    return out;
}

function validateItemList(rawItems, path, knownIds, errors) {
    var list = rawItems || [];
    var seenInstances = {};
    var siblings = [];
    for (var i = 0; i < list.length; i++) {
        var raw = list[i] || {};
        var itemPath = path + "[" + i + "]";
        if (knownIds && knownIds.indexOf(raw.type) === -1)
            errors.push({ path: itemPath + ".type", message: 'unknown widget type "' + raw.type + '"' });
        var item = normalizeItem(raw, siblings);
        if (seenInstances[item.instance])
            errors.push({ path: itemPath + ".instance", message: 'duplicate instance "' + item.instance + '"' });
        seenInstances[item.instance] = true;
        siblings.push(item);
        if (raw.children && raw.children.length)
            validateItemList(raw.children, itemPath + ".children", knownIds, errors);
    }
}

function validateRegions(rawRegions, path, knownIds, errors) {
    for (var i = 0; i < REGION_NAMES.length; i++) {
        var name = REGION_NAMES[i];
        if (!rawRegions[name])
            continue;
        validateItemList(rawRegions[name], path + "." + name, knownIds, errors);
    }
}

function validate(layout, knownIds) {
    var errors = [];
    var surfaces = (layout && layout.surfaces) || [];
    var seenIds = {};

    for (var i = 0; i < surfaces.length; i++) {
        var raw = surfaces[i] || {};
        var path = "surfaces[" + i + "]";
        var id = raw.id;
        if (!id)
            errors.push({ path: path + ".id", message: "surface has no id" });
        else if (seenIds[id])
            errors.push({ path: path + ".id", message: 'duplicate surface id "' + id + '"' });
        else
            seenIds[id] = true;

        var kind = raw.kind || "window";
        if (KINDS.indexOf(kind) === -1)
            errors.push({ path: path + ".kind", message: 'unknown surface kind "' + kind + '"' });

        var mount = raw.mount || defaultMount(kind);
        if (MOUNTS.indexOf(mount) === -1)
            errors.push({ path: path + ".mount", message: 'unknown mount "' + mount + '"' });

        if (kind === "frame") {
            if (mount !== "attached")
                errors.push({ path: path + ".mount", message: "the frame must be attached" });
            if (raw.items && raw.items.length)
                errors.push({ path: path + ".items", message: "frame surfaces use regions, not items" });
            if (!raw.regions)
                errors.push({ path: path + ".regions", message: "frame surfaces need regions" });
            else
                validateRegions(raw.regions, path + ".regions", knownIds, errors);
        } else if (kind === "window") {
            if (mount !== "toplevel")
                errors.push({ path: path + ".mount", message: "windows mount as toplevel" });
            validateItemList(raw.items, path + ".items", knownIds, errors);
        } else if (kind === "panel") {
            if (mount === "layer") {
                if (PANEL_SLOTS.indexOf(raw.slot) === -1)
                    errors.push({ path: path + ".slot", message: 'panel slot must be one of ' + PANEL_SLOTS.join("|") });
            } else if (mount === "attached") {
                if (FRAME_SLOTS.indexOf(raw.slot) === -1)
                    errors.push({ path: path + ".slot", message: 'attached panel slot must be a frame slot' });
            }
            validateItemList(raw.items, path + ".items", knownIds, errors);
        }
    }

    return { ok: errors.length === 0, errors: errors };
}

// Pull the first item of `type` out of the frame. Returns null when the dock
// does not own it, so addWindow/addPanel can still create a fresh instance.
function takeFrameItem(layout, type) {
    var frame = frameSurface(layout);
    if (!frame)
        return null;
    for (var r = 0; r < REGION_NAMES.length; r++) {
        var regionName = REGION_NAMES[r];
        var list = frame.regions[regionName];
        for (var i = 0; i < list.length; i++) {
            if (list[i].type !== type)
                continue;
            var item = cloneItem(list[i]);
            item.region = regionName;
            item.index = i;
            list.splice(i, 1);
            return item;
        }
    }
    return null;
}

function addItemToSurface(layout, type, kind, mount, slot, screen) {
    var base = normalize(layout);
    var item = takeFrameItem(base, type);
    if (!item)
        item = normalizeItem({ type: type }, []);
    var id = nextSurfaceId(kind, base.surfaces);
    var surface = emptySurface(kind, id, mount, slot, screen || "*");
    if (kind === "window")
        surface.title = "caelestia-window:" + id;
    surface.items.push(item);
    base.surfaces.push(surface);
    return base;
}

function addWindow(layout, type, screen, knownIds) {
    return addItemToSurface(layout, type, "window", "toplevel", "", screen);
}

function addPanel(layout, type, slot, screen, mount, knownIds) {
    var actualMount = mount || "layer";
    if (actualMount === "attached") {
        if (FRAME_SLOTS.indexOf(slot) === -1)
            return normalize(layout);
    } else {
        actualMount = "layer";
        if (PANEL_SLOTS.indexOf(slot) === -1)
            return normalize(layout);
    }
    return addItemToSurface(layout, type, "panel", actualMount, slot, screen);
}

function detachItem(layout, type) {
    var base = normalize(layout);
    var frame = frameSurface(base);
    if (!frame)
        return base;

    var found = null;
    var foundRegion = "";
    var foundIndex = 0;
    for (var r = 0; r < REGION_NAMES.length && !found; r++) {
        var regionName = REGION_NAMES[r];
        var list = frame.regions[regionName];
        for (var i = 0; i < list.length; i++) {
            if (list[i].type !== type)
                continue;
            found = cloneItem(list[i]);
            foundRegion = regionName;
            foundIndex = i;
            list.splice(i, 1);
            break;
        }
    }
    if (!found)
        return base;

    found.region = foundRegion;
    found.index = foundIndex;

    var id = nextSurfaceId("window", base.surfaces);
    var surface = emptySurface("window", id, "toplevel", "", base.screenHint || "*");
    surface.title = "caelestia-window:" + id;
    surface.items.push(found);
    base.surfaces.push(surface);
    return base;
}

function attachItem(layout, surfaceId) {
    var base = normalize(layout);
    var surface = surfaceById(base, surfaceId);
    if (!surface || surface.kind === "frame")
        return base;
    var frame = frameSurface(base);
    if (!frame)
        return base;

    var items = surface.items || [];
    for (var i = 0; i < items.length; i++) {
        var item = cloneItem(items[i]);
        var region = item.region;
        if (REGION_NAMES.indexOf(region) === -1)
            region = "end";
        var list = frame.regions[region];
        // The dock's copy wins and this one is dropped. The check spans the
        // whole frame, not just the destination region: a widget added while
        // the dock already owned it gets a fresh item whose home region is
        // `end`, so removing it used to leave two logos in one dock (one in
        // `start`, one in `end`). Same instance means the same widget; a
        // genuinely distinct instance (`clock2`) still attaches.
        var duplicate = false;
        for (var r = 0; r < REGION_NAMES.length && !duplicate; r++) {
            var existingList = frame.regions[REGION_NAMES[r]];
            for (var e = 0; e < existingList.length; e++) {
                var existing = existingList[e];
                if (existing.instance === item.instance || (existing.type === item.type && !item.instance)) {
                    duplicate = true;
                    break;
                }
            }
        }
        if (duplicate)
            continue;
        var at = typeof item.index === "number" ? item.index : list.length;
        if (at < 0)
            at = 0;
        if (at > list.length)
            at = list.length;
        item.region = region;
        list.splice(at, 0, item);
    }

    base.surfaces = base.surfaces.filter(function (surface) {
        return surface.id !== surfaceId;
    });
    return base;
}

function removeSurface(layout, id) {
    if (id === "shell")
        return normalize(layout);
    return attachItem(layout, id);
}

function setSurfaceEnabled(layout, id, enabled) {
    var base = normalize(layout);
    for (var i = 0; i < base.surfaces.length; i++) {
        if (base.surfaces[i].id === id)
            base.surfaces[i].enabled = enabled !== false;
    }
    return base;
}
