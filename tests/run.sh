#!/usr/bin/env bash
# Runs the headless tests. A script error anywhere counts as a failure, whatever the tests themselves said.
cd "$(dirname "${BASH_SOURCE[0]}")/.."
GODOT="${GODOT:-$HOME/.local/bin/godot}"
out="$(nice -n 19 ionice -c3 "$GODOT" --headless --audio-driver Dummy --path . -s tests/run.gd -- "$@" 2>&1)"; code=$?
echo "$out" | grep -v -e '^Godot Engine' -e '^$' | grep -E '^(ok|FAIL|   |[0-9]+ passed|SCRIPT ERROR|ERROR|WARNING)' | awk 'length($0) < 400'
if echo "$out" | grep -q -e 'SCRIPT ERROR' -e 'Parse Error'; then echo "SCRIPT ERRORS: failing the run"; exit 1; fi
exit $code
