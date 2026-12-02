#!/usr/bin/env bash
# Structural gate for commits ported from upstream. Each assertion is tied to a
# specific fix; deleting the fix must fail the suite.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$REPO_DIR/shell"
PASS=0
FAIL=0

pass() { echo -e "  \033[0;32mPASS\033[0m $1"; ((++PASS)); }
fail() { echo -e "  \033[0;31mFAIL\033[0m $1"; ((++FAIL)); }

DASH="$SHELL_DIR/modules/dashboard/Content.qml"

grep -qF 'Math.min(root.dashState.currentTab, repeater.count - 1)' "$DASH" \
    && pass "dashboard tab index is clamped to the tab count" \
    || fail "dashboard tab index is not clamped (upstream fd630ffe)"

grep -qF 'dashboardTabs.length > 0 ? view.implicitWidth' "$DASH" \
    && pass "dashboard width collapses to zero with no tabs" \
    || fail "dashboard width is not guarded for zero tabs (upstream fd630ffe)"

grep -qF 'root.dashState.currentTab = Math.max(0, count - 1)' "$DASH" \
    && pass "dashboard clamps the stored tab on count change" \
    || fail "dashboard does not clamp the stored tab on count change (upstream fd630ffe)"

BT_POPOUT="$SHELL_DIR/modules/bar/popouts/Bluetooth.qml"
BT_PAIRING="$SHELL_DIR/modules/nexus/pages/bluetooth/BluetoothPairing.qml"

grep -qF '(!a.deviceName - !b.deviceName)' "$BT_POPOUT" \
    && pass "bluetooth popout sorts self-named devices first" \
    || fail "bluetooth popout does not sort unnamed devices last (upstream 72f60b1d)"

grep -qF '(!a.deviceName - !b.deviceName)' "$BT_PAIRING" \
    && pass "pairing list sorts self-named devices first" \
    || fail "pairing list does not sort unnamed devices last (upstream cb43fc71)"

grep -qF 'devices.reduce((total, d) => total + d.connected, 0)' "$BT_POPOUT" \
    && pass "bluetooth popout counts connected devices without an allocation" \
    || fail "bluetooth popout still filters for the connected count (upstream 72f60b1d)"

PAM="$SHELL_DIR/modules/lock/Pam.qml"

grep -qF 'event.key === Qt.Key_U' "$PAM" \
    && pass "lock screen clears the password with Ctrl+U" \
    || fail "lock screen ignores Ctrl+U (upstream 48b323fa)"

NOTIFS="$SHELL_DIR/services/Notifs.qml"

grep -qF 'name: "toggleDnd"' "$NOTIFS" \
    && pass "notifications expose a toggleDnd shortcut" \
    || fail "no toggleDnd shortcut (upstream be553a69)"

grep -qF 'onPressed: root.dnd = !root.dnd' "$NOTIFS" \
    && pass "toggleDnd writes the same flag as the IPC handler" \
    || fail "toggleDnd writes a different flag than the IPC handler"

# This fork has no I18n module: a verbatim upstream hunk containing `Tr.` would
# fail at load ("Tr is not defined") and take the whole shell down. The five
# files below are where a port could reintroduce it.
TR_HITS=$(grep -nE -e 'Tr\.tr\b|Tr\.trN\b|Tr\.trCtx\b|Tr\.formatDateTime\b|Tr\.locale\b' \
    "$DASH" "$BT_POPOUT" "$BT_PAIRING" "$PAM" "$NOTIFS" 2>/dev/null || true)
if [[ -n "$TR_HITS" ]]; then
    fail "ported QML references Tr, which this fork does not have (shell will not load)"
    echo "$TR_HITS" | head -3 | sed 's/^/      /'
else
    pass "ported files use qsTr, not the upstream-only Tr API"
fi

echo ""
echo "upstream_ports_test: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]

# ── e2d12b9c: utilities width while the sidebar is open ─────────────────────
UTIL_WRAPPER="$SHELL_DIR/modules/utilities/Wrapper.qml"
grep -qF 'property real utilLerp: showUtils ? 0 : 1' "$UTIL_WRAPPER" \
    && pass "utilities keep their width while the sidebar is open" \
    || fail "utilities lerp to zero width when the sidebar is already open (upstream e2d12b9c)"
grep -qF 'Math.min(sidebarLerp, Math.max(0, utilLerp))' "$UTIL_WRAPPER" \
    && pass "the utilities width lerp is clamped to the sidebar progress" \
    || fail "the utilities width lerp is not clamped (upstream e2d12b9c)"

# ── 6e6577dd: release completed nmcli processes ────────────────────────────
NMCLI="$SHELL_DIR/services/Nmcli.qml"
grep -qF 'proc.destroy();' "$NMCLI" \
    && pass "nmcli releases each completed process" \
    || fail "nmcli keeps completed processes alive (upstream 6e6577dd)"
perl -0777 -ne 'exit(/processFinished\(\);\s*proc\.destroy\(\);/?0:1)' "$NMCLI" \
    && pass "nmcli emits processFinished before destroying the process" \
    || fail "nmcli destroys the process before emitting processFinished (upstream 6e6577dd)"

# ── 284d111f: pin LANGUAGE for nmcli and VPN ───────────────────────────────
[[ $(grep -cF 'LANGUAGE: "C.UTF-8"' "$NMCLI") -eq 2 ]] \
    && pass "nmcli processes pin LANGUAGE" \
    || fail "nmcli processes inherit the user LANGUAGE (upstream 284d111f)"
