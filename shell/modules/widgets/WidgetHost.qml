import QtQuick
import QtQuick.Layouts
import Quickshell
import "WidgetRegistry.js" as Registry

// Vertical host: lays widget frames out in a column. Hit-testing and the live
// frame list come from WidgetHostCore and are exposed as properties, so call
// sites (`host.hitTest(...)`, `host.frames`) work the same on either host.
ColumnLayout {
    id: root

    required property var items
    property var hostContext
    property string orientation: "vertical"

    readonly property var frames: core.frames
    readonly property var hitTest: core.hitTest
    readonly property var frameFor: core.frameFor

    WidgetHostCore {
        id: core
        repeater: frameRepeater
    }

    Repeater {
        id: frameRepeater

        model: ScriptModel {
            // visibleItems, not validateItems: validation keeps disabled items
            // and the dock must not render widgets the user turned off (the
            // old bar filtered e.enabled before building its loaders).
            values: Registry.visibleItems(root.items)
        }

        delegate: WidgetFrame {
            id: frame

            required property var modelData

            item: modelData
            hostContext: root.hostContext
            orientation: root.orientation
        }
    }
}
