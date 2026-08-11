#!/usr/bin/env bash
set -euo pipefail

FOG_CHESS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$FOG_CHESS_ROOT/scripts/godot_env.sh"

exec "$GODOT_BIN" --path "$PROJECT_DIR" "$@"
