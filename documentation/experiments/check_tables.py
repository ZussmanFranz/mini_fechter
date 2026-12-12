"""Recompute the six experimental thesis tables from measured CSVs. No third-party dependencies."""

import argparse
import csv
import math
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
from statistics import fmean, variance

HERE = Path(__file__).resolve().parent
CHAPTERS = HERE.parent / "thesis" / "chapters"


def read_csv(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream)
        if not reader.fieldnames or len(set(reader.fieldnames)) != len(reader.fieldnames):
            raise ValueError(f"{path.name}: missing or duplicate column names")
        records = list(reader)
        if any(None in r or None in r.values() for r in records):
            raise ValueError(f"{path.name}: wrong field count")
        return records


def number(value, decimals=2):
    if value is None:
        return "--"  # Missing conditional mean (0 wins) or sample variance (<2 wins).
    if not math.isfinite(value):
        raise ValueError(f"Non-finite measurement: {value}")
    # Remove sub-nanosecond floating-point noise before rounding for print.
    exact = Decimal(str(round(value, 9)))
    return str(exact.quantize(Decimal(1).scaleb(-decimals), rounding=ROUND_HALF_UP)).replace(".", ",")


def mean(rows, field):
    return fmean(float(row[field]) for row in rows)


def performance_rows(records, summaries, offset):
    for agents in (1, 5, 12, 25):
        rows = [r for r in records if int(r["agents"]) == agents and int(r["offset"]) == offset]
        if sorted(int(r["trial"]) for r in rows) != list(range(1, 21)):
            raise ValueError(f"Expected trials 1..20 for {agents=}, {offset=}")
        if any((int(r["actions"]), int(r["goals"])) != (8, 7) for r in rows):
            raise ValueError("Unexpected action or goal count")
        summary, = [r for r in summaries if int(r["agents"]) == agents and int(r["offset"]) == offset]
        metrics = ("mean_nodes", "mean_planning_ms", "peak_planning_ms", "fps")
        if int(summary["trials"]) != len(rows) or any(
            not math.isclose(mean(rows, key), float(summary[key]), abs_tol=1e-8) for key in metrics
        ):
            raise ValueError(f"Stale summary for {agents=}, {offset=}")
        yield [str(agents), "8 / 7", number(mean(rows, "mean_nodes")),
               number(mean(rows, "mean_planning_ms"), 3), number(mean(rows, "peak_planning_ms"), 3),
               number(mean(rows, "fps"), 1), number(float(summary["pooled_p95_frame_ms"]))]


def count(rows, outcome):
    return sum(row["winner"] == outcome for row in rows)


def percentage(rows, num, den):
    return 100 * sum(int(r[num]) for r in rows) / sum(int(r[den]) for r in rows)


def comparison_rows(rows, loyalty):
    wins = [count(rows, side) for side in "ab"]
    alive = []
    for side in "ab":
        won = [r for r in rows if r["winner"] == side]
        alive.append(number(mean(won, f"alive_{side}") if won else None))
    yield ["Zwycięstwa (liczba i odsetek)", *(f"{w} ({w}\\%)" for w in wins)]
    yield ["Średnia liczba ocalałych po zwycięstwie", *alive]
    if loyalty:
        yield [r"Przeżywalność liderów [\%]", *(
            number(percentage(rows, f"leaders_alive_{s}", f"leaders_{s}")) for s in "ab")]
        yield ["Średnia odległość od lidera [px]", *(
            number(sum(float(r[f"escort_distance_sum_{s}"]) for r in rows)
                   / sum(int(r[f"escort_samples_{s}"]) for r in rows)) for s in "ab")]
    else:
        yield [r"Udział planów \texttt{Survive} [\%]", *(
            number(percentage(rows, f"survive_plans_{s}", f"plans_{s}")) for s in "ab")]
    yield ["Średni czas starcia [s]", r"\multicolumn{2}{c|}{" + number(mean(rows, "duration_s")) + "}"]
    ties = f"{count(rows, 'timeout')} / {count(rows, 'draw')}"
    yield ["Limit czasu / obustronna eliminacja [liczba]", r"\multicolumn{2}{c|}{" + ties + "}"]


def sweep_rows(groups):
    for k in range(0, 21, 5):
        rows = groups["sensitivity", k]
        profile = " / ".join(number(float(rows[0][key])) for key in ("aggression_a", "fear_a"))
        lost = " / ".join(number(100 * (6 - mean(rows, f"alive_{s}")) / 6, 1) for s in "ab")
        hp = " / ".join(number(mean(rows, f"hp_pct_{s}"), 1) for s in "ab")
        yield [str(k), profile, str(20 * count(rows, "a")), lost, hp,
               number(percentage(rows, "survive_ticks_a", "alive_ticks_a")),
               number(mean(rows, "duration_s"))]


def step_metrics(rows):
    """Indicator and loss count use every trial; a duration only enters on an A win."""
    indicators = [int(row["winner"] == "a") for row in rows]
    losses = [6 - int(row["alive_a"]) for row in rows]
    times = [float(row["duration_s"]) for row in rows if row["winner"] == "a"]
    return (variance(indicators), fmean(times) if times else None,
            variance(times) if len(times) >= 2 else None, fmean(losses), variance(losses))


def variance_rows(groups):
    for k in range(21):
        rows = groups["sensitivity", k]
        wins = count(rows, "a")
        yield [str(k), f"{wins} / {count(rows, 'b')}",
               f"{count(rows, 'timeout')} / {count(rows, 'draw')}",
               str(20 * wins), *(number(x) for x in step_metrics(rows))]


