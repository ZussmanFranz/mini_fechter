"""Statistical and layout checks. No simulated measurements are saved here."""
import unittest
from io import StringIO
from pathlib import Path
from unittest.mock import patch

from measurements import check_starts, read_battles, read_cpu, read_performance, team_statistics
from plot_results import Figure, smooth, wilson


class StatisticsTests(unittest.TestCase):
    def test_counts_are_pooled_not_averaged_as_percentages(self):
        def counts(winner, alive, plans, guard, ticks, defense):
            return dict(winner=winner, duration_s=12, alive_a=alive, plans_a=plans, survive_plans_a=guard,
                        alive_ticks_a=ticks, survive_ticks_a=defense, hp_pct_a=25,
                        leaders_a=0, leaders_alive_a=0, escort_samples_a=0,
                        escort_distance_sum_a=0)

        result = team_statistics([counts("a", 3, 10, 8, 100, 25),
                                  counts("timeout", 1, 90, 2, 400, 50)], "a")
        self.assertEqual(result["win_pct"], 50)
        self.assertEqual(result["mean_alive_on_win"], 3)
        self.assertEqual(result["mean_win_s"], 12)
        self.assertIsNone(result["win_time_var_s2"])
        self.assertEqual(result["survive_plans_pct"], 10)
        self.assertEqual(result["survive_time_pct"], 15)
        self.assertAlmostEqual(result["loss_pct"], 200 / 3)
        self.assertIsNone(result["leader_survival_pct"])
        self.assertIsNone(result["mean_escort_px"])

    def test_no_victories_and_weighted_distance(self):
        def sample(samples):
            return dict(winner="b", alive_a=0, plans_a=5, survive_plans_a=0,
                        alive_ticks_a=60, survive_ticks_a=0, hp_pct_a=0, leaders_a=2,
                        leaders_alive_a=0, escort_samples_a=samples, escort_distance_sum_a=100)

        result = team_statistics([sample(2), sample(8)], "a")
        self.assertEqual(result["win_pct"], 0)
        self.assertIsNone(result["mean_alive_on_win"])
        self.assertIsNone(result["mean_win_s"])
        self.assertIsNone(result["win_time_var_s2"])
        self.assertEqual(result["win_indicator_var"], 0)
        self.assertEqual(result["mean_escort_px"], 20)
        self.assertEqual(result["leader_survival_pct"], 0)

    def test_variances_use_sample_denominator_and_distinct_populations(self):
        def sample(winner, duration, alive):
            return dict(winner=winner, duration_s=duration, alive_a=alive, plans_a=5,
                        survive_plans_a=0, alive_ticks_a=60, survive_ticks_a=0, hp_pct_a=0,
                        leaders_a=2, leaders_alive_a=0, escort_samples_a=1, escort_distance_sum_a=100)

        rows = [sample("a", 12, 6), sample("a", 22, 3), sample("b", 9, 0),
                sample("timeout", 60, 2), sample("draw", 31, 0)]
        result = team_statistics(rows, "a")
        self.assertEqual(result["win_pct"], 40)
        self.assertAlmostEqual(result["win_indicator_var"], 0.3)
        self.assertEqual(result["mean_win_s"], 17)
        self.assertEqual(result["win_time_var_s2"], 50)
        self.assertAlmostEqual(result["mean_losses"], 3.8)
        self.assertAlmostEqual(result["losses_var"], 6.2)

    def test_wilson_endpoints_and_symmetry(self):
        self.assertAlmostEqual(wilson(0, 100)[0], 0)
        self.assertAlmostEqual(wilson(100, 100)[1], 100)
        self.assertAlmostEqual(wilson(0, 100)[1], 3.69935, places=4)
        self.assertAlmostEqual(sum(wilson(50, 100)), 100)

    def test_moving_average_with_complete_windows_only(self):
        self.assertEqual(smooth([0, 60, 0, 0, 0]), [20, 20, 0])
        self.assertEqual(smooth(list(range(21))), list(range(1, 20)))

    def test_reject_incomplete_duplicate_and_invalid_measurements(self):
        header = "offset,agents,trial,mean_planning_ms,peak_planning_ms,fps,actions,goals\n"
        row = "1,5,1,0.2,0.8,60,8,7\n"
        cases = [(row, "expected 20"), (row * 2, "duplicate measurement"),
                 (row.replace("60", "nan"), "invalid fps"),
                 (row.replace(",8,7", ",8,6"), "unexpected planner configuration"),
                 (row.replace("0.8", "0.1"), "invalid FPS or planner timing")]
        for body, reason in cases:
            stream = StringIO(header + body)
            with self.subTest(body=body), patch.object(Path, "open", return_value=stream):
                with self.assertRaisesRegex(ValueError, reason):
                    read_performance(Path("performance.csv"))

    def test_battle_protocol_guard(self):
        row = dict(experiment="sensitivity", step=0, trial=1, seed=1, side_a="left",
                   winner="timeout", duration_s=60)
        for side in "ab":
            row[f"leaders_{side}"] = 2
            row[f"escort_samples_{side}"] = 1
            for name in ("leaders_alive", "escort_distance_sum",
                         "survive_plans", "survive_ticks"):
                row[f"{name}_{side}"] = 0
            for name in ("alive", "hp_pct", "plans", "alive_ticks", "aggression", "fear", "loyalty"):
                row[f"{name}_{side}"] = 1
        cases = [([row], "expected 100"), ([row, row], "duplicate battle"),
                 ([row, dict(row, trial=2, side_a="right")], "duplicate seed"),
                 ([dict(row, side_a="right")], "inconsistent side"),
                 ([dict(row, leaders_a=0)], "missing leader"),
                 ([dict(row, experiment="bravery", aggression_a=1.8, fear_a=0.2,
                        aggression_b=0.2, fear_b=1.8)], "unexpected profile"),
                 ([dict(row, experiment="loyalty", loyalty_a=1.8, loyalty_b=0.2)],
                  "unexpected profile"),
                 ([dict(row, winner="a")], "invalid outcome"),
                 ([dict(row, duration_s=0.001)], "invalid outcome or duration"),
                 ([row, dict(row, trial=2, seed=2, side_a="right", duration_s=30)],
                  "inconsistent time limit"),
                 ([dict(row, survive_ticks_a=2)], "inconsistent counts"),
                 ([dict(row, fear_a=0.1)], "unexpected profile")]
        for rows, reason in cases:
            with self.subTest(reason=reason), patch("measurements.read_rows", return_value=rows):
                with self.assertRaisesRegex(ValueError, reason):
                    read_battles(Path("battles.csv"))

    def test_initial_slots_are_matched_to_seeds_and_actual_commands(self):
        rows = []
        for slot in range(1, 7):
            x = 64 + 42 * (slot - 1)
            leader = 1 if slot <= 3 else 4
            rows.append(dict(seed=42, slot=slot, x_left=-x, x_right=x, y_left=-10, y_right=-10,
                             leader_slot_left=leader, leader_slot_right=leader,
                             is_captain_left=int(slot == 1), is_captain_right=int(slot == 1)))
        with patch("measurements.read_rows", return_value=rows):
            check_starts(Path("battles_starts.csv"), {42})
            for change, reason in (({"seed": 41}, "unknown"),
                                   ({"leader_slot_right": 1}, "wrong section"),
                                   ({"is_captain_left": 1}, "captain"),
                                   ({"x_left": 42}, "asymmetric"),
                                   ({"x_left": -42, "x_right": 42}, "column spacing")):
                with self.subTest(change=change), patch.dict(rows[3], change):
                    with self.assertRaisesRegex(ValueError, reason):
                        check_starts(Path("battles_starts.csv"), {42})

    def test_cpu_guard_rejects_repeated_ticks_and_false_units(self):
        ticks, windows = [], []
        for agents in (5, 25):
            for offset in (0, 1):
                key = dict(agents=agents, offset=offset, trial=1)
                for k in range(1, 131):
                    active = k % 13 == 0
                    ticks.append(dict(**key, tick=k, time_ms=k * 16, plans=agents if active else 0,
                                      planning_cpu_ms=0.5 if active else 0, physics_cpu_ms=1))
                for start in range(0, 2100, 50):
                    windows.append(dict(**key, window_start_ms=start, window_end_ms=start + 50,
                                        process_cpu_pct=150, process_cpu_ns=75000000, frames=3))

        def load():
            with patch("measurements.read_rows", side_effect=[ticks, windows]):
                return read_cpu(Path("."))

        self.assertEqual(len(load()[0]), 4)
        for record, key, value, message in (
                (ticks[0], "tick", 2, "missing or reordered"),
                (ticks[0], "plans", 2, "workload"),
                (windows[1], "window_start_ms", 49.5, "gap, overlap"),
                (windows[0], "process_cpu_pct", 1.5, "CPU units")):
            with self.subTest(key=key), patch.dict(record, {key: value}):
                with self.assertRaisesRegex(ValueError, message):
                    load()

    def test_layout_guard(self):
        fig = Figure("Wynik", "n", 60)
        with self.assertRaisesRegex(ValueError, "overlapping"):
            fig.text(4, 12, "Drugi tytuł")
        with self.assertRaisesRegex(ValueError, "clipped"):
            fig.text(-1, 36, "Poza rysunkiem")


if __name__ == "__main__":
    unittest.main()
