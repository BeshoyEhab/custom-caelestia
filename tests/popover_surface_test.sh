#!/usr/bin/env bash
# Popovers outside the frame: a window or a panel renders the same popout
# content the dock does, in a popup window anchored to the widget strip.
#
# A popup window, not an item inside the host: Quickshell refuses to resize a
# mapped FloatingWindow, and growing a layer panel would leave a transparent
# band that swallows clicks. Both facts are asserted here so a future "simplify
# it back to an Item" cannot land silently.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$REPO_DIR/shell"
SURFACES="$SHELL_DIR/modules/surfaces"
POPOVER="$SURFACES/PopoverSurface.qml"
WINDOW="$SURFACES/WindowSurface.qml"
PANEL="$SURFACES/PanelSurface.qml"
LAYOUT="$SURFACES/SurfaceLayout.qml"
PASS=0
FAIL=0

pass() { echo -e "  \033[0;32mPASS\033[0m $1"; ((++PASS)); }
fail() { echo -e "  \033[0;31mFAIL\033[0m $1"; ((++FAIL)); }

has() { grep -q "$2" "$1" 2>/dev/null; }
want() { has "$1" "$2" && pass "$3" || fail "$3"; }
deny() { has "$1" "$2" && fail "$3" || pass "$3"; }

[[ -f "$POPOVER" ]] && pass "PopoverSurface.qml exists" || fail "missing $POPOVER"

# ── renderer ─────────────────────────────────────────────────────────────────
want "$POPOVER" '^PopupWindow {' "the renderer is a popup window"
want "$POPOVER" 'required property PopoverBroker broker' "the renderer takes a broker"
want "$POPOVER" 'required property Item anchorItem' "the renderer takes an anchor item"
want "$POPOVER" 'anchor.item: root.anchorItem' "the popup is anchored to the widget strip"
want "$POPOVER" 'anchor.adjustment:' "it lets the compositor flip/slide when it would not fit"
want "$POPOVER" 'Content {' "it draws the same popout content as the frame"
want "$POPOVER" 'popouts: root.broker' "the content is driven by this surface's broker"
want "$POPOVER" 'broker.hasCurrent' "it only exists while a popover is open"
want "$POPOVER" 'onClosed: root.broker.close()' "a compositor dismiss closes the broker"
want "$POPOVER" 'applyVisible' "visibility is applied on change, not bound"
want "$POPOVER" 'ClipRect {' "the popup paints its own background"
want "$POPOVER" 'Colours.tPalette.m3surface' "the background matches the other surfaces"
deny "$POPOVER" 'PanelWindow' "a popover is not a panel"
deny "$POPOVER" 'WlrLayershell' "a popover has no layer surface"
deny "$POPOVER" 'required property Item boundary' "no manual clamping: the compositor positions the popup"

# ── hosts ────────────────────────────────────────────────────────────────────
for host in "$WINDOW" "$PANEL"; do
    name=$(basename "$host" .qml)
    want "$host" 'PopoverSurface {' "$name renders a popover"
    want "$host" 'broker: broker' "$name hands its own broker to the renderer"
    want "$host" 'anchorItem:' "$name points the popover at its widget host"
    want "$host" 'horizontal:' "$name tells the renderer which side to hang it on"
    deny "$host" 'entryId ===\|itemId ===' "$name does not branch on widget ids for popovers"
    # The host must not try to grow for the popover: that is the bug this
    # renderer exists to avoid.
    deny "$host" 'popover.open' "$name does not resize itself for a popover"
done

# The old workaround (writing width from an implicit-size handler) must stay
# gone: Quickshell ignores it while the window is mapped.
deny "$WINDOW" 'onImplicitWidthChanged' "the window has no resize workaround"
deny "$WINDOW" '\[win\]' "no debug logging left in the window host"
deny "$POPOVER" '\[popover\]' "no debug logging left in the renderer"

# ── routing ──────────────────────────────────────────────────────────────────
want "$LAYOUT" 'function brokerFor(' "brokers are addressable by surface id"
want "$LAYOUT" 'function popover(name, surfaceId)' "popover routing takes a surface id"
want "$LAYOUT" 'popoverOn' "IPC can target a specific surface"

echo ""
echo "popover_surface_test: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
