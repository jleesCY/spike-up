#!/bin/bash
# Runs test.gd, its parts in parallel, each with its own data folder.
cd "$(dirname "$0")/.."
out=$(mktemp -d)
parts=(rules practice figures30 figures60 figures144 match1 match2 match4 match5 match7 serve show)
[ $# -gt 0 ] && parts=("$@")
export out
printf '%s\n' "${parts[@]}" | xargs -P "${JOBS:-$(($(nproc) / 2))}" -I{} bash -c '
	mkdir -p "$out/{}"
	step=; [ {} = practice ] && step="--fixed-fps 60"  # runs faster than real time
	SPARE_DATA=1 XDG_DATA_HOME="$out/{}" timeout 580 "${GODOT:-$HOME/.local/bin/godot}" --headless $step -s test.gd -- {} > "$out/{}.txt" 2>&1
	code=$?
	echo "{}: $([ $code = 0 ] && echo ok || echo "FAILED ($code)") in ${SECONDS}s"
	grep -E "FAIL|SCRIPT ERROR" -A2 "$out/{}.txt" | cut -c1-400 | head -12
	exit $code'
