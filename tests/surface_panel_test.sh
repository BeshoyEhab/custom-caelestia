#!/usr/bin/env bash
# Layer panel surfaces: a widget strip attached to a screen edge, with no
# reserved space, hosted by the same column/row hosts the dock and windows use.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$REPO_DIR/shell"
SURFACES="$SHELL_DIR/modules/surfaces"
PANEL="$SURFACES/PanelSurface.qml"
SURFACES_QML="$SURFACES/Surfaces.qml"
LAYOUT="$SURFACES/SurfaceLayout.qml"
PASS=0
FAIL=0

pass() { echo -e "  \033[0;32mPASS\033[0m $1"; ((++PASS)); }
fail() { echo -e "  \033[0;31mFAIL\033[0m $1"; ((++FAIL)); }

has() { grep -q "$2" "$1" 2>/dev/null; }
want() { has "$1" "$2" && pass "$3" || fail "$3"; }
deny() { has "$1" "$2" && fail "$3" || pass "$3"; }

[[ -f "$PANEL" ]] && pass "PanelSurface.qml exists" || fail "missing $PANEL"

# ── surface ──────────────────────────────────────────────────────────────────
want "$PANEL" 'StyledWindow {' "PanelSurface is a layer-shell panel window"
want "$PANEL" 'import qs.components.containers' "StyledWindow's module is imported (it is not in qs.components)"
want "$PANEL" 'name: "panel-" + surface.id' "the layer namespace carries the surface id"
want "$PANEL" 'WlrLayershell.exclusiveZone: 0' "the panel reserves no space"
want "$PANEL" 'WidgetHost {' "vertical slots use the column host"
want "$PANEL" 'WidgetRowHost {' "horizontal slots use the row host"
want "$PANEL" 'WlrKeyboardFocus.OnDemand' "focus is requested on demand"
want "$PANEL" 'WlrKeyboardFocus.None' "non-focus panels never take focus"
want "$PANEL" 'wantsFocus' "focus is decided by registry capabilities"
want "$PANEL" 'SurfaceLayout.registerBroker' "the panel registers its broker"
want "$PANEL" 'SurfaceLayout.unregisterBroker' "the panel unregisters its broker"
want "$PANEL" 'PopoverBroker {' "the panel owns a broker"
deny "$PANEL" 'entryId ===\|itemId ===' "no widget-id branching in the host"

# Host contract, as on the dock and in windows.
for prop in 'screen' 'visibilities' 'fullscreen' 'activeWindowMaxHeight' 'popovers'; do
    want "$PANEL" "$prop" "host contract exposes $prop"
done
want "$PANEL" 'DrawerVisibilities' "visibilities come from the attached object"
deny "$PANEL" 'Visibilities.load' "a panel does not register global visibilities"
want "$PANEL" 'Hypr.isFullscreenOn(' "fullscreen comes from the service"

// Slot -> anchors. A horizontal strip pins both side anchors; a vertical strip
// pins both end anchors. Missing either pair collapses the panel to nothing.
want "$PANEL" 'anchors.left:' "the slot drives the left anchor"
want "$PANEL" 'anchors.right:' "the slot drives the right anchor"
want "$PANEL" 'anchors.top:' "the slot drives the top anchor"
want "$PANEL" 'anchors.bottom:' "the slot drives the bottom anchor"
want "$PANEL" 'anchors.horizontalCenter:' "horizontal strips centre along their edge"
want "$PANEL" 'surface?.slot' "the slot comes from the surface"

# ── layout wiring ────────────────────────────────────────────────────────────
want "$LAYOUT" 'function addPanel(' "SurfaceLayout has addPanel()"
want "$LAYOUT" 'function panel(type: string, slot: string)' "IPC can add a panel"
want "$LAYOUT" 'LayoutSchema.validate(' "panel writes are validated (bad slots refused)"
want "$LAYOUT" 'sameLayout\|JSON.stringify(next.surfaces)' "a refused add is reported as refused, not committed"
want "$LAYOUT" 'addPanel(type, slot' "IPC passes the slot through"
want "$SURFACES_QML" 'panelsFor(' "Surfaces renders layer panels"

echo ""
echo "surface_panel_test: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
