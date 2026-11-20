#!/usr/bin/env bash
# Wrapper so the node-based layout schema suite runs from tests/run.sh.
set -euo pipefail
exec node "$(dirname "${BASH_SOURCE[0]}")/layout_schema_test.js"
