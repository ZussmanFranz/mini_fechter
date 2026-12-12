#!/usr/bin/env bash
# Run from any directory. Never replace earlier data.
set -euo pipefail
if (( $# < 1 || $# > 2 )) || [[ $# == 2 && $2 != --pilot ]]; then
    echo "Usage: $0 NEW_OUTPUT_DIRECTORY [--pilot]" >&2
    exit 2
fi
here=$(cd -- "$(dirname -- "$0")" && pwd)
project=$(cd -- "$here/../.." && pwd)
mkdir -- "$1"
out=$(cd -- "$1" && pwd)
scene_args=("$out/performance_trace.jsonl")
analysis_args=("$out")
if [[ ${2-} == --pilot ]]; then
    scene_args+=(pilot)
    analysis_args+=(--pilot)
fi

# These logical CPUs are four physical cores with SMT on the measurement host.
# Override CPUSET and LVP_ICD to reproduce on another Linux host.
cpus=${CPUSET:-4-7,12-15}
icd=${LVP_ICD:-/usr/share/vulkan/icd.d/lvp_icd.json}
[[ -r "$icd" ]] || { echo "Missing Vulkan driver: $icd" >&2; exit 1; }
taskset -c "$cpus" godot --headless --path "$project" --import
timeout 15m env LP_NUM_THREADS=3 VK_DRIVER_FILES="$icd" taskset -c "$cpus" \
    xvfb-run -a -s '-screen 0 1280x720x24 -nolisten tcp' \
    godot --path "$project" --display-driver x11 --audio-driver Dummy \
    --rendering-method forward_plus --rendering-driver vulkan --windowed \
    --resolution 1280x720 --disable-vsync --max-fps 0 \
    res://experiments/performance/benchmark.tscn -- "${scene_args[@]}"
python3 "$here/analyze.py" "${analysis_args[@]}"
