#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

usage() {
	cat <<'EOF'
Usage: scripts/export_local.sh [--debug|--release] [--output /absolute/or/project-relative/path.app]

Builds an unsigned, unnotarized macOS app with the Godot 4.7.1 "macOS" preset.
The default is a release build at builds/macos/Fog Chess.app.

This is a local packaging check only. Distribution still requires an owned bundle
identifier, Developer ID signing, hardened-runtime/entitlement review, notarization,
Gatekeeper verification on a clean Mac, and the Steam release process.
EOF
}

build_mode="release"
output_path="$PROJECT_DIR/builds/macos/Fog Chess.app"
while (($# > 0)); do
	case "$1" in
		--debug)
			build_mode="debug"
			shift
			;;
		--release)
			build_mode="release"
			shift
			;;
		--output)
			if (($# < 2)); then
				echo "--output requires a path." >&2
				exit 2
			fi
			output_path="$2"
			shift 2
			;;
		--help|-h)
			usage
			exit 0
			;;
		*)
			echo "Unknown option: $1" >&2
			usage >&2
			exit 2
			;;
	esac
done

if [[ "$output_path" != /* ]]; then
	output_path="$PROJECT_DIR/$output_path"
fi
if [[ "$output_path" != *.app ]]; then
	echo "The macOS export path must end in .app: $output_path" >&2
	exit 2
fi
if [[ ! -f "$PROJECT_DIR/export_presets.cfg" ]]; then
	echo "Missing export_presets.cfg; cannot perform the macOS packaging check." >&2
	exit 1
fi

template_root="$HOME/Library/Application Support/Godot/export_templates"
# Official builds report 4.7.1.stable..., while template directories normally
# use 4.7.1.stable. Accept any matching 4.7.1 directory and let Godot verify it.
template_dir=""
if [[ -d "$template_root" ]]; then
	for candidate in "$template_root"/4.7.1*; do
		if [[ -d "$candidate" ]]; then
			template_dir="$candidate"
			break
		fi
	done
fi
if [[ -z "$template_dir" ]]; then
	echo "Missing Godot 4.7.1 export templates under: $template_root" >&2
	echo "Install the official 4.7.1 templates from Godot: Editor > Manage Export Templates." >&2
	echo "No app was built. Signing and notarization were not attempted." >&2
	exit 1
fi

output_parent="$(dirname "$output_path")"
mkdir -p "$output_parent"
log_file="$(mktemp /private/tmp/fog-chess-export.XXXXXX.log)"
cleanup() {
	rm -f "$log_file"
}
trap cleanup EXIT INT TERM

export_flag="--export-release"
if [[ "$build_mode" == "debug" ]]; then
	export_flag="--export-debug"
fi

echo "Building unsigned $build_mode macOS app with $FOG_CHESS_GODOT_VERSION..."
if ! "$GODOT_BIN" --headless --path "$PROJECT_DIR" --log-file "$log_file" \
	"$export_flag" "macOS" "$output_path"; then
	echo "Godot export failed. Relevant output:" >&2
	rg "ERROR|WARNING|failed|template|export" "$log_file" >&2 || tail -n 80 "$log_file" >&2
	exit 1
fi
if rg -q "SCRIPT ERROR|Parse Error|Compile Error|Export failed" "$log_file"; then
	rg "SCRIPT ERROR|Parse Error|Compile Error|Export failed" "$log_file" >&2
	exit 1
fi
if [[ ! -d "$output_path" || ! -x "$output_path/Contents/MacOS/Fog Chess" ]]; then
	echo "Godot returned success, but the expected app executable is missing: $output_path" >&2
	exit 1
fi

echo "EXPORT_LOCAL_PASS: $output_path"
echo "Boundary: unsigned and unnotarized; do not treat this artifact as release-certified."
