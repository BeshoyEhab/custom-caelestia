import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.services
import qs.modules.widgets
import qs.modules.surfaces

// A widget strip attached to one screen edge, as a layer-shell panel.
//
// Same host contract as the dock and window surfaces, because a widget cannot
// tell where it was put: `screen`, `visibilities`, `fullscreen`,
// `activeWindowMaxHeight` and `popovers` are all here.
//
// `exclusiveZone: 0`: a panel is an overlay, not a strut. Reserving space would
// push every window on the screen aside for a layout the user did not ask to
// change.
StyledWindow {
    id: panel

    required property var surface

    readonly property string slot: surface?.slot || "top"
    readonly property bool horizontal: slot === "top" || slot === "bottom"
    readonly property var surfaceItems: SurfaceLayout.itemsFor(surface, "")

    // Host contract, part 1. `screen` comes from PanelWindow.
    readonly property PopoverBroker popovers: broker
    readonly property bool fullscreen: Hypr.isFullscreenOn(panel.screen)
    readonly property real activeWindowMaxHeight: Math.max(0, panel.height * 0.5)

    // Only a widget that wants keys may take them; a passive strip would
    // otherwise steal focus from the app underneath whenever it is clicked.
    readonly property bool wantsFocus: surfaceItems.some(item => WidgetCatalog.meta(item.type)?.wantsFocus)

    name: "panel-" + surface.id

    WlrLayershell.exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: wantsFocus ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Top and bottom strips stretch across, left and right strips stretch down.
    anchors.left: horizontal || slot === "left"
    anchors.right: horizontal || slot === "right"
    anchors.top: !horizontal || slot === "top"
    anchors.bottom: !horizontal || slot === "bottom"

    implicitWidth: shape.implicitWidth
    implicitHeight: shape.implicitHeight

    visible: surface.enabled !== false

    onVisibleChanged: {
        if (!visible && surface && surface.enabled !== false)
            SurfaceLayout.show(surface.id, false);
    }

    // Host contract, part 2.
    DrawerVisibilities {
        id: visibilities

        Component.onCompleted: Visibilities.load(panel.screen, this)
    }

    PopoverBroker {
        id: broker

        onDetachRequested: mode => console.log("[surfaces] detach from a panel ignored:", mode)
    }

    Component.onCompleted: {
        if (panel.surface)
            SurfaceLayout.registerBroker(panel.surface.id, broker);
    }

    Component.onDestruction: {
        if (panel.surface)
            SurfaceLayout.unregisterBroker(panel.surface.id);
    }

    ClipRect {
        id: shape

        // Hug the edge the panel is attached to. The layer surface spans the
        // whole edge (a top strip is screen-wide, a left strip screen-tall), so
        // centring would float a short strip in the middle of the screen.
        anchors.horizontalCenter: panel.horizontal ? parent.horizontalCenter : undefined
        anchors.top: !panel.horizontal || panel.slot === "top" ? parent.top : undefined
        anchors.bottom: panel.slot === "bottom" ? parent.bottom : undefined
        anchors.left: panel.slot === "left" ? parent.left : undefined
        anchors.right: panel.slot === "right" ? parent.right : undefined
        width: implicitWidth
        height: implicitHeight
        // Only the active strip contributes: a top or bottom panel sizes to the
        // row's height, a left or right panel to the column's width.
        implicitWidth: (panel.horizontal ? rowHost.implicitWidth : columnHost.implicitWidth) + contentItem.Tokens.padding.large * 2
        implicitHeight: (panel.horizontal ? rowHost.implicitHeight : columnHost.implicitHeight) + contentItem.Tokens.padding.large * 2
        radius: contentItem.Tokens.rounding.extraLarge
        color: Colours.tPalette.m3surface

        WidgetRowHost {
            id: rowHost

            anchors.centerIn: parent
            visible: panel.horizontal
            items: panel.surfaceItems
            hostContext: panel
            orientation: "horizontal"
        }

        WidgetHost {
            id: columnHost

            anchors.centerIn: parent
            visible: !panel.horizontal
            items: panel.surfaceItems
            hostContext: panel
            orientation: "vertical"
        }
    }

    // The popover is a popup window anchored to the active strip, not a child of
    // this surface: growing the panel to hold it would make the transparent
    // remainder swallow clicks along the whole edge.
    PopoverSurface {
        id: popover

        broker: broker
        anchorItem: panel.horizontal ? rowHost : columnHost
        horizontal: panel.horizontal
    }
}
