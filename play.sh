#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GODOT_BIN=""
if [ -x "$HOME/.local/bin/godot" ]; then
  GODOT_BIN="$HOME/.local/bin/godot"
elif command -v godot >/dev/null 2>&1; then
  GODOT_BIN="$(command -v godot)"
elif command -v godot4 >/dev/null 2>&1; then
  GODOT_BIN="$(command -v godot4)"
else
  echo "Godot 4 not found. Install Godot 4.8+ or place the binary at ~/.local/bin/godot"
  exit 1
fi

echo "Launching WINGSHOT (Godot 4 Forward+)..."
exec "$GODOT_BIN" --path "$DIR" "$@"
