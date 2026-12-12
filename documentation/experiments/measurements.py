"""Read the two complete measurement series; never infer missing observations."""
import csv
from collections import defaultdict
from math import fsum, isclose, isfinite
from statistics import fmean, variance

AGENTS = (1, 5, 12, 25)
PERFORMANCE = ("mean_planning_ms", "peak_planning_ms", "fps")
PROFILES = [f"{p}_{side}" for side in "ab" for p in ("aggression", "fear", "loyalty")]
COUNTS = ("alive", "plans", "survive_plans", "alive_ticks", "survive_ticks",
          "leaders", "leaders_alive", "escort_samples")
BATTLES = {("bravery", 0): 100, ("loyalty", 0): 100,
           **{("sensitivity", k): 5 for k in range(21)}}


def read_rows(path, fields, signed=()):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream)
        names = reader.fieldnames or []
        missing = set(fields).difference(names)
        if missing or len(set(names)) != len(names):
            raise ValueError(f"{path}: missing {sorted(missing)} or duplicate headers")
        for record in reader:
            if None in record or None in record.values():
                raise ValueError(f"{path}:{reader.line_num}: malformed row")
            try:
                for key, parse in fields.items():
                    value = parse(record[key])
                    if parse is not str and (not isfinite(value) or (value < 0 and key not in signed)):
                        raise ValueError(f"invalid {key}: {value}")
                    record[key] = value
            except ValueError as exc:
                raise ValueError(f"{path}:{reader.line_num}: {exc}") from exc
            yield record


def check_team(row, side):
    def get(key):
        return row[f"{key}_{side}"]

    alive = get("alive")
    if (alive > 6 or get("hp_pct") > 100.00001
            or (not alive and get("hp_pct") > 0)
            or not 0 <= get("survive_plans") <= get("plans") or not get("plans")
            or not 0 <= get("survive_ticks") <= get("alive_ticks") or not get("alive_ticks")
            or get("leaders_alive") > min(get("leaders"), alive)):
        raise ValueError(f"seed {row['seed']}: inconsistent counts for team {side}")
    if get("leaders") != 2 or not get("escort_samples"):
        raise ValueError(f"seed {row['seed']}: missing leader or escort data")


def expected_profile(case, step):
    if case == "bravery":
        return (1.5, 0.5, 1, 0.5, 1.5, 1)
    if case == "loyalty":
        return (1, 1, 1.5, 1, 1, 0.5)
    return (1 + 0.04 * step, 1 - 0.04 * step, 1, 1, 1, 1)


def check_starts(path, seeds):
    """Match the normal six spawn slots and recorded section assignments by seed."""
    coords = ("x_left", "x_right", "y_left", "y_right")
    fields = dict(seed=int, slot=int, leader_slot_left=int, leader_slot_right=int,
                  is_captain_left=int, is_captain_right=int, **dict.fromkeys(coords, float))
    starts = defaultdict(dict)
    for r in read_rows(path, fields, signed=coords):
        seed, slot = r["seed"], r["slot"]
        if seed not in seeds or not 1 <= slot <= 6 or slot in starts[seed]:
            raise ValueError(f"unknown or duplicate initial slot: {seed}, {slot}")
        if (not r["leader_slot_left"] == r["leader_slot_right"] == (1 if slot <= 3 else 4)
                or not r["is_captain_left"] == r["is_captain_right"] == int(slot == 1)):
            raise ValueError(f"wrong section or captain: {seed}, {slot}")
        if (r["x_right"] <= 0 or abs(r["x_left"] + r["x_right"]) > 0.001
                or abs(r["y_left"] - r["y_right"]) > 0.001):
            raise ValueError(f"asymmetric spawn: {seed}, {slot}")
        starts[seed][slot] = r["x_right"], r["y_right"]
    for seed in seeds:
        group = starts[seed]
        if len(group) != 6:
            raise ValueError(f"incomplete initial formation: {seed}")
        x0, y0 = group[1]
        if any(abs(x - x0 - 42 * (i - 1)) > 0.001 or abs(y - y0) > 0.001
               for i, (x, y) in group.items()):
            raise ValueError(f"unexpected column spacing: {seed}")


