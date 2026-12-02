import QtQuick

// Shared host behaviour. A host owns the layout (WidgetHost is a column,
// WidgetRowHost a row) and a Repeater; this object derives the live frame list
// from that repeater and answers hit tests against it, so neither host carries
// a second copy of the geometry rules.
QtObject {
    id: root

    // Set by the owning host to its Repeater.
    property var repeater: null

    // The frames are the repeater's live delegates: the list is derived from
    // the repeater, so it re-evaluates when the repeater's count changes and
    // never retains a destroyed delegate.
    readonly property var frames: {
        const out = [];
        const source = root.repeater;
        if (!source)
            return out;
        for (let i = 0; i < source.count; i++) {
            const frame = source.itemAt(i);
            if (frame)
                out.push(frame);
        }
        return out;
    }

    function hitTest(x: real, y: real): var {
        // A hit anywhere inside a frame maps back to the frame itself, not
        // to the inner child that contains the point.
        const frames = root.frames;
        for (let i = 0; i < frames.length; i++) {
            const frame = frames[i];
            if (frame && frame.x <= x && x < frame.x + frame.width &&
                          frame.y <= y && y < frame.y + frame.height)
                return frame;
        }
        return null;
    }

    function frameFor(type: string): var {
        const frames = root.frames || [];
        for (let i = 0; i < frames.length; i++) {
            const frame = frames[i];
            if (frame && frame.entryId === type)
                return frame;
        }
        return null;
    }
}
