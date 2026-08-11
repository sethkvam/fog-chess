#!/usr/bin/env bash

# Shared Godot runtime contract for every launcher and test script.
FOG_CHESS_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$FOG_CHESS_SCRIPT_DIR/.." && pwd)"

FOG_CHESS_DEFAULT_GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
if [[ ! -x "$FOG_CHESS_DEFAULT_GODOT" && -x "/Applications/Godot_mono.app/Contents/MacOS/Godot" ]]; then
	FOG_CHESS_DEFAULT_GODOT="/Applications/Godot_mono.app/Contents/MacOS/Godot"
fi
GODOT_BIN="${GODOT_BIN:-$FOG_CHESS_DEFAULT_GODOT}"

if [[ ! -x "$GODOT_BIN" ]]; then
	echo "Fog Chess requires an executable Godot 4.7.1 binary. Set GODOT_BIN to its full path." >&2
	return 1
fi

FOG_CHESS_GODOT_VERSION="$("$GODOT_BIN" --version)"
case "$FOG_CHESS_GODOT_VERSION" in
	4.7.1.*)
		;;
	*)
		echo "Fog Chess is pinned to Godot 4.7.1; found $FOG_CHESS_GODOT_VERSION at $GODOT_BIN." >&2
		echo "Upgrade/downgrade the binary or deliberately update this repository's migration contract." >&2
		return 1
		;;
esac
