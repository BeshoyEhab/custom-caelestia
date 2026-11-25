import QtQuick
import Quickshell
import qs.components
import qs.services
import qs.modules.widgets
import qs.modules.surfaces

// A widget strip pinned to one of the twelve frame slots, inside the dock's
// already-inset interior (`Panels`), so it lives in the frame's layer surface:
// it is clipped, masked and stacked with the rest of the dock rather than
// getting a window of its own.
//
// Slots are `<edge>-<align>`: `top-start`, `bottom-center`, `right-end`, … An
// edge slot pins that edge and aligns along the other axis; the default
// `start` align means a left strip starts at the top, a top strip at the left.
Item {
    id: root

    required property var surface
    required property DrawerVisibilities visibilities
    property ShellScreen screen
    property bool fullscreen: false

    readonly property var hostContext: root
    readonly property string slot: surface?.slot || ""
    readonly property string edge: (slot.split("-")[0] || "top")
    readonly property string align: (slot.split("-")[1] || "start")
    readonly property bool horizontal: edge === "top" || edge === "bottom"
    readonly property var surfaceItems: SurfaceLayout.itemsFor(surface, "")

    // Host contract, same properties a widget reads on the dock or in a window.
    readonly property real activeWindowMaxHeight: Math.max(0, height * 0.5)

    visible: surface ? surface.enabled !== false : false
    implicitWidth: horizontal ? row.implicitWidth : column.implicitWidth
    implicitHeight: horizontal ? row.implicitHeight : column.implicitHeight

    // A left/right slot pins its edge and starts at the top; a top/bottom slot
    // pins that edge and starts at the left. `center` and `end` move it along
    // the other axis. Both branches read `parent.width`/`parent.height` only.
    x: {
        if (edge === "left")
            return 0;
        if (edge === "right")
            return parent.width - width;
        if (align === "center")
            return (parent.width - width) / 2;
        if (align === "end")
            return parent.width - width;
        return 0;
    }

    y: {
        if (edge === "top")
            return 0;
        if (edge === "bottom")
            return parent.height - height;
        if (align === "center")
            return (parent.height - height) / 2;
        if (align === "end")
            return parent.height - height;
        return 0;
    }

    WidgetRowHost {
        id: row

        anchors.centerIn: parent
        visible: root.horizontal
        items: root.surfaceItems
        hostContext: root
        orientation: "horizontal"
    }

    WidgetHost {
        id: column

        anchors.centerIn: parent
        visible: !root.horizontal
        items: root.surfaceItems
        hostContext: root
        orientation: "vertical"
    }
}