def read_battles(path):
    fields = dict(experiment=str, step=int, trial=int, seed=int, side_a=str,
                  winner=str, duration_s=float)
    fields.update(dict.fromkeys(PROFILES, float))
    for side in "ab":
        fields.update({f"{name}_{side}": int for name in COUNTS})
        fields[f"hp_pct_{side}"] = fields[f"escort_distance_sum_{side}"] = float

    groups = defaultdict(dict)
    seeds = set()
    for row in read_rows(path, fields):
        case, step, trial = row["experiment"], row["step"], row["trial"]
        key = (case, step)
        if not 1 <= trial <= BATTLES.get(key, 0) or trial in groups[key]:
            raise ValueError(f"unexpected or duplicate battle: {key}, trial {trial}")
        if row["seed"] in seeds:
            raise ValueError(f"duplicate seed: {row['seed']}")
        seeds.add(row["seed"])
        if row["side_a"] != ("left" if (trial + step) % 2 else "right"):
            raise ValueError(f"{key}, trial {trial}: inconsistent side")
        for side in "ab":
            check_team(row, side)
        expected = {(True, False): "a", (False, True): "b",
                    (False, False): "draw", (True, True): "timeout"}
        winner = expected[bool(row["alive_a"]), bool(row["alive_b"])]
        ticks = round(60 * row["duration_s"])
        if (row["winner"] != winner or not 1 <= ticks <= 3600
                or not isclose(row["duration_s"], ticks / 60, abs_tol=0.00000051)
                or max(row["alive_ticks_a"], row["alive_ticks_b"]) > ticks * 6):
            raise ValueError(f"{key}, trial {trial}: invalid outcome or duration")
        if winner == "timeout" and ticks != 3600:
            raise ValueError("inconsistent time limit")
        target = expected_profile(case, step)
        if not all(isclose(row[k], t, abs_tol=1e-5) for k, t in zip(PROFILES, target)):
            raise ValueError(f"unexpected profile: {key}")
        groups[key][trial] = row
    summary = {}
    for key, n in BATTLES.items():
        if len(groups[key]) != n:
            raise ValueError(f"{key}: expected {n} battles, got {len(groups[key])}")
        summary[key] = aggregate([groups[key][trial] for trial in range(1, n + 1)])
    check_starts(path.with_name("battles_starts.csv"), seeds)
    return summary


def team_statistics(rows, side):
    def total(field):
        return fsum(r[f"{field}_{side}"] for r in rows)

    def ratio(num, den, scale=100):
        denominator = total(den)
        return scale * total(num) / denominator if denominator else None

    n = len(rows)
    wins = [r for r in rows if r["winner"] == side]
    win_times = [r["duration_s"] for r in wins]
    losses = [6 - r[f"alive_{side}"] for r in rows]
    indicators = [int(r["winner"] == side) for r in rows]
    return dict(
        win_pct=100 * len(wins) / n,
        mean_alive_on_win=fmean(r[f"alive_{side}"] for r in wins) if wins else None,
        survive_plans_pct=ratio("survive_plans", "plans"),
        leader_survival_pct=ratio("leaders_alive", "leaders"),
        mean_escort_px=ratio("escort_distance_sum", "escort_samples", 1),
        loss_pct=100 * (6 * n - total("alive")) / (6 * n),
        hp_pct=total("hp_pct") / n,
        survive_time_pct=ratio("survive_ticks", "alive_ticks"),
        win_indicator_var=variance(indicators) if n > 1 else None,
        mean_win_s=fmean(win_times) if win_times else None,
        win_time_var_s2=variance(win_times) if len(win_times) > 1 else None,
        mean_losses=fmean(losses),
        losses_var=variance(losses) if n > 1 else None,
    )


