#!/usr/bin/env bash
# Guards the Hyprland config against drifting away from the shell.
#
# The config carries a lot of inherited End-4 / Caelestia-upstream wiring that
# looked alive but pointed at names that no longer exist (quickshell:* layer
# namespaces, quickshell:lock, quickshell:overviewWorkspacesToggle). This suite
# pins the parts that must match the fork:
#   - every `caelestia:<name>` global dispatched from hyprland/ exists as a
#     GlobalShortcut/CustomShortcut in shell/modules
#   - no dead `quickshell:*` names remain
#   - the idle lock targets the shell lock and keeps hyprlock as a fallback
#   - hyprlock has a tracked, complete colour file (it used to be a stale
#     matugen snapshot that only existed on one machine)
#   - every Lua config parses
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HYPR="$REPO_DIR/hyprland/.config/hypr"
MODULES="$REPO_DIR/shell/modules"
FAIL=0

ok() { echo "  PASS $1"; }
bad() { echo "  FAIL $1"; FAIL=1; }

echo "═══ hyprland_config ═══"

# ── 1. Lua syntax ────────────────────────────────────────────────────────────
if command -v luac >/dev/null 2>&1; then
    bad_syntax=0
    while IFS= read -r -d '' f; do
        if ! luac -p "$f" 2>/dev/null; then
            bad "lua syntax: ${f#"$HYPR"/}"
            bad_syntax=1
        fi
    done < <(find "$HYPR" -name '*.lua' -print0)
    [[ $bad_syntax -eq 0 ]] && ok "all hyprland Lua files parse"
else
    echo "  SKIP lua syntax (luac not installed)"
fi

# ── 2. Dispatched shell globals must exist ───────────────────────────────────
while IFS= read -r name; do
    [[ -z "$name" ]] && continue
    if grep -rq "name: \"$name\"" "$MODULES"; then
        ok "global caelestia:$name is registered"
    else
        bad "caelestia:$name is dispatched but no shortcut registers it"
    fi
done < <(grep -rho 'caelestia:[A-Za-z]*' "$HYPR" | sed 's/^caelestia://' | sort -u)

# ── 3. No dead quickshell:* names ────────────────────────────────────────────
if grep -rq 'quickshell:' "$HYPR"; then
    bad "dead quickshell:* references remain:"
    grep -rn 'quickshell:' "$HYPR" | sed 's/^/       /' | head -5
else
    ok "no dead quickshell:* references"
fi

# ── 4. Idle lock: shell first, hyprlock fallback ─────────────────────────────
if grep -q 'caelestia:lock' "$HYPR/hypridle.conf"; then
    ok "hypridle dispatches caelestia:lock"
else
    bad "hypridle does not dispatch caelestia:lock"
fi
if grep -q 'hyprlock' "$HYPR/hypridle.conf"; then
    ok "hyprlock kept as lock fallback"
else
    bad "hyprlock fallback missing from hypridle.conf"
fi

# ── 5. Tracked hyprlock colours ──────────────────────────────────────────────
COLOURS="$HYPR/hyprlock/colors.conf"
if [[ -f "$COLOURS" ]]; then
    missing=0
    for v in text_color entry_background_color entry_border_color entry_color \
             font_family font_family_clock; do
        grep -q "^\$$v = " "$COLOURS" || { bad "hyprlock/colors.conf missing \$$v"; missing=1; }
    done
    [[ $missing -eq 0 ]] && ok "hyprlock/colors.conf defines every variable hyprlock.conf uses"
else
    bad "hyprlock/colors.conf is not tracked (hyprlock fallback would fail to start)"
fi

# ── 5b. hyprlock helper scripts must stay executable ─────────────────────────
for s in status.sh check-capslock.sh; do
    if [[ -x "$HYPR/hyprlock/$s" ]]; then
        ok "hyprlock/$s is executable"
    else
        bad "hyprlock/$s is not executable (hyprlock's cmd[] runs it directly)"
    fi
done

# ── 6. Workspace overview gesture targets the fork ───────────────────────────
if grep -q 'caelestia:workspaceOverview' "$HYPR/hyprland/general.lua"; then
    ok "gesture dispatches caelestia:workspaceOverview"
else
    bad "workspace overview gesture does not dispatch caelestia:workspaceOverview"
fi

exit "$FAIL"
