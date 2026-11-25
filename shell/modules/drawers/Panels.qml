import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.modules.bar as Bar
import qs.modules.dashboard as Dashboard
import qs.modules.launcher as Launcher
import qs.modules.notifications as Notifications
import qs.modules.osd as Osd
import qs.modules.session as Session
import qs.modules.sidebar as Sidebar
import qs.modules.utilities as Utilities
import qs.modules.workspaceoverview as WorkspaceOverview
import qs.modules.bar.popouts as BarPopouts
import qs.modules.utilities.toasts as Toasts
import qs.modules.surfaces

Item {
    id: root

    required property ShellScreen screen
    required property DrawerVisibilities visibilities
    required property Bar.BarWrapper bar
    required property real borderThickness
    required property bool fullscreen

    readonly property bool barIsLeft: GlobalConfig.bar.positioningEdge === 0
    readonly property bool barIsRight: GlobalConfig.bar.positioningEdge === 1
    readonly property bool barIsTop: GlobalConfig.bar.positioningEdge === 2
    readonly property bool barIsBottom: GlobalConfig.bar.positioningEdge === 3

    readonly property alias osd: osd
    readonly property alias osdWrapper: osdWrapper
    readonly property alias notifications: notifications
    readonly property alias session: session
    readonly property alias sessionWrapper: sessionWrapper
    readonly property alias launcher: launcher
    readonly property alias dashboard: dashboard
    readonly property alias popouts: popoutsWrapper.content
    readonly property alias popoutsWrapper: popoutsWrapper
    readonly property alias utilities: utilities
    readonly property alias toasts: toasts
    readonly property alias sidebar: sidebar

    anchors.fill: parent
    anchors.margins: borderThickness
    anchors.leftMargin: barIsLeft ? bar.implicitWidth : borderThickness
    anchors.rightMargin: barIsRight ? bar.implicitWidth : borderThickness
    anchors.topMargin: barIsTop ? bar.implicitHeight : borderThickness
    anchors.bottomMargin: barIsBottom ? bar.implicitHeight : borderThickness

    // Slot name → FrameSlot item. The frame's interior is pass-through (see
    // Regions.qml), so each attached slot's rectangle has to be cut out of the
    // mask or a click lands on the window below it.
    property var attachedSlots: ({})

    function registerSlot(item): void {
        if (!item || !item.slot)
            return;
        const next = Object.assign({}, attachedSlots);
        next[item.slot] = item;
        attachedSlots = next;
    }

    function unregisterSlot(item): void {
        if (!item || !item.slot || attachedSlots[item.slot] !== item)
            return;
        const next = Object.assign({}, attachedSlots);
        delete next[item.slot];
        attachedSlots = next;
    }

    function slotItem(slot): var {
        return attachedSlots[slot] ?? null;
    }

    // Attached panels first: they are part of the frame, so they sit under the
    // drawers that open over the interior.
    Repeater {
        model: ScriptModel {
            values: SurfaceLayout.attachedFor(root.screen ? root.screen.name : "")
        }

        delegate: FrameSlot {
            required property var modelData

            surface: modelData
            screen: root.screen
            visibilities: root.visibilities
            fullscreen: root.fullscreen

            Component.onCompleted: root.registerSlot(this)
            Component.onDestruction: root.unregisterSlot(this)
        }
    }

    Item {
        id: osdWrapper

        anchors.verticalCenter: parent.verticalCenter
        anchors.right: root.barIsRight ? undefined : parent.right
        anchors.left: root.barIsRight ? parent.left : undefined
        anchors.rightMargin: sessionWrapper.anchors.rightMargin + session.width * (1 - session.offsetScale)
        anchors.leftMargin: sessionWrapper.anchors.leftMargin + session.width * (1 - session.offsetScale)
        clip: sidebar.visible || session.visible

        implicitWidth: Math.min(osd.implicitWidth, screen?.width ?? 1920) * (1 - osd.offsetScale)
        implicitHeight: Math.min(osd.implicitHeight, screen?.height ?? 1080)

        Osd.Wrapper {
            id: osd

            screen: root.screen
            visibilities: root.visibilities
            sidebarOrSessionVisible: sidebar.visible || session.visible
            dockLeft: root.barIsRight

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
        }
    }

    Notifications.Wrapper {
        id: notifications

        visibilities: root.visibilities
        sidebarPanel: sidebar
        osdPanel: osdWrapper
        sessionPanel: sessionWrapper
        utilitiesPanel: utilities

        anchors.top: parent.top
        anchors.right: root.barIsRight ? undefined : parent.right
        anchors.left: root.barIsRight ? parent.left : undefined
    }

    Item {
        id: sessionWrapper

        anchors.verticalCenter: parent.verticalCenter
        anchors.right: root.barIsRight ? undefined : parent.right
        anchors.left: root.barIsRight ? parent.left : undefined
        anchors.rightMargin: root.barIsRight ? 0 : sidebar.width * (1 - sidebar.offsetScale)
        anchors.leftMargin: root.barIsRight ? sidebar.width * (1 - sidebar.offsetScale) : 0
        clip: sidebar.visible

        implicitWidth: session.implicitWidth * (1 - session.offsetScale)
        implicitHeight: session.implicitHeight

        Session.Wrapper {
            id: session

            visibilities: root.visibilities
            sidebarVisible: sidebar.visible
            dockLeft: root.barIsRight

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
        }
    }

    Launcher.Wrapper {
        id: launcher

        screen: root.screen
        visibilities: root.visibilities
        panels: root

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
    }

    Dashboard.Wrapper {
        id: dashboard

        visibilities: root.visibilities

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
    }

    BarPopouts.ClipWrapper {
        id: popoutsWrapper

        screen: root.screen
        borderThickness: root.borderThickness
        barIsRight: root.barIsRight
    }

    Utilities.Wrapper {
        id: utilities

        visibilities: root.visibilities
        sidebar: sidebar
        popouts: popoutsWrapper.content

        anchors.bottom: parent.bottom
        anchors.right: root.barIsRight ? undefined : parent.right
        anchors.left: root.barIsRight ? parent.left : undefined
    }

    Toasts.Toasts {
        id: toasts

        anchors.bottom: sidebar.visible ? parent.bottom : utilities.top
        anchors.right: root.barIsRight ? undefined : sidebar.left
        anchors.left: root.barIsRight ? sidebar.right : undefined
        anchors.margins: Tokens.padding.medium
    }

    Sidebar.Wrapper {
        id: sidebar

        visibilities: root.visibilities
        dockLeft: root.barIsRight

        anchors.top: notifications.bottom
        anchors.bottom: utilities.top
        anchors.right: root.barIsRight ? undefined : parent.right
        anchors.left: root.barIsRight ? parent.left : undefined
        anchors.topMargin: -notifications.anchors.topMargin
    }

    WorkspaceOverview.Wrapper {
        id: workspaceOverview

        visibilities: root.visibilities

        anchors.fill: parent
    }
}