def aggregate(rows):
    first = rows[0]
    outcomes = [r["winner"] for r in rows]
    teams = {side: team_statistics(rows, side) for side in "ab"}
    return dict(
        experiment=first["experiment"], step=first["step"], n=len(rows),
        **{key: first[key] for key in PROFILES},
        wins_a=outcomes.count("a"), wins_b=outcomes.count("b"),
        timeouts=outcomes.count("timeout"), draws=outcomes.count("draw"),
        mean_duration_s=fmean(r["duration_s"] for r in rows),
        **{f"{name}_{side}": teams[side][name] for name in teams["a"] for side in "ab"},
    )


def write_summary(path, summary):
    rows = list(summary.values())
    with path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def read_performance(path):
    fields = dict(offset=int, agents=int, trial=int, actions=int, goals=int,
                  **dict.fromkeys(PERFORMANCE, float))
    series = defaultdict(dict)
    for row in read_rows(path, fields):
        offset, agents, trial = row["offset"], row["agents"], row["trial"]
        key = (offset, agents)
        if (offset not in (0, 1) or agents not in AGENTS
                or not 1 <= trial <= 20 or trial in series[key]):
            raise ValueError(f"unexpected or duplicate measurement: {key}, trial {trial}")
        if (row["actions"], row["goals"]) != (8, 7):
            raise ValueError(f"unexpected planner configuration: {key}, trial {trial}")
        if row["fps"] <= 0 or not 0 < row["mean_planning_ms"] <= row["peak_planning_ms"]:
            raise ValueError(f"invalid FPS or planner timing: {key}, trial {trial}")
        series[key][trial] = row
    for offset in (0, 1):
        for agents in AGENTS:
            if len(series[offset, agents]) != 20:
                raise ValueError(f"expected 20 measurements: offset={offset}, agents={agents}")
    return series


def read_cpu(source):
    """Match the four per-tick CPU traces with real, contiguous process windows."""
    groups = {(offset, agents) for offset in (0, 1) for agents in (5, 25)}
    identity = dict(agents=int, offset=int, trial=int)
    tick_fields = dict(**identity, tick=int, time_ms=float, plans=int, planning_ms=float,
                       planning_cpu_ms=float, physics_cpu_ms=float)
    window_fields = dict(**identity, window_start_ms=float, window_end_ms=float,
                         process_cpu_pct=float, process_cpu_ns=int, frames=int)

    def series(filename, fields):
        streams = {key: [] for key in groups}
        for row in read_rows(source / filename, fields):
            key = row["offset"], row["agents"]
            if key not in streams or row["trial"] != 1:
                raise ValueError(f"{filename}: unexpected CPU series {key}")
            streams[key].append(row)
        return streams

    ticks = series("performance_timeline.csv", tick_fields)
    windows = series("performance_process_cpu.csv", window_fields)
    for key in groups:
        points = ticks[key]
        if [p["tick"] for p in points] != list(range(1, 131)):
            raise ValueError(f"missing or reordered CPU ticks: {key}")
        if sum(p["plans"] for p in points) != 10 * key[1]:
            raise ValueError(f"different planner workload: {key}")
        previous = -1
        for p in points:
            if (p["time_ms"] <= previous or p["plans"] > key[1]
                    or p["planning_cpu_ms"] > p["physics_cpu_ms"] + 0.001
                    or bool(p["plans"]) != bool(p["planning_cpu_ms"])):
                raise ValueError(f"inconsistent CPU sample: {key}, tick {p['tick']}")
            previous = p["time_ms"]
        end = 0
        for interval in windows[key]:
            start = interval["window_start_ms"]
            if (abs(start - end) > 0.00001
                    or interval["window_end_ms"] - start < 49.999):
                raise ValueError(f"gap, overlap or short process window: {key}")
            end = interval["window_end_ms"]
            pct = interval["process_cpu_ns"] / ((end - start) * 10000)
            if not interval["frames"] or not isclose(pct, interval["process_cpu_pct"], abs_tol=1e-5):
                raise ValueError(f"inconsistent process CPU units: {key}")
        if not windows[key] or end < previous:
            raise ValueError(f"incomplete process trace: {key}")
    return ticks, windows
