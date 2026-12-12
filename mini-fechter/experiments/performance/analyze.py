#!/usr/bin/env python3
"""Verify the rendered GOAP experiment, then derive trial and group CSVs (stdlib only)."""
import argparse
import csv
import io
import json
import math
import statistics
from collections import Counter
from pathlib import Path

SIZES = (1, 5, 12, 25)
TRIALS = 20
HZ = 60
SAMPLE_TICKS = 130
WARMUP = 26
PERIOD = 13  # Observed with a 0.2 s countdown and the game's 60 Hz simulation.
BATCH = SAMPLE_TICKS // PERIOD


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def p95_ms(intervals):
    """Nearest rank; do not average two adjacent frames."""
    return sorted(intervals)[math.ceil(len(intervals) * 0.95) - 1] / 1000


def derive(raw, meta):
    """One row per window: timings are in microseconds on input."""
    n, trial, offset = (raw[name] for name in ("agents", "trial", "offset"))
    require(raw["seed"] == 420000 + trial * 100 + n, "unexpected seed")
    phases = raw["phase_us"]
    require(len(phases) == n and all(type(p) is int and 0 <= p <= 200000 for p in phases),
            "invalid initial phase")
    require(bool(any(phases)) == bool(offset), "phase does not match variant")
    require(raw["warmup"] >= WARMUP and raw["render_ticks"] >= SAMPLE_TICKS,
            "incomplete physics window")
    intervals = raw["frame_us"]
    require(len(intervals) == raw["frames"] > 0 and
            all(type(t) is int and t > 0 for t in intervals), "frame count or interval")
    wall = raw["finished_monotonic_us"] - raw["started_monotonic_us"]
    require(sum(intervals) == wall, "frame intervals do not span the measured window")
    require(wall >= 0.9 * raw["render_ticks"] * 1000000 / HZ, "not a real-time run")

    # A two-step order is expected. Check each sample, not just its aggregate mean.
    plans = raw["plans"]
    require(len(plans) == n * BATCH, "unequal planner workload")
    schedule = [[] for _ in range(n)]
    tick_us, tick_load = Counter(), Counter()
    for tick, index, us, nodes in plans:
        require(all(type(v) is int for v in (tick, index, us, nodes)) and
                0 <= index < n and 1 <= tick <= SAMPLE_TICKS and us > 0 and nodes == 2,
                "invalid planner event")
        schedule[index].append(tick)
        tick_us[tick] += us
        tick_load[tick] += 1
    for phase, ticks in zip(phases, schedule):
        # The recorded initial delay was rounded to the nearest microsecond.
        starts = {max(1, math.ceil((phase + err) * HZ / 1e6)) for err in (-0.5, 0.5)}
        first = {(start - raw["warmup"] - 1) % PERIOD + 1 for start in starts}
        require(len(ticks) == BATCH and ticks[0] in first and
                all(b - a == PERIOD for a, b in zip(ticks, ticks[1:])), "unexpected phase or cadence")
    planning_us = sum(tick_us.values())
    require(planning_us < wall, "planner totals exceed elapsed time")
    return {
        "offset": offset, "agents": n, "trial": trial,
        "mean_planning_ms": planning_us / len(plans) / 1000,
        "fps": len(intervals) * 1e6 / wall,
        "mean_nodes": statistics.mean(event[3] for event in plans),
        "actions": meta["actions"], "goals": meta["goals"], "plans": len(plans),
        "p95_frame_ms": p95_ms(intervals), "max_frame_ms": max(intervals) / 1000,
        "peak_planning_ms": max(tick_us.values()) / 1000,
        "peak_concurrent_plans": max(tick_load.values()), "frames": len(intervals),
        "over_budget_frames": sum(t * HZ > 1000000 for t in intervals),
        "wall_us": wall, "planning_us": planning_us, "seed": raw["seed"],
        "warmup_ticks": raw["warmup"], "render_ticks": raw["render_ticks"],
    }


def analyze(meta, runs, pilot=False):
    repeats = 1 if pilot else TRIALS
    expected = {"actions": 8, "goals": 7, "vsync": False, "max_fps": 0, "physics_hz": HZ,
                "warmup_ticks": WARMUP, "sample_ticks": SAMPLE_TICKS, "trials": repeats,
                "width": 1280, "height": 720, "renderer": "forward_plus", "display": "X11"}
    require(all(meta.get(k) == v for k, v in expected.items()), "invalid experiment metadata")
    order = [(trial, SIZES[(pos + trial - 1) % len(SIZES)], (trial + i) % 2)
             for trial in range(1, repeats + 1) for pos in range(len(SIZES)) for i in range(2)]
    require([(r["trial"], r["agents"], r["offset"]) for r in runs] == order,
            "incomplete, duplicate or reordered trial matrix")
    trials = []
    end = 0
    for raw in runs:
        require(raw["started_monotonic_us"] > end, "overlapping measurement windows")
        end = raw["finished_monotonic_us"]
        try:
            trials.append(derive(raw, meta))
        except ValueError as exc:
            raise ValueError(f"trial={raw['trial']} agents={raw['agents']} "
                             f"offset={raw['offset']}: {exc}") from exc
    groups = []
    for offset in (1, 0):
        for n in SIZES:
            rows = [r for r in trials if r["offset"] == offset and r["agents"] == n]
            frames = [t for r in runs if r["offset"] == offset and r["agents"] == n
                      for t in r["frame_us"]]
            groups.append({
                "offset": offset, "agents": n, "trials": len(rows),
                "actions": meta["actions"], "goals": meta["goals"],
                **{k: statistics.mean(r[k] for r in rows) for k in (
                    "mean_nodes", "mean_planning_ms", "fps", "peak_planning_ms",
                    "peak_concurrent_plans")},
                "min_trial_fps": min(r["fps"] for r in rows),
                "pooled_p95_frame_ms": p95_ms(frames),
                "max_frame_ms": max(frames) / 1000,
                **{k: sum(r[k] for r in rows) for k in ("plans", "frames", "over_budget_frames")},
            })
    return trials, groups


def csv_text(rows):
    out = io.StringIO(newline="")
    writer = csv.DictWriter(out, fieldnames=list(rows[0]), lineterminator="\n")
    writer.writeheader()
    for row in rows:
        writer.writerow({k: f"{v:.9f}" if isinstance(v, float) else v for k, v in row.items()})
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="directory with performance_trace.jsonl")
    parser.add_argument("--pilot", action="store_true", help="validate only the eight-run smoke test")
    parser.add_argument("--check", action="store_true", help="require existing CSVs to match exactly")
    args = parser.parse_args()
    base = args.directory
    with (base / "performance_trace.jsonl").open(encoding="utf-8") as src:
        meta, *runs = map(json.loads, src)
    trials, groups = analyze(meta, runs, pilot=args.pilot)
    if not args.pilot:
        files = {base / "performance.csv": csv_text(trials),
                 base / "performance_summary.csv": csv_text(groups)}
        if not args.check:
            require(not any(p.exists() for p in files), "existing CSV; use --check or a new directory")
        for path, contents in files.items():
            if args.check:
                require(path.read_bytes() == contents.encode(), f"out of date: {path.name}")
            else:
                with path.open("x", encoding="utf-8", newline="") as stream:
                    stream.write(contents)
    print(f"Verified {len(trials)} windows, {sum(r['plans'] for r in trials)} plans, "
          f"{sum(r['frames'] for r in trials)} rendered frames")
    print(csv_text(groups), end="")


if __name__ == "__main__":
    main()
