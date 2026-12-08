#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$DIR/.." && pwd)"

echo "==> Checking shell syntax"
bash -n "$REPO_ROOT/bin/aether-ctl" "$REPO_ROOT"/bin/lib/*.sh

echo "==> Running controller tests"
bash "$DIR/test_ctl.sh"

echo "==> Running Model.js & schema parity tests"
node "$DIR/test_model.mjs"

if command -v omarchy &>/dev/null; then
  echo "==> Running omarchy plugin validate"
  omarchy plugin validate "$REPO_ROOT"
fi

echo "==> All checks passed!"
