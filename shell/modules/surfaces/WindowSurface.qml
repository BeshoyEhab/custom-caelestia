import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.widgets
import qs.modules.surfaces

// A widget (or a row of them) in its own real toplevel. It is a floating window
// so SUPER+Q closes it like any app, and its title carries the surface id so a
// Hyprland rule can float and centre it.
//
// The window is also the widget host: `host.screen`, `host.visibilities`,
// `host.fullscreen`, `host.activeWindowMaxHeight` and `host.popovers` all exist
// here exactly as they do on the dock, because a widget detached from the dock
// reads them at creation. A missing one is a TypeError, not a blank tile.
FloatingWindow {
    id: win

    required property var surface

    // Host contract, part 1: identity. `screen` comes from FloatingWindow
    // itself; the rest is declared here.
    readonly property PopoverBroker popovers: broker

    readonly property bool fullscreen: Hypr.isFullscreenOn(win.screen)
    readonly property real activeWindowMaxHeight: Math.max(0, win.height * 0.5)

    readonly property var surfaceItems: SurfaceLayout.itemsFor(surface, "")

    // Padded like a panel so the widgets are not flush against the rounding.
    // The popover is a separate popup window, so the window stays fit-sized.
    readonly property bool horizontal: (surface?.orientation || "horizontal") === "horizontal"

    implicitWidth: inner.implicitWidth + Tokens.padding.large * 2
    implicitHeight: inner.implicitHeight + Tokens.padding.large * 2

    title: "caelestia-window:" + surface.id
    color: "transparent"
    surfaceFormat.opaque: false

    visible: surface.enabled !== false

    // A compositor close (SUPER+Q, the WM) must persist, or the next start
    // would resurrect the window. `SurfaceLayout.show` writes enabled=false.
    onVisibleChanged: {
        if (!visible && surface && surface.enabled !== false)
            SurfaceLayout.show(surface.id, false);
    }

    // Host contract, part 2: drawer state. Windows keep their own visibility
    // object for their widgets; they must not register it in `Visibilities`,
    // because that map holds the frame's object that every shortcut toggles.
    DrawerVisibilities {
        id: visibilities
    }

    PopoverBroker {
        id: broker

        onDetachRequested: mode => {
            // Detaching from a window would need a frame; the window is already
            // its own surface, so the request is a no-op rather than an error.
            console.log("[surfaces] detach from window ignored:", mode);
        }
    }

    Component.onCompleted: {
        if (win.surface)
            SurfaceLayout.registerBroker(win.surface.id, broker);
        if (win.surfaceItems.some(item => WidgetCatalog.meta(item.type)?.wantsFocus))
            win.requestActivate();
    }

    Component.onDestruction: {
        if (win.surface)
            SurfaceLayout.unregisterBroker(win.surface.id);
    }

    ClipRect {
        id: shape
        anchors.fill: parent
        radius: Tokens.rounding.extraLarge
        color: Colours.tPalette.m3surface

        WidgetRowHost {
            id: inner

            // Left-anchored, not centred: a detached widget keeps the same
            // position whether or not a popover is open.
            anchors.left: parent.left
            anchors.leftMargin: Tokens.padding.large
            anchors.verticalCenter: parent.verticalCenter
            items: win.surfaceItems
            hostContext: win
            orientation: win.surface?.orientation || "horizontal"
        }
    }

    // The popover is a popup window anchored to the widget strip, not a child of
    // this window: a mapped floating window cannot grow to hold it.
    PopoverSurface {
        id: popover

        broker: broker
        anchorItem: inner
        horizontal: win.horizontal
    }
}
