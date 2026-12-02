import QtQuick

// One popover, one owner. Every hosting surface (the dock frame, a window, a
// panel) owns one of these: it keeps the open/close state, debounces opening on
// hover, and reports where the anchor sits so the surface can draw the popover
// beside it. Rendering stays in the surface; this object is state and timing
// only, which is what lets a window host a popover without a bar.
QtObject {
    id: root

    property string currentName
    property bool hasCurrent

    property int workspacePreviewId
    property string workspacePreviewName

    // Hover debounce, both directions: moving onto an entry waits this long
    // before its popout opens, and leaving the bar/popout waits this long
    // before the open one closes. Small enough to feel immediate, long enough
    // to survive a shaky hand or a quick pass over another entry.
    property int hoverDelay: 150

    // Where the open popover points. `coordinateItem` is the space the renderer
    // measures in (the dock root for the frame, the surface root otherwise).
    property var anchorItem: null
    property var coordinateItem: null
    property real currentCenter: 0

    property string pendingName
    property var pendingAnchor: null
    property var pendingCoordinate: null

    signal detachRequested(mode: string)

    property Timer openTimer: Timer {
        interval: root.hoverDelay
        repeat: false
        onTriggered: root.commitPending()
    }

    property Timer closeTimer: Timer {
        interval: root.hoverDelay
        repeat: false
        onTriggered: root.close()
    }

    // Hover entry point. Re-requesting the open popover keeps it open; a repeat
    // of the pending name keeps the first anchor instead of restarting the wait.
    function request(name, anchorItem, coordinateItem): void {
        if (root.hasCurrent && root.currentName === name) {
            root.cancelPending();
            root.cancelClose();
            return;
        }
        if (root.pendingName === name)
            return;
        root.pendingName = name;
        root.pendingAnchor = anchorItem;
        root.pendingCoordinate = coordinateItem;
        root.openTimer.restart();
    }

    function cancelPending(): void {
        root.pendingName = "";
        root.pendingAnchor = null;
        root.pendingCoordinate = null;
        root.openTimer.stop();
    }

    function commitPending(): void {
        if (root.pendingName === "")
            return;
        const name = root.pendingName;
        const anchor = root.pendingAnchor;
        const coordinate = root.pendingCoordinate;
        root.cancelPending();
        root.cancelClose();
        root.currentName = name;
        root.anchorItem = anchor;
        root.coordinateItem = coordinate;
        // A binding, not a value: the anchor can move (workspaces relayout, an
        // icon appears) while the popover is open. An imperative write to
        // currentCenter (the workspace preview does this) replaces it, which is
        // fine: the next commit re-establishes it.
        root.currentCenter = Qt.binding(function () {
            const item = root.anchorItem;
            if (!item)
                return 0;
            const space = root.coordinateItem || item.parent;
            return item.mapToItem(space, 0, item.implicitHeight / 2).y;
        });
        root.hasCurrent = true;
    }

    // Immediate open, for IPC and for surfaces with no hover anchor.
    function openNamed(name): void {
        root.pendingName = name || "";
        root.pendingAnchor = null;
        root.pendingCoordinate = null;
        root.commitPending();
    }

    function closeSoon(): void {
        // Only arm the countdown once: continued movement keeps reporting the
        // same "outside" state and must not push the deadline back forever.
        if (!closeTimer.running)
            closeTimer.restart();
    }

    function cancelClose(): void {
        closeTimer.stop();
    }

    function close(): void {
        root.cancelPending();
        root.cancelClose();
        root.hasCurrent = false;
        // Clearing only `hasCurrent` left the popout content active: the
        // renderer keys off `currentName`, so the old popover kept painting
        // (with an anchor that may already be gone) after a "closed" state.
        root.currentName = "";
    }

    function detach(mode: string): void {
        root.detachRequested(mode);
    }
}
