#!/usr/bin/env bash
# The Layout singleton: screenless config reads, a single write path, read IPC.
# The behavioural gate is the round-trip in Task 3 step 4 (deploy, detach,
# restart, read back); this suite pins the structure that makes it possible.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILE="$REPO_DIR/shell/modules/surfaces/Layout.qml"
PASS=0
FAIL=0

pass() { echo -e "  \033[0;32mPASS\033[0m $1"; ((++PASS)); }
fail() { echo -e "  \033[0;31mFAIL\033[0m $1"; ((++FAIL)); }

[[ -f "$FILE" ]] && pass "Layout.qml exists" || fail "missing $FILE"

grep -q '^pragma Singleton' "$FILE" 2>/dev/null \
    && pass "Layout is a singleton" \
    || fail "Layout.qml is not a singleton"

grep -q 'GlobalConfig.layout.surfaces' "$FILE" 2>/dev/null \
    && pass "reads the global layout config" \
    || fail "does not read GlobalConfig.layout.surfaces"

grep -q 'import Caelestia.Config' "$FILE" 2>/dev/null \
    && pass "imports the config module" \
    || fail "missing import Caelestia.Config (GlobalConfig is undefined without it)"

BARE=$(grep -nE '(^|[^A-Za-z0-9_.])Config\.' "$FILE" | wc -l)
[[ "$BARE" -eq 0 ]] \
    && pass "no bare Config.* (screenless singleton)" \
    || fail "$BARE bare Config.* read(s); use GlobalConfig"

grep -q 'LayoutSchema.fromBarEntries(GlobalConfig.bar.entries, Registry.REGIONS' "$FILE" 2>/dev/null \
    && pass "migrates from bar entries in memory" \
    || fail "missing LayoutSchema.fromBarEntries(GlobalConfig.bar.entries, Registry.REGIONS"

# One write path, and it validates before writing.
WRITES=$(grep -c 'GlobalConfig.layout.surfaces =' "$FILE" 2>/dev/null || true)
[[ "$WRITES" -eq 1 ]] \
    && pass "exactly one persisted write" \
    || fail "expected 1 assignment to GlobalConfig.layout.surfaces, found $WRITES"

grep -q 'function commit(' "$FILE" 2>/dev/null \
    && pass "commit() owns the write" \
    || fail "no commit() function"

grep -q 'LayoutSchema.validate(' "$FILE" 2>/dev/null \
    && pass "commit validates the schema" \
    || fail "commit does not call LayoutSchema.validate"

grep -q 'Registry.validateItems(' "$FILE" 2>/dev/null \
    && pass "commit validates widget items" \
    || fail "commit does not call Registry.validateItems"

COMMITS=$(grep -c 'commit(' "$FILE" 2>/dev/null || true)
[[ "$COMMITS" -ge 5 ]] \
    && pass "mutators delegate to commit ($COMMITS call sites)" \
    || fail "expected >=5 commit() call sites, found $COMMITS"

grep -q 'target: "layout"' "$FILE" 2>/dev/null \
    && pass "IpcHandler target is layout" \
    || fail "no IpcHandler with target \"layout\""

grep -q 'function validate()' "$FILE" 2>/dev/null \
    && pass "IPC exposes validate()" \
    || fail "IPC does not expose validate()"

grep -q 'Repeater' "$FILE" 2>/dev/null \
    && fail "Layout.qml renders with a Repeater (should be data only)" \
    || pass "no Repeater in the data singleton"

# QML singletons are lazy: without one binding the `layout` IPC target never
# registers and `ipc call layout list` answers "Target not found".
grep -q 'Layout\.layout' "$REPO_DIR/shell/shell.qml" 2>/dev/null \
    && pass "shell.qml forces the Layout singleton to exist" \
    || fail "shell.qml never references Layout, so its IPC target is not registered"

echo ""
echo "layout_service_test: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
