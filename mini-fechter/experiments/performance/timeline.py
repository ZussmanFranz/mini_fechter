#!/usr/bin/env python3
"""Derive the separate, instrumented CPU experiment; never mix it into the main series."""
import argparse
import json
from collections import Counter
from itertools import accumulate
from pathlib import Path

from analyze import HZ, SAMPLE_TICKS, WARMUP, csv_text, derive, require

WINDOW_US = 50000


def process_windows(intervals, stamps):
    """Consecutive whole frames. Merge a short tail into the last full block."""
    boundaries = list(accumulate(intervals, initial=0))
    require(len(stamps) == len(boundaries) and stamps[0] > 0 and
            all(a < b for a, b in zip(stamps, stamps[1:])), "bad process clock")
    require(boundaries[-1] >= WINDOW_US, "short window")
    begin = 0
    for end in range(1, len(boundaries)):
        elapsed = boundaries[end] - boundaries[begin]
        remaining = boundaries[-1] - boundaries[end]
        if elapsed < WINDOW_US or 0 < remaining < WINDOW_US:
            continue
        cpu_ns = stamps[end] - stamps[begin]
        yield {
            "window_start_ms": boundaries[begin] / 1000,
            "window_end_ms": boundaries[end] / 1000,
            "process_cpu_pct": 100 * cpu_ns / (elapsed * 1000),
            "process_cpu_ns": cpu_ns,
            "frames": end - begin,
        }
        begin = end
    require(begin == len(intervals), "incomplete process timeline")


def timeline(raw, meta):
    trial = derive(raw, meta)  # includes the phase, schedule, timer and plan checks
    ticks, cpu = raw["tick_wall_us_cpu_ns"], raw["plan_cpu_ns"]
    require(len(ticks) == SAMPLE_TICKS and len(cpu) == trial["plans"] and
            all(type(value) is int and value > 0 for value in cpu), "missing CPU events")
    plan_ns, plan_us, counts = Counter(), Counter(), Counter()
    for (tick, _, us, _), ns in zip(raw["plans"], cpu):
        plan_ns[tick] += ns
        plan_us[tick] += us
        counts[tick] += 1
    origin = raw["started_monotonic_us"]
    last = origin - 1
    for tick, (at, ns) in enumerate(ticks, 1):
        require(last < at < raw["finished_monotonic_us"] and ns > 0 and
                0 <= plan_ns[tick] <= ns, "invalid physics CPU interval")
        yield {
            "tick": tick,
            "time_ms": (at - origin) / 1000,
            "plans": counts[tick],
            "planning_ms": plan_us[tick] / 1000,
            "planning_cpu_ms": plan_ns[tick] / 1e6,
            "physics_cpu_ms": ns / 1e6,
        }
        last = at


def analyze_profile(meta, runs):
    expected = {"actions": 8, "goals": 7, "vsync": False, "max_fps": 0, "physics_hz": HZ,
                "warmup_ticks": WARMUP, "sample_ticks": SAMPLE_TICKS, "trials": 1,
                "width": 1280, "height": 720, "renderer": "forward_plus", "display": "X11"}
    require(all(meta.get(k) == v for k, v in expected.items()), "bad profile metadata")
    require([(r["agents"], r["offset"], r["trial"]) for r in runs] ==
            [(n, offset, 1) for n in (5, 25) for offset in (1, 0)], "unexpected profile matrix")
    ticks, windows = [], []
    previous_end = 0
    for raw in runs:
        require(raw["started_monotonic_us"] > previous_end, "overlapping runs")
        previous_end = raw["finished_monotonic_us"]
        key = {field: raw[field] for field in ("agents", "offset", "trial")}
        rows = list(timeline(raw, meta))
        blocks = list(process_windows(raw["frame_us"], raw["frame_process_ns"]))
        require(sum(b["process_cpu_ns"] for b in blocks) >=
                sum(cpu for _, cpu in raw["tick_wall_us_cpu_ns"]), "inconsistent CPU totals")
        ticks.extend({**key, **r} for r in rows)
        windows.extend({**key, **b} for b in blocks)
    return ticks, windows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--check", action="store_true", help="verify CSVs without writing")
    args = parser.parse_args()
    base = args.directory
    with (base / "performance_cpu_trace.jsonl").open(encoding="utf-8") as src:
        meta, *runs = map(json.loads, src)
    ticks, windows = analyze_profile(meta, runs)
    files = {base / "performance_timeline.csv": csv_text(ticks),
             base / "performance_process_cpu.csv": csv_text(windows)}
    if not args.check:
        require(not any(p.exists() for p in files), "existing CSV; use --check or a new directory")
    for path, contents in files.items():
        if args.check:
            require(path.read_bytes() == contents.encode(), f"out of date: {path.name}")
        else:
            with path.open("x", encoding="utf-8", newline="") as stream:
                stream.write(contents)
    print(f"Verified {len(ticks)} ticks, {sum(t['plans'] for t in ticks)} plans, "
          f"{len(windows)} CPU windows, {sum(b['frames'] for b in windows)} frames")


if __name__ == "__main__":
    main()
