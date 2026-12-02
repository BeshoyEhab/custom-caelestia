import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.bar.popouts
import qs.modules.surfaces

// A popover owned by a window or panel surface.
//
// It is a real popup window (an xdg_popup anchored to the widget), not an item
// drawn inside the host. Both alternatives fail:
//
//  - A mapped `FloatingWindow` cannot grow. Quickshell overrides `trySetWidth`
//    and `trySetHeight` on `ProxyFloatingWindow` to do nothing while the backing
//    window is visible, so a fit window keeps the size it mapped with and the
//    popover would be clipped to the widget strip.
//  - A layer panel could grow, but the popover would then live in the panel's
//    own surface. The panel only paints the widget strip, so the extra area
//    would be transparent *and* would swallow clicks for as long as the popover
//    is open (a layer surface without a mask takes input across its whole rect).
//
// A popup is a surface of its own: it can extend past the host, its transparent
// padding costs no input, and the compositor keeps it above the host.
//
// The dock keeps its inline renderer (`Popouts.Wrapper`) because it lives in the
// full-screen drawer surface, which already has a pass-through mask.
PopupWindow {
    id: root

    required property PopoverBroker broker
    // Named `anchorItem`, not `anchor`: PopupWindow already owns `anchor` (the
    // positioner object), and shadowing it turns every `anchor.*` write into a
    // grouped assignment on the item.
    required property Item anchorItem
    // Widgets in a row hang the popover below; a column hangs it to the right.
    property bool horizontal: false

    readonly property bool open: broker.hasCurrent

    visible: false
    color: "transparent"
    surfaceFormat.opaque: false

    // Qt::Popup (not the default Qt::ToolTip): on Wayland only a Popup window is
    // given an xdg_popup role, which is what lets the compositor place it past
    // the host's bounds. The grab is also the desired behaviour — clicking
    // outside dismisses the popover.
    grabFocus: true

    implicitWidth: content.item ? content.item.implicitWidth : 0
    implicitHeight: content.item ? content.item.implicitHeight : 0

    // Attach to the widget strip: below it for a row, beside it for a column.
    // `Flip` handles the other side when the preferred one runs off screen.
    anchor.item: root.anchorItem
    anchor.edges: root.horizontal ? Edges.Bottom | Edges.Left : Edges.Top | Edges.Right
    anchor.gravity: Edges.Bottom | Edges.Right
    anchor.adjustment: PopupAdjustment.Flip | PopupAdjustment.Slide

    // `visible` must not be bound: a compositor dismiss (outside click) sets the
    // backing property directly and would break the binding, so the next open
    // would be a no-op. Apply the state on change instead.
    function applyVisible(): void {
        root.visible = root.open && content.status === Loader.Ready;
    }

    onOpenChanged: root.applyVisible()
    Component.onCompleted: root.applyVisible()

    // The compositor dismissed the popup; keep the broker in sync or the next
    // request for the same popover would look already-open and do nothing.
    onClosed: root.broker.close()

    // The popout content has no background of its own — the frame draws one
    // behind `Popouts.Wrapper` in `ContentWindow`. A popup is its own surface,
    // so it paints that background here instead.
    ClipRect {
        anchors.fill: parent
        radius: Tokens.rounding.extraLarge
        color: Colours.tPalette.m3surface

        Loader {
            id: content

            // Fill the popup: a Loader does not give its item a size on its own,
            // so without this the Content (which only declares an implicit size)
            // is laid out 0×0 and the popup shows nothing.
            anchors.fill: parent

            active: root.open
            sourceComponent: contentComponent

            onStatusChanged: root.applyVisible()
        }
    }

    Component {
        id: contentComponent

        Content {
            popouts: root.broker
        }
    }
}
