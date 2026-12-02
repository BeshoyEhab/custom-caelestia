#!/usr/bin/env bash
# Window surfaces: a widget can live in a real floating toplevel, hosted by the
# same row host the panels use, with the same host contract the dock provides.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$REPO_DIR/shell"
SURFACES="$SHELL_DIR/modules/surfaces"
WIN="$SURFACES/WindowSurface.qml"
SURFACES_QML="$SURFACES/Surfaces.qml"
LAYOUT="$SURFACES/SurfaceLayout.qml"
HYPR="$SHELL_DIR/services/Hypr.qml"
CW="$SHELL_DIR/modules/drawers/ContentWindow.qml"
ROOT="$SHELL_DIR/shell.qml"
RULES="$REPO_DIR/hyprland/.config/hypr/hyprland/rules.lua"
PASS=0
FAIL=0

pass() { echo -e "  \033[0;32mPASS\033[0m $1"; ((++PASS)); }
fail() { echo -e "  \033[0;31mFAIL\033[0m $1"; ((++FAIL)); }

has() { grep -q "$2" "$1" 2>/dev/null; }
want() { # file, pattern, message
    has "$1" "$2" && pass "$3" || fail "$3"
}
deny() {
    has "$1" "$2" && fail "$3" || pass "$3"
}

[[ -f "$WIN" ]] && pass "WindowSurface.qml exists" || fail "missing $WIN"
[[ -f "$SURFACES_QML" ]] && pass "Surfaces.qml exists" || fail "missing $SURFACES_QML"

# ── the surface itself ────────────────────────────────────────────────────────
want "$WIN" 'FloatingWindow {' "WindowSurface is a floating toplevel"
want "$WIN" 'title: "caelestia-window:" + surface.id' "window title names the surface id"
want "$WIN" 'visible: surface.enabled !== false' "enabled drives visibility"
want "$WIN" 'SurfaceLayout.show(surface.id, false)' "closing the window persists enabled=false"
want "$WIN" 'SurfaceLayout.registerBroker(win.surface.id, broker)' "the window registers its broker"
want "$WIN" 'SurfaceLayout.unregisterBroker(win.surface.id)' "the window unregisters its broker"
want "$WIN" 'WidgetRowHost {' "the window hosts a row of widgets"
want "$WIN" 'hostContext: win' "the window root is the widget host context"
want "$WIN" 'ClipRect {' "the toplevel is clipped to a rounded shape"
want "$WIN" 'surfaceFormat.opaque: false' "the toplevel is not opaque"

# Host contract: every one of these is read by at least one widget at creation.
for prop in 'screen' 'visibilities' 'fullscreen' 'activeWindowMaxHeight' 'popovers'; do
    want "$WIN" "$prop" "host contract exposes $prop"
done
want "$WIN" 'DrawerVisibilities' "visibilities come from the attached object"
want "$WIN" 'Hypr.isFullscreenOn(win.screen)' "fullscreen comes from the service"
want "$WIN" 'wantsFocus' "focus is decided by registry capabilities, not widget ids"
want "$WIN" 'requestActivate()' "a focus-wanting widget activates the window"
deny "$WIN" 'itemId ===\|entryId ===\|surface.items\[0\]' "no widget-id branching in the host"

# ── the screen model ─────────────────────────────────────────────────────────
want "$SURFACES_QML" 'Variants {' "Surfaces fans out with Variants"
want "$SURFACES_QML" 'model: Screens.screens' "Surfaces iterates real screens"
# Variants, not ScriptModel+Repeater: ScriptModel is a plain QAbstractListModel
# with no delegate, and a Repeater cannot parent a toplevel.
want "$SURFACES_QML" 'model: SurfaceLayout.windowsFor(' "Surfaces reads windows from the layout"
want "$SURFACES_QML" 'WindowSurface {' "Surfaces instantiates WindowSurface"
want "$ROOT" 'Surfaces {}' "shell.qml instantiates Surfaces"

# ── the service ──────────────────────────────────────────────────────────────
want "$HYPR" 'function isFullscreenOn(' "Hypr gains isFullscreenOn(screen)"
want "$CW" 'Hypr.isFullscreenOn(screen)' "ContentWindow uses the shared fullscreen check"
deny "$CW" 'workspaces.values.find(ws => ws.name === specialName)' "ContentWindow no longer inlines the check"

# A window surface must not replace the frame's entry in the global
# visibilities map: every shortcut toggles that object, and the window is
# short-lived, so the map would point at a dead object.
deny "$WIN" 'Visibilities.load' "a window does not register global visibilities"

VIS="$SHELL_DIR/services/Visibilities.qml"
want "$VIS" 'screens.set(screen.name' "visibilities are keyed by screen name"
want "$VIS" 'screens.get(monitor.name)' "the lookup uses the monitor name"
want "$VIS" 'values.length === 1' "a single loaded screen is the startup fallback"
deny "$VIS" 'screens.set(Hypr.monitorFor' "the map is not keyed by a transient monitor object"

# ── layout verbs ─────────────────────────────────────────────────────────────
want "$LAYOUT" 'function addWindow(' "SurfaceLayout has addWindow()"
want "$LAYOUT" 'LayoutSchema.addWindow(' "addWindow goes through the schema"
want "$LAYOUT" 'function window(type: string)' "IPC can add a window by widget type"
want "$LAYOUT" 'function enable(id: string' "IPC can re-enable a surface"
want "$LAYOUT" 'function remove(id: string' "IPC can remove a surface"

# ── the window rule ──────────────────────────────────────────────────────────
want "$RULES" 'title = "\^(caelestia-window:.+)\$"' "rules.lua matches our window titles"
want "$RULES" 'caelestia-window:.+).*float = true' "our windows float"
want "$RULES" 'caelestia-window:.+).*center = true' "our windows are centred"

echo ""
echo "surface_window_test: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
