#!/usr/bin/env bash
# PopoverBroker: the open/close state machine and hover timing live in one
# reusable object, so a window or panel surface can own a popover too. The
# behavioural gate is the frame path staying identical (Task 6 step 4).
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$REPO_DIR/shell"
SURFACES="$SHELL_DIR/modules/surfaces"
POPS="$SHELL_DIR/modules/bar/popouts"
BROKER="$SURFACES/PopoverBroker.qml"
BAR="$SHELL_DIR/modules/bar/Bar.qml"
WRAPPER="$POPS/Wrapper.qml"
CONTENT="$POPS/Content.qml"
PASS=0
FAIL=0

pass() { echo -e "  \033[0;32mPASS\033[0m $1"; ((++PASS)); }
fail() { echo -e "  \033[0;31mFAIL\033[0m $1"; ((++FAIL)); }

[[ -f "$BROKER" ]] && pass "PopoverBroker.qml exists" || fail "missing $BROKER"

for fn in request commitPending closeSoon cancelPending close detach; do
    grep -q "function $fn(" "$BROKER" 2>/dev/null \
        && pass "broker has $fn()" \
        || fail "broker has no $fn()"
done

grep -q 'property int hoverDelay: 150' "$BROKER" 2>/dev/null \
    && pass "broker owns the 150ms hover delay" \
    || fail "broker does not own hoverDelay"

grep -q 'signal detachRequested(mode: string)' "$BROKER" 2>/dev/null \
    && pass "broker keeps the detach signal" \
    || fail "broker lost detachRequested"

[[ ! -e "$POPS/PopoutState.qml" ]] \
    && pass "PopoutState.qml is gone" \
    || fail "PopoutState.qml still exists (state must live in the broker)"

grep -q 'PopoverBroker {' "$WRAPPER" 2>/dev/null \
    && pass "Wrapper instantiates the broker" \
    || fail "Wrapper does not instantiate the broker"
grep -q 'PopoutState' "$WRAPPER" 2>/dev/null \
    && fail "Wrapper still references PopoutState" \
    || pass "Wrapper has no PopoutState reference"
grep -q 'property alias currentCenter: popoutState.currentCenter' "$WRAPPER" 2>/dev/null \
    && pass "Wrapper forwards currentCenter from the broker" \
    || fail "Wrapper does not forward currentCenter"
grep -q 'registerBroker(' "$WRAPPER" 2>/dev/null \
    && pass "Wrapper registers its broker" \
    || fail "Wrapper does not register its broker"
grep -q 'readonly property alias popovers: popoutState' "$WRAPPER" 2>/dev/null \
    && pass "Wrapper exposes the broker as popovers" \
    || fail "Wrapper does not expose the broker as popovers"

grep -q 'popoutOpenTimer' "$BAR" 2>/dev/null \
    && fail "Bar.qml still owns popoutOpenTimer" \
    || pass "the open timer moved out of Bar.qml"
grep -q 'pendingPopoutName' "$BAR" 2>/dev/null \
    && fail "Bar.qml still owns pendingPopoutName" \
    || pass "pending state moved out of Bar.qml"
grep -q 'popovers.request(' "$BAR" 2>/dev/null \
    && pass "Bar.qml debounces through the broker" \
    || fail "Bar.qml does not call popovers.request("

# `popovers` must be a declared property of Bar. Unqualified identifiers only
# resolve against the file's own scope, so a bare `popovers.request(...)` with
# no declaration is a ReferenceError at hover time — invisible to every
# structural check above, and the reason the first Task 6 runtime pass found no
# popover opening at all.
grep -q 'property PopoverBroker popovers: popouts.popovers' "$BAR" 2>/dev/null \
    && pass "Bar declares popovers from the wrapper's broker" \
    || fail "Bar uses popovers without declaring it (ReferenceError on hover)"
grep -q 'popoutState' "$BAR" 2>/dev/null \
    && fail "Bar references the broker's id from another file" \
    || pass "Bar does not reach for the wrapper's internal id"

grep -q 'required property PopoverBroker popouts' "$CONTENT" 2>/dev/null \
    && pass "Content takes a PopoverBroker" \
    || fail "Content does not take a PopoverBroker"
