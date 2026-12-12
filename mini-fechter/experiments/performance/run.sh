#!/usr/bin/env bash
# Run from any directory. Never replace earlier data.
set -euo pipefail
if (( $# < 1 || $# > 2 )) || [[ $# == 2 && $2 != --pilot && $2 != --profile ]]; then
    echo "Usage: $0 NEW_OUTPUT_DIRECTORY [--pilot|--profile]" >&2
    exit 2
fi
here=$(cd -- "$(dirname -- "$0")" && pwd)
project=$(cd -- "$here/../.." && pwd)
mkdir -- "$1"
out=$(cd -- "$1" && pwd)
scene_args=("$out/performance_trace.jsonl")
analysis_args=("$out")
analyzer=analyze.py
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
if [[ ${2-} == --profile ]]; then
    # Keep both the ABI header and the binary in the ignored, local import cache.
    [[ $(uname -m) == x86_64 ]] || { echo "Requires Linux x86_64." >&2; exit 1; }
    build="$project/.godot/performance-cpu"
    mkdir -p -- "$build"
    (cd -- "$build" && godot --headless --dump-gdextension-interface)
    cc -std=c11 -O2 -Wall -Wextra -Werror -fPIC -shared -I "$build" \
        "$here/cpu_clock.c" -o "$build/clock.so"
    cat > "$build/clock.gdextension" <<'CONFIG'
[configuration]
entry_symbol = "planning_clock_init"
compatibility_minimum = "4.7"
reloadable = false

[libraries]
linux.x86_64 = "res://.godot/performance-cpu/clock.so"
CONFIG
    scene_args=("$out/performance_cpu_trace.jsonl" profile)
    analyzer=timeline.py
fi
timeout 15m env LP_NUM_THREADS=3 VK_DRIVER_FILES="$icd" taskset -c "$cpus" \
    xvfb-run -a -s '-screen 0 1280x720x24 -nolisten tcp' \
    godot --path "$project" --display-driver x11 --audio-driver Dummy \
    --rendering-method forward_plus --rendering-driver vulkan --windowed \
    --resolution 1280x720 --disable-vsync --max-fps 0 \
    res://experiments/performance/benchmark.tscn -- "${scene_args[@]}"
python3 -B "$here/$analyzer" "${analysis_args[@]}"
