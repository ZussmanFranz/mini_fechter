"""Read the two complete measurement series; never infer missing observations."""
import csv
from collections import defaultdict
from math import fsum, isclose, isfinite
from statistics import fmean

AGENTS = (1, 5, 12, 25)
PERFORMANCE = ("mean_planning_ms", "peak_planning_ms", "fps")
PROFILES = [f"{p}_{side}" for side in "ab" for p in ("aggression", "fear", "loyalty")]
COUNTS = ("alive", "plans", "survive_plans", "alive_ticks", "survive_ticks",
          "leaders", "leaders_alive", "escort_samples")
BATTLES = {("bravery", 0): 100, ("loyalty", 0): 100,
           **{("sensitivity", k): 5 for k in range(21)}}


def read_rows(path, fields):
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
                    if parse is not str and (not isfinite(value) or value < 0):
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
    if row["experiment"] == "loyalty":
        if get("leaders") != 2 or not get("escort_samples"):
            raise ValueError(f"seed {row['seed']}: missing leader or escort data")
    elif get("leaders") or get("escort_samples") or get("escort_distance_sum"):
        raise ValueError(f"seed {row['seed']}: unexpected escort data")


def read_battles(path):
    fields = dict(experiment=str, step=int, trial=int, seed=int, side_a=str,
                  winner=str, duration_s=float)
    fields.update(dict.fromkeys(PROFILES, float))
    for side in "ab":
        fields.update({f"{name}_{side}": int for name in COUNTS})
        fields[f"hp_pct_{side}"] = fields[f"escort_distance_sum_{side}"] = float

    groups = defaultdict(dict)
    seeds = set()
    timeout_at = set()
    longest = 0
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
        if (row["winner"] != winner or ticks <= 0
                or not isclose(row["duration_s"], ticks / 60, abs_tol=0.00000051)
                or max(row["alive_ticks_a"], row["alive_ticks_b"]) > ticks * 6):
            raise ValueError(f"{key}, trial {trial}: invalid outcome or duration")
        longest = max(longest, row["duration_s"])
        if winner == "timeout":
            timeout_at.add(row["duration_s"])
        aa, fa, la, ab, fb, lb = (row[k] for k in PROFILES)
        if case == "bravery" and not (aa > ab and fa < fb and la == lb):
            raise ValueError("invalid bravery comparison")
        if case == "loyalty" and not (aa == ab and fa == fb and la > lb):
            raise ValueError("invalid loyalty comparison")
        if case == "sensitivity":
            target = (1 + 0.04 * step, 1 - 0.04 * step, 1, 1, 1, 1)
            if not all(isclose(row[k], t, abs_tol=1e-5) for k, t in zip(PROFILES, target)):
                raise ValueError(f"unexpected profile at step {step}")
        prior = next(iter(groups[key].values()), None)
        if prior and any(prior[k] != row[k] for k in PROFILES):
            raise ValueError(f"{key}: profile changed between trials")
        groups[key][trial] = row
    if timeout_at and timeout_at != {longest}:
        raise ValueError("inconsistent time limit")
    summary = {}
    for key, n in BATTLES.items():
        if len(groups[key]) != n:
            raise ValueError(f"{key}: expected {n} battles, got {len(groups[key])}")
        summary[key] = aggregate([groups[key][trial] for trial in range(1, n + 1)])
    return summary


def team_statistics(rows, side):
    def total(field):
        return fsum(r[f"{field}_{side}"] for r in rows)

    def ratio(num, den, scale=100):
        denominator = total(den)
        return scale * total(num) / denominator if denominator else None

    n = len(rows)
    victories = [r[f"alive_{side}"] for r in rows if r["winner"] == side]
    return dict(
        win_pct=100 * len(victories) / n,
        mean_alive_on_win=fmean(victories) if victories else None,
        survive_plans_pct=ratio("survive_plans", "plans"),
        leader_survival_pct=ratio("leaders_alive", "leaders"),
        mean_escort_px=ratio("escort_distance_sum", "escort_samples", 1),
        loss_pct=100 * (6 * n - total("alive")) / (6 * n),
        hp_pct=total("hp_pct") / n,
        survive_time_pct=ratio("survive_ticks", "alive_ticks"),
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