def check_starts(records, expected_seeds):
    """Check actual spawn order, roles and mirrored columns, not only the requested preset."""
    slots = {}
    for row in records:
        seed, slot = int(row["seed"]), int(row["slot"])
        group = slots.setdefault(seed, {})
        if seed not in expected_seeds or not 1 <= slot <= 6 or slot in group:
            raise ValueError(f"Unknown or duplicate starting slot: {seed=}, {slot=}")
        for side in ("left", "right"):
            leader = int(row["leader_slot_" + side])
            captain = int(row["is_captain_" + side])
            if leader != (1 if slot <= 3 else 4) or captain != int(slot == 1):
                raise ValueError(f"Unexpected leader or captain: {seed=}, {slot=}, {side=}")
        a, b = float(row["x_left"]), float(row["x_right"])
        y, z = float(row["y_left"]), float(row["y_right"])
        if not (a == -b and y == z and abs(y) <= 40.0001 and 0 < b <= 282.0001):
            raise ValueError(f"Unexpected starting coordinates: {seed=}, {slot=}")
        group[slot] = (b, z)
    if set(slots) != expected_seeds:
        raise ValueError("Missing or unexpected starts")
    for seed, group in slots.items():
        if len(group) != 6:
            raise ValueError(f"Incomplete formation: {seed=}")
        x, y = group[1]
        if not 51.9999 <= x <= 72.0001 or any(
            abs(pos[0] - x - 42 * (slot - 1)) > 0.0001 or abs(pos[1] - y) > 0.0001
            for slot, pos in group.items()
        ):
            raise ValueError(f"Incorrect spacing or order: {seed=}")


def check_battle(row, group):
    series, k = group
    profiles = {
        "bravery": (1.5, 0.5, 1, 0.5, 1.5, 1),
        "loyalty": (1, 1, 1.5, 1, 1, 0.5),
        "sensitivity": (1 + 0.04 * k, 1 - 0.04 * k, 1, 1, 1, 1),
    }
    parameters = [float(row[f"{p}_{side}"]) for side in "ab" for p in ("aggression", "fear", "loyalty")]
    if not all(math.isclose(x, y, abs_tol=1e-8) for x, y in zip(parameters, profiles[series])):
        raise ValueError(f"Unexpected profile for {series}, step {k}")
    expected_side = "left" if (k + int(row["trial"])) % 2 else "right"
    if row["side_a"] != expected_side:
        raise ValueError(f"Unexpected orientation for seed {row['seed']}")
    for side in "ab":
        if int(row[f"leaders_{side}"]) != 2 or int(row[f"escort_samples_{side}"]) <= 0:
            raise ValueError(f"Missing squads for seed {row['seed']}")
    a, b = int(row["alive_a"]), int(row["alive_b"])
    outcome = {(True, False): "a", (False, True): "b", (False, False): "draw", (True, True): "timeout"}
    time = float(row["duration_s"])
    if (not 0 <= a <= 6 or not 0 <= b <= 6 or row["winner"] != outcome[a > 0, b > 0]
            or not 0 < time <= 60 or (row["winner"] == "timeout" and time != 60)):
        raise ValueError(f"Invalid outcome or duration for seed {row['seed']}")


def tables():
    performance = read_csv(HERE / "performance.csv")
    summaries = read_csv(HERE / "performance_summary.csv")
    if len(performance) != 160 or len(summaries) != 8:
        raise ValueError("Expected 160 performance trials")
    yield 6, "wyniki_fps", performance_rows(performance, summaries, 1)
    yield 6, "wyniki_fps_no_offset", performance_rows(performance, summaries, 0)
    groups = {("bravery", 0): [], ("loyalty", 0): [], **{("sensitivity", k): [] for k in range(21)}}
    seeds = set()
    for row in read_csv(HERE / "battles.csv"):
        key = row["experiment"], int(row["step"])
        seed = int(row["seed"])
        if seed in seeds:
            raise ValueError(f"Duplicate battle seed {seed}")
        seeds.add(seed)
        check_battle(row, key)
        groups[key].append(row)
    check_starts(read_csv(HERE / "battles_starts.csv"), seeds)
    for (name, step), rows in groups.items():
        n = 5 if name == "sensitivity" else 100
        if sorted(int(r["trial"]) for r in rows) != list(range(1, n + 1)):
            raise ValueError(f"Expected trials 1..{n} for {name}, step {step}")
    yield 7, "exp_bravery", comparison_rows(groups["bravery", 0], False)
    yield 7, "exp_loyalty", comparison_rows(groups["loyalty", 0], True)
    yield 7, "exp_sensitivity", sweep_rows(groups)
    yield 7, "exp_variance", variance_rows(groups)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--print-rows", action="store_true", help="print LaTeX rows instead of comparing")
    args = parser.parse_args()
    # Validate all inputs before printing any rows, even in --print-rows mode.
    output = [(chapter, name, [" & ".join(row) + r" \\ \hline" for row in rows])
              for chapter, name, rows in tables()]
    for chapter, name, expected in output:
        if args.print_rows:
            print(f"% tab:{name}", *expected, sep="\n        ")
            continue
        source, = CHAPTERS.glob(f"{chapter}_*.tex")
        _, block = source.read_text(encoding="utf-8").split(r"\label{tab:" + name + "}")
        body, _ = block.split(r"\end{tabularx}", 1)
        actual = [line.strip() for line in body.splitlines() if "&" in line][1:]  # omit the header
        if actual != expected:
            raise SystemExit(f"{source.name}: stale table {name}; compare with --print-rows")
        print(f"OK tab:{name}: {len(actual)} rows")


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError, ZeroDivisionError) as error:
        raise SystemExit(f"Cannot verify tables: {error}") from None
