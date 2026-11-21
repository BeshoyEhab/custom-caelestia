import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import "WidgetRegistry.js" as Registry

// Horizontal host: the row counterpart of WidgetHost, for windows and top or
// bottom panels. Same public surface (`items`, `hostContext`, `orientation`,
// `frames`, `hitTest`, `frameFor`) so a widget cannot tell which host it is in
// beyond the orientation it is given.
RowLayout {
    id: root

    required property var items
    property var hostContext
    property string orientation: "horizontal"

    spacing: Tokens.spacing.medium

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