grep -qF 'LANGUAGE: "C.UTF-8"' "$SHELL_DIR/services/VPN.qml" \
    && pass "the VPN process pins LANGUAGE" \
    || fail "the VPN process inherits the user LANGUAGE (upstream 284d111f)"

# ── fb870e26: bluetooth uses `paired` ──────────────────────────────────────
BT_PAGE="$SHELL_DIR/modules/nexus/pages/BluetoothPage.qml"
BT_INFO="$SHELL_DIR/modules/nexus/pages/bluetooth/BtDeviceInfo.qml"
BT_PAIRING="$SHELL_DIR/modules/nexus/pages/bluetooth/BluetoothPairing.qml"

grep -qF 'device.modelData.paired' "$BT_POPOUT" \
    && pass "the bluetooth popout shows disconnect for paired devices" \
    || fail "the bluetooth popout checks a non-existent bonded property (upstream fb870e26)"
grep -qF 'd.paired || (d.connected && !d.pairing)' "$BT_PAGE" \
    && pass "the saved list keeps connected, not-yet-paired devices" \
    || fail "the saved list filters on a non-existent bonded property (upstream fb870e26)"
grep -qF '!d.paired' "$BT_PAIRING" \
    && pass "the pairing list excludes paired devices" \
    || fail "the pairing list filters on a non-existent bonded property (upstream fb870e26)"
grep -qF 'device.paired' "$BT_INFO" \
    && pass "device info reports the paired state" \
    || fail "device info checks a non-existent bonded property (upstream fb870e26)"
! grep -qF 'bonded' "$BT_POPOUT" "$BT_PAGE" "$BT_INFO" "$BT_PAIRING" \
    && pass "no fork QML references the removed bonded property" \
    || fail "a fork QML file still references bonded"

# ── 1e44367c: suppress the title animation on distant changes ──────────────
AW="$SHELL_DIR/modules/bar/components/ActiveWindow.qml"
grep -qF 'function levenshteinGreaterThan(' "$AW" \
    && pass "the active window measures title distance" \
    || fail "the active window animates every title change (upstream 1e44367c)"
grep -qF 'root.animateTitleChange = root.levenshteinGreaterThan(root.current.text, elidedText, 2)' "$AW" \
    && pass "the active window disables the animation for distant titles" \
    || fail "the title distance is not applied (upstream 1e44367c)"
grep -qF 'enabled: root.animateTitleChange && root.animationsReady' "$AW" \
    && pass "the title opacity animation honours the distance guard" \
    || fail "the title opacity animation ignores the distance guard"

# ── a1cceed4: PAM messages come from the signal, not English text ──────────
grep -qF 'onPamMessage:' "$PAM" \
    && pass "lock messages come from the PAM signal" \
    || fail "lock messages still match English text (upstream a1cceed4)"
grep -qF '!responseRequired && message' "$PAM" \
    && pass "prompt messages are not shown as lock errors" \
    || fail "PAM prompt messages leak into the lock message (upstream a1cceed4)"
grep -qF 'pam.passwordErrorMessage' "$SHELL_DIR/modules/lock/center/StateMessage.qml" \
    && pass "the lock screen shows the PAM error string" \
    || fail "the lock screen ignores PAM errors (upstream a1cceed4)"
! grep -qF 'startsWith("The account is locked")' "$PAM" \
    && pass "the English lockout matcher is gone" \
    || fail "the English lockout matcher is still present"

# ── 374d3ce3: idle monitors honour the inhibit toggle ──────────────────────
grep -qF '!IdleInhibitor.enabled' "$SHELL_DIR/modules/IdleMonitors.qml" \
    && pass "the idle inhibitor disables idle monitors" \
    || fail "the idle inhibitor toggle is ignored by IdleMonitors (upstream 374d3ce3)"

# ── 7188d480: visualiser centre gap ────────────────────────────────────────
VB_HPP="$SHELL_DIR/plugin/src/Caelestia/Internal/visualiserbars.hpp"
VB_CPP="$SHELL_DIR/plugin/src/Caelestia/Internal/visualiserbars.cpp"
BGC="$SHELL_DIR/plugin/src/Caelestia/Config/backgroundconfig.hpp"
VIS="$SHELL_DIR/modules/background/Visualiser.qml"

grep -qF 'CONFIG_PROPERTY(qreal, centerGap, 0.2)' "$BGC" \
    && pass "the visualiser default keeps the 0.4/0.6 split" \
    || fail "centerGap is missing or has a non-neutral default (upstream 7188d480)"
grep -qF 'Q_PROPERTY(qreal centerGap' "$VB_HPP" \
    && pass "VisualiserBars exposes centerGap" \
    || fail "VisualiserBars has no centerGap property (upstream 7188d480)"
grep -qF 'const qreal sideWidth = w * (1.0 - m_centerGap) / 2.0;' "$VB_CPP" \
    && pass "the side width uses the configured gap" \
    || fail "the side width is still hardcoded at 0.4 (upstream 7188d480)"
grep -qF 'centerGap: Config.background.visualiser.centerGap' "$VIS" \
    && pass "the visualiser passes the configured gap" \
    || fail "the visualiser does not pass centerGap (upstream 7188d480)"

# ── 7188d480, fork half: the gap is reachable from the settings app ─────────
grep -qF 'Config.background.visualiser.centerGap = v * 0.8' "$SHELL_DIR/modules/nexus/pages/WallpaperAndStyle.qml" \
    && pass "Nexus exposes the visualiser centre gap" \
    || fail "the centre gap is config-only, with no setting in Nexus"
