pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components
import qs.modules.bar.popouts // Need to import this module so the Wrapper type is the same as others

Item {
    id: root

    required property ShellScreen screen
    required property real borderThickness
    required property bool barIsRight

    readonly property alias content: content
    property real offsetScale: (barIsRight ? x < parent.width : x > 0) || content.hasCurrent ? 0 : 1

    // While a popover closes, its anchor (an item inside the bar) can be
    // unloaded before the close animation ends. Mapping a destroyed item yields
    // 0, which used to snap the closing popover to the top of the screen. Keep
    // the last centre observed while it was live.
    property real lastCenter: 0
    readonly property real center: content.hasCurrent ? content.currentCenter : lastCenter
    onCenterChanged: if (content.hasCurrent) root.lastCenter = root.center

    visible: width > 0 && height > 0
    clip: true

    implicitWidth: content.implicitWidth * (1 - offsetScale)
    implicitHeight: content.implicitHeight

    x: content.isDetached ? (parent.width - content.nonAnimWidth) / 2 : barIsRight ? parent.width - width : 0
    y: {
        if (content.isDetached)
            return (parent.height - content.nonAnimHeight) / 2;

        const off = root.center - borderThickness - content.nonAnimHeight / 2;
        const diff = parent.height - Math.floor(off + content.nonAnimHeight);
        if (diff < 0)
            return off + diff;
        return Math.max(off, 0);
    }

    Behavior on offsetScale {
        Anim {}
    }

    Behavior on x {
        Anim {
            duration: content.animLength
            easing: content.animCurve
        }
    }

    Behavior on y {
        enabled: root.offsetScale < 1

        Anim {
            duration: content.animLength
            easing: content.animCurve
        }
    }

    Wrapper {
        id: content

        screen: root.screen
        offsetScale: root.offsetScale

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: root.barIsRight ? undefined : parent.left
        anchors.right: root.barIsRight ? parent.right : undefined
        anchors.leftMargin: root.barIsRight ? undefined : (-implicitWidth - 5) * root.offsetScale
        anchors.rightMargin: root.barIsRight ? (-implicitWidth - 5) * root.offsetScale : undefined
    }
}
