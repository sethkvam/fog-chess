#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "$0")" && pwd)/godot_env.sh"

usage() {
	cat <<'EOF'
Usage: scripts/capture_visual_baselines.sh [--check|--update]

Captures deterministic macOS/Godot 4.7.1 UI states. --check (the default)
compares perceptually downsampled renders with the checked-in reference PNGs.
--update explicitly replaces those references after a human visual review.

This is a local golden-image regression check, not certification of other GPUs,
display scaling modes, screen readers, or packaged builds.
EOF
}

mode="check"
case "${1:-}" in
	"") ;;
	--check) mode="check" ;;
	--update) mode="update" ;;
	--help|-h) usage; exit 0 ;;
	*) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
esac
if (($# > 1)); then
	echo "Unexpected extra arguments." >&2
	usage >&2
	exit 2
fi
if [[ "$(uname -s)" != "Darwin" ]]; then
	echo "Visual baselines are pinned to the macOS renderer; current platform is $(uname -s)." >&2
	exit 1
fi

baseline_dir="$PROJECT_DIR/tests/visual_baselines/macos-godot-4.7.1"
work_dir="$(mktemp -d /private/tmp/fog-visual-baselines.XXXXXX)"
cleanup() {
	rm -rf "$work_dir"
}
trap cleanup EXIT INT TERM

cases=(
	"menu:1280:800:1.0"
	"selected:1280:800:1.0"
	"dungeon:1280:800:1.0"
	"deathmatch:1280:800:1.0"
	"dungeon_compact:960:600:1.0"
	"deathmatch_scale_200:1280:800:2.0"
	"duck_break:1280:800:1.0"
	"duck_break_compact:960:600:1.0"
	"duck_break_scale_200:1280:800:2.0"
	"spectator:1280:800:1.0"
	"handoff:1280:800:1.0"
	"draw_offer:1280:800:1.0"
	"promotion:1280:800:1.0"
	"settings:1280:800:1.0"
	"compact:960:600:1.0"
	"wide_black:1600:900:1.0"
	"reduced_motion:1280:800:1.0"
	"ui_scale_150:1280:800:1.5"
	"ui_scale_200:1280:800:2.0"
	"how_to_play_scale_200:1280:800:2.0"
)

if [[ "$mode" == "update" ]]; then
	mkdir -p "$baseline_dir"
elif [[ ! -d "$baseline_dir" ]]; then
	echo "Missing visual baseline directory: $baseline_dir" >&2
	echo "Run scripts/capture_visual_baselines.sh --update, then visually review the generated PNGs." >&2
	exit 1
fi
for case_spec in "${cases[@]}"; do
	IFS=: read -r case_name width height scale <<<"$case_spec"
	capture_path="$work_dir/$case_name.png"
	baseline_path="$baseline_dir/$case_name.png"
	log_path="$work_dir/$case_name.log"
	comparison_args=("--case=$case_name" "--output=$capture_path" "--scale=$scale")
	if [[ "$mode" == "check" ]]; then
		if [[ ! -f "$baseline_path" ]]; then
			echo "Missing visual baseline: $baseline_path" >&2
			echo "Run scripts/capture_visual_baselines.sh --update, then visually review the changed PNGs." >&2
			exit 1
		fi
		comparison_args+=("--baseline=$baseline_path")
	fi

	if ! "$GODOT_BIN" --path "$PROJECT_DIR" --log-file "$log_path" \
		--display-driver macos --rendering-driver opengl3 --resolution "${width}x${height}" \
		--script res://tests/visual_regression_runner.gd -- "${comparison_args[@]}"; then
		echo "Visual capture failed for $case_name:" >&2
		rg "SCRIPT ERROR|Parse Error|Compile Error|VISUAL_BASELINE_(FAIL|METRIC)" "$log_path" >&2 || tail -n 100 "$log_path" >&2
		exit 1
	fi
	if rg -q "SCRIPT ERROR|Parse Error|Compile Error|Invalid call|Invalid access|String formatting error|^ERROR:|VISUAL_BASELINE_FAIL" "$log_path"; then
		rg "SCRIPT ERROR|Parse Error|Compile Error|Invalid call|Invalid access|String formatting error|^ERROR:|VISUAL_BASELINE_(FAIL|METRIC)" "$log_path" >&2
		exit 1
	fi
	if [[ "$mode" == "update" ]]; then
		cp "$capture_path" "$baseline_path"
	fi
	rg "^VISUAL_BASELINE_(METRIC|PASS):" "$log_path"
done

if [[ "$mode" == "update" ]]; then
	echo "VISUAL_BASELINES_UPDATED: $baseline_dir"
	echo "Review every changed PNG before accepting the update; --update does not certify appearance."
else
	echo "VISUAL_BASELINES_PASS: ${#cases[@]} cases"
fi
