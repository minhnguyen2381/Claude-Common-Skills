#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Probe with --version: on Windows "python3" may be a Microsoft Store stub that is on PATH but cannot run.
PYTHON=
for candidate in python3 python; do
  if command -v "$candidate" >/dev/null 2>&1 && "$candidate" --version >/dev/null 2>&1; then
    PYTHON=$candidate
    break
  fi
done
if [ -z "$PYTHON" ]; then
  echo 'Python 3 is required for skill evaluation tooling' >&2
  exit 2
fi
exec "$PYTHON" "$ROOT/skill_eval.py" score "$@"
