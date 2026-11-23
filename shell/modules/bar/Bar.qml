import "popouts" as BarPopouts
import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.widgets
import qs.modules.surfaces

Item {
    id: root

    required property ShellScreen screen
    required property DrawerVisibilities visibilities
    required property BarPopouts.Wrapper popouts
    required property bool fullscreen

    // Hover routing drives the broker directly; the wrapper owns it and the
    // renderers still read the legacy `popouts.*` aliases.
    readonly property PopoverBroker popovers: popouts.popovers

    readonly property bool isVertical: GlobalConfig.bar.positioningEdge === 0 || GlobalConfig.bar.positioningEdge === 1
    readonly property int vPadding: Tokens.padding.large

    // The dock's widget lists come from the layout's frame surface. On a fresh
    // config that surface is migrated from Config.bar.entries in memory; once
    // the layout is written, this is the only source.
    readonly property var startItems: SurfaceLayout.itemsFor(SurfaceLayout.frame, "start")
    readonly property var centerItems: SurfaceLayout.itemsFor(SurfaceLayout.frame, "center")
    readonly property var endItems: SurfaceLayout.itemsFor(SurfaceLayout.frame, "end")

    readonly property int activeWindowMaxHeight: Math.max(0, centerWrapper.height - root.vPadding * 2)

    function closeTray(): void {
        if (!Config.bar.tray.compact)
            return;

        const hosts = [startHost, endHost];
        for (let h = 0; h < hosts.length; h++) {
            const frames = hosts[h].frames;
            for (let i = 0; i < frames.length; i++) {
                const frame = frames[i];
                if (frame?.entryId !== "tray")
                    continue;
                const tray = frame.widgetItem;
                if (tray)
                    tray.expanded = false;
            }
        }
    }

    function findEntry(pos: real): var {
        // The active window region first, matching the old ordering.
        const hosts = [centerHost, startHost, endHost];
        for (let i = 0; i < hosts.length; i++) {
            const host = hosts[i];
            const p = host.mapFromItem(root, 0, pos);
            const frame = host.hitTest(host.width / 2, p.y);
            if (frame)
                return frame;
        }
        return null;
    }

    function checkPopout(pos: real): void {
        const ch = findEntry(pos);

        if (ch?.entryId !== "tray")
            closeTray();

        if (!ch) {
            popovers.cancelPending();
            popouts.closeSoon();
            return;
        }

        const id = ch.entryId;

        if (id === "statusIcons" && Config.bar.popouts.statusIcons) {
            const items = ch.widgetItem?.items;
            const icon = items ? items.childAt(items.width / 2, mapToItem(items, 0, pos).y) : null;
            if (icon) {
                popovers.request(icon.name, icon, root);
            } else {
                popovers.cancelPending();
                popouts.closeSoon();
            }
        } else if (id === "tray" && Config.bar.popouts.tray) {
            const tray = ch.widgetItem;
            const trayPos = mapToItem(ch, 0, pos).y;
            if (!tray) {
                popovers.cancelPending();
                popouts.closeSoon();
            } else if (!Config.bar.tray.compact || (tray.expanded && !tray.expandIcon.contains(mapToItem(tray.expandIcon, tray.implicitWidth / 2, trayPos)))) {
                const index = Math.floor(((trayPos - tray.padding * 2 + tray.spacing) / tray.layout.implicitHeight) * tray.items.count);
                const trayItem = tray.items.itemAt(index);
                if (trayItem) {
                    popovers.request(`traymenu${index}`, trayItem, root);
                } else {
                    popovers.cancelPending();
                    popouts.closeSoon();
                }
            } else {
                popovers.cancelPending();
                popouts.closeSoon();
                tray.expanded = true;
            }
        } else if (id === "activeWindow" && Config.bar.popouts.activeWindow && Config.bar.activeWindow.showOnHover) {
            popovers.request(id.toLowerCase(), ch.widgetItem, root);
        } else {
            popovers.cancelPending();
        }
    }

    function handleWheel(pos: real, angleDelta: point): void {
        const ch = findEntry(pos);
        if (ch?.entryId === "workspaces" && Config.bar.scrollActions.workspaces) {
            const mon = Hypr.monitorFor(screen);
            const specialWs = mon?.lastIpcObject.specialWorkspace.name;
            if (specialWs?.length > 0)
                Hypr.dispatch(Hypr.usingLua ? `hl.dsp.workspace.toggle_special("${specialWs.slice(8)}")` : `togglespecialworkspace ${specialWs.slice(8)}`);
            else if (angleDelta.y < 0 || mon.activeWorkspace?.id > 1)
                Hypr.dispatch(Hypr.usingLua ? `hl.dsp.focus({ workspace = "r${angleDelta.y > 0 ? "-" : "+"}1" })` : `workspace r${angleDelta.y > 0 ? "-" : "+"}1`);
        } else if (pos < screen.height / 2 && Config.bar.scrollActions.volume) {
            if (angleDelta.y > 0)
                Audio.incrementVolume();
            else if (angleDelta.y < 0)
                Audio.decrementVolume();
        } else if (Config.bar.scrollActions.brightness) {
            const monitor = Brightness.getMonitorForScreen(screen);
            if (angleDelta.y > 0)
                monitor.setBrightness(monitor.brightness + GlobalConfig.services.brightnessIncrement);
            else if (angleDelta.y < 0)
                monitor.setBrightness(monitor.brightness - GlobalConfig.services.brightnessIncrement);
        }
    }

    WidgetHost {
        id: startHost

        anchors.top: parent.top
        anchors.topMargin: root.vPadding
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.width

        spacing: Tokens.spacing.medium

        items: root.startItems
        hostContext: root
    }

    Item {
        id: centerWrapper

        anchors.top: startHost.bottom
        anchors.bottom: endHost.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.width

        clip: true

        WidgetHost {
            id: centerHost

            anchors.verticalCenter: parent.verticalCenter
            width: root.width

            spacing: Tokens.spacing.medium

            items: root.centerItems
            hostContext: root
        }
    }

    WidgetHost {
        id: endHost

        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.vPadding
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.width

        spacing: Tokens.spacing.medium

        items: root.endItems
        hostContext: root
    }
}
