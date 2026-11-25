#!/usr/bin/env bash
# Attached panels: a widget strip pinned to one of twelve slots inside the
# dock's interior. Not a window — an Item in Panels, so it is clipped, masked
# and stacked with the rest of the frame.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$REPO_DIR/shell"
SURFACES="$SHELL_DIR/modules/surfaces"
SLOT="$SURFACES/FrameSlot.qml"
PANELS="$SHELL_DIR/modules/drawers/Panels.qml"
LAYOUT="$SURFACES/SurfaceLayout.qml"
REGIONS="$SHELL_DIR/modules/drawers/Regions.qml"
SCHEMA="$SURFACES/LayoutSchema.js"
PASS=0
FAIL=0

pass() { echo -e "  \033[0;32mPASS\033[0m $1"; ((++PASS)); }
fail() { echo -e "  \033[0;31mFAIL\033[0m $1"; ((++FAIL)); }

has() { grep -q "$2" "$1" 2>/dev/null; }
want() { has "$1" "$2" && pass "$3" || fail "$3"; }
deny() { has "$1" "$2" && fail "$3" || pass "$3"; }

[[ -f "$SLOT" ]] && pass "FrameSlot.qml exists" || fail "missing $SLOT"

# ── slot geometry ────────────────────────────────────────────────────────────
want "$SLOT" 'slot.split("-")' "the slot name is split into edge and alignment"
want "$SLOT" 'edge === "top"' "top edges are recognised"
want "$SLOT" 'edge === "bottom"' "bottom edges are recognised"
want "$SLOT" 'align === "center"' "centre alignment is recognised"
want "$SLOT" 'align === "end"' "end alignment is recognised"
want "$SLOT" 'parent.width - width' "end/right slots hang off the far edge"
want "$SLOT" 'parent.height - height' "bottom slots hang off the far edge"
want "$SLOT" 'surface?.slot' "the slot comes from the surface"

# ── hosting ──────────────────────────────────────────────────────────────────
want "$SLOT" 'WidgetRowHost {' "horizontal slots use the row host"
want "$SLOT" 'WidgetHost {' "vertical slots use the column host"
want "$SLOT" 'SurfaceLayout.itemsFor(' "items come from the layout"
want "$SLOT" 'hostContext: root' "the slot is the widgets' host context"
want "$SLOT" 'required property DrawerVisibilities visibilities' "the host contract carries visibilities"
want "$SLOT" 'property ShellScreen screen' "the host contract carries the screen"
want "$SLOT" 'property bool fullscreen' "the host contract carries fullscreen"
deny "$SLOT" 'PanelWindow' "a frame slot is an Item, not a window"
deny "$SLOT" 'WlrLayershell' "a frame slot has no layer surface of its own"

# ── frame wiring ─────────────────────────────────────────────────────────────
want "$PANELS" 'SurfaceLayout.attachedFor(' "Panels asks the layout for attached surfaces"
want "$PANELS" 'ScriptModel {' "the slot list is a ScriptModel (a JS array does not render)"
want "$PANELS" 'FrameSlot {' "Panels instantiates FrameSlot"
want "$PANELS" 'fullscreen: root.fullscreen' "Panels passes fullscreen down"
want "$PANELS" 'function slotItem(' "Panels exposes slot items for the mask"
want "$PANELS" 'registerSlot(' "slots register themselves with the frame"
want "$PANELS" 'unregisterSlot(' "slots unregister when they go away"
want "$REGIONS" 'root.panels.slotItem(' "the mask cuts attached slots out of the pass-through interior"
want "$REGIONS" 'mapToItem(root.win.contentItem' "slot geometry is mapped into the mask's coordinate space"
want "$LAYOUT" 'FRAME_SLOTS' "the mount is inferred from a frame slot"
want "$SCHEMA" 'var FRAME_SLOTS' "the schema owns the twelve slot names"

SLOT_REGIONS=$(grep -c 'S { slotItem: root.panels.slotItem(' "$REGIONS" 2>/dev/null || true)
[[ "$SLOT_REGIONS" -eq 12 ]] && pass "all twelve frame slots are cut out of the mask" || fail "expected 12 slot regions, found $SLOT_REGIONS"

echo ""
echo "frame_slot_test: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
