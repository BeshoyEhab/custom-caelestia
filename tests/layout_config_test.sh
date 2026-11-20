#!/usr/bin/env bash
# LayoutConfig wiring: one global QVariantList of surfaces, registered like the
# other config subobjects. Structural only — the build and the shell start are
# the runtime gate.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG="$REPO_DIR/shell/plugin/src/Caelestia/Config"
HDR="$CFG/layoutconfig.hpp"
PASS=0
FAIL=0

pass() { echo -e "  \033[0;32mPASS\033[0m $1"; ((++PASS)); }
fail() { echo -e "  \033[0;31mFAIL\033[0m $1"; ((++FAIL)); }

[[ -f "$HDR" ]] && pass "layoutconfig.hpp exists" || fail "missing $HDR"

grep -q 'QML_ANONYMOUS' "$HDR" 2>/dev/null \
    && pass "LayoutConfig is an anonymous QML type" \
    || fail "LayoutConfig is not declared QML_ANONYMOUS"

grep -q 'CONFIG_GLOBAL_PROPERTY(QVariantList, surfaces' "$HDR" 2>/dev/null \
    && pass "surfaces is a global-only QVariantList" \
    || fail "surfaces is not a global-only QVariantList"

# A per-monitor layout would write the same list to every screen file.
grep -q 'CONFIG_PROPERTY(QVariantList, surfaces' "$HDR" 2>/dev/null \
    && fail "surfaces is per-monitor (must be global-only)" \
    || pass "surfaces is not per-monitor"

grep -q 'Q_MOC_INCLUDE("layoutconfig.hpp")' "$CFG/config.hpp" \
    && pass "config.hpp includes the header for moc" \
    || fail "config.hpp missing Q_MOC_INCLUDE for layoutconfig.hpp"

grep -q 'CONFIG_SUBOBJECT(LayoutConfig, layout)' "$CFG/config.hpp" \
    && pass "GlobalConfig exposes layout" \
    || fail "GlobalConfig does not expose layout"

grep -q '#include "layoutconfig.hpp"' "$CFG/config.cpp" \
    && pass "config.cpp includes layoutconfig.hpp" \
    || fail "config.cpp does not include layoutconfig.hpp"

CONSTRUCTED=$(grep -c 'm_layout(new LayoutConfig(this))' "$CFG/config.cpp")
[[ "$CONSTRUCTED" -eq 2 ]] \
    && pass "both GlobalConfig constructors create the subobject" \
    || fail "expected 2 LayoutConfig constructions, found $CONSTRUCTED"

grep -q 'layoutconfig.hpp' "$CFG/CMakeLists.txt" \
    && pass "layoutconfig.hpp is in the qml module sources" \
    || fail "layoutconfig.hpp missing from CMakeLists SOURCES"

echo ""
echo "layout_config_test: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