grep -q 'import qs.modules.surfaces' "$CONTENT" 2>/dev/null \
    && pass "Content imports the surfaces module" \
    || fail "Content does not import qs.modules.surfaces"

# Every popout component receives the broker by type, so they all must know it.
for f in TrayMenu WorkspacePreview WirelessPassword AudioPopout ActiveWindow Bluetooth Network; do
    file="$POPS/$f.qml"
    [[ -f "$file" ]] || continue
    grep -q 'required property PopoverBroker popouts' "$file" \
        && pass "$f takes a PopoverBroker" \
        || fail "$f still takes PopoutState"
    grep -q 'import qs.modules.surfaces' "$file" \
        || fail "$f does not import qs.modules.surfaces"
done

grep -q 'function registerBroker(' "$SURFACES/SurfaceLayout.qml" 2>/dev/null \
    && pass "SurfaceLayout registers brokers" \
    || fail "SurfaceLayout has no registerBroker("
grep -q 'function unregisterBroker(' "$SURFACES/SurfaceLayout.qml" 2>/dev/null \
    && pass "SurfaceLayout unregisters brokers" \
    || fail "SurfaceLayout has no unregisterBroker("
grep -q 'function popover(' "$SURFACES/SurfaceLayout.qml" 2>/dev/null \
    && pass "SurfaceLayout exposes popover()" \
    || fail "SurfaceLayout has no popover()"
grep -q 'broker.openNamed(' "$SURFACES/SurfaceLayout.qml" 2>/dev/null \
    && pass "IPC opens through the broker" \
    || fail "IPC does not open through the broker"
grep -q 'function popoverOn(' "$SURFACES/SurfaceLayout.qml" 2>/dev/null \
    && pass "IPC can target one surface" \
    || fail "IPC has no popoverOn("
grep -q 'function popoverState(' "$SURFACES/SurfaceLayout.qml" 2>/dev/null \
    && pass "IPC reports the broker state" \
    || fail "IPC has no popoverState()"

# A closed popover must not keep painting. `hasCurrent` alone left the content
# active (the renderer keys off `currentName`), which produced a popover stuck
# at the top of the screen after the bar unloaded under a fast pointer exit.
grep -q 'root.currentName = ""' "$BROKER" 2>/dev/null \
    && pass "close() clears the open popover name" \
    || fail "close() leaves currentName set (content stays active)"
grep -q 'onTriggered: root.close()' "$BROKER" 2>/dev/null \
    && pass "the close timer closes through close()" \
    || fail "the close timer bypasses close()"
grep -q 'popoutState.close()' "$WRAPPER" 2>/dev/null \
    && pass "Wrapper.close() goes through the broker" \
    || fail "Wrapper.close() bypasses the broker"

BARWRAPPER="$SHELL_DIR/modules/bar/BarWrapper.qml"
grep -q 'root.popouts.close()' "$BARWRAPPER" 2>/dev/null \
    && pass "the bar closes its popover when it hides" \
    || fail "the bar can hide with a popover still open"
grep -q 'popouts.cancelPending()' "$BARWRAPPER" 2>/dev/null \
    && pass "cancelPendingPopout reaches the broker" \
    || fail "BarWrapper still calls the removed Bar.cancelPendingPopout()"
! grep -q 'item as Bar)?.cancelPendingPopout()' "$BARWRAPPER" 2>/dev/null \
    && pass "the removed Bar method is not called" \
    || fail "BarWrapper calls a method Bar.qml no longer defines"
grep -q 'function cancelPending(): void' "$WRAPPER" 2>/dev/null \
    && pass "the popout wrapper forwards cancelPending()" \
    || fail "the popout wrapper has no cancelPending()"

CLIPWRAPPER="$POPS/ClipWrapper.qml"
grep -q 'lastCenter' "$CLIPWRAPPER" 2>/dev/null \
    && pass "ClipWrapper freezes the anchor while closing" \
    || fail "ClipWrapper re-anchors a closing popover to a dead item"
grep -q 'root.center' "$CLIPWRAPPER" 2>/dev/null \
    && pass "ClipWrapper positions from the frozen centre" \
    || fail "ClipWrapper still reads currentCenter directly"

echo ""
echo "popover_broker_test: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
