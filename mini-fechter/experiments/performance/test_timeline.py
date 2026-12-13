"""Known CPU counters, independent of the four observed profiles."""
import unittest

from timeline import process_windows, timeline


class CpuWindowTests(unittest.TestCase):
    def test_tail_and_denominator(self):
        # The last 5 ms go into the preceding window; no dropped partial frame.
        rows = list(process_windows([20000, 30000, 50000, 5000],
                                    [1, 20000001, 100000001, 150000001, 155000001]))
        self.assertEqual([(r["window_start_ms"], r["window_end_ms"]) for r in rows],
                         [(0, 50), (50, 105)])
        self.assertEqual([r["process_cpu_pct"] for r in rows], [200, 100])
        self.assertEqual(sum(r["frames"] for r in rows), 4)

    def test_whole_frame_buckets(self):
        rows = list(process_windows([19000] * 6, [10 + i * 19000000 for i in range(7)]))
        self.assertEqual([r["window_end_ms"] for r in rows], [57, 114])

    def test_reject_incomplete_or_regressing_clock(self):
        for stamps in ([1, 2], [1, 2, 1], [1, 2, 2]):
            with self.subTest(stamps=stamps), self.assertRaises(ValueError):
                list(process_windows([50000, 50000], stamps))


class CpuTickTests(unittest.TestCase):
    def setUp(self):
        self.raw = {
            "agents": 1, "offset": 0, "trial": 1, "seed": 420101, "phase_us": [0],
            "warmup": 26, "render_ticks": 130, "frames": 130,
            "frame_us": [16667] * 130, "started_monotonic_us": 1000000,
            "finished_monotonic_us": 3166710,
            "plans": [[13 * i + 1, 0, 200, 2] for i in range(10)],
            "plan_cpu_ns": [150000] * 10,
            "tick_wall_us_cpu_ns": [[1000500 + 16667 * i, 500000] for i in range(130)],
        }
        self.meta = {"actions": 8, "goals": 7}

    def test_non_planning_ticks_are_preserved(self):
        rows = list(timeline(self.raw, self.meta))
        self.assertEqual(len(rows), 130)
        self.assertEqual(rows[0]["time_ms"], 0.5)
        self.assertEqual(rows[0]["planning_ms"], 0.2)
        self.assertEqual(rows[0]["planning_cpu_ms"], 0.15)
        self.assertEqual(rows[0]["physics_cpu_ms"], 0.5)
        self.assertEqual(rows[1]["planning_cpu_ms"], 0)
        self.assertEqual(sum(r["plans"] == 0 for r in rows), 120)

    def test_reject_missing_or_impossible_cpu(self):
        for stamps in ([1] * 9, [0] * 10, [500001] * 10):
            with self.subTest(stamps=stamps), self.assertRaises(ValueError):
                list(timeline({**self.raw, "plan_cpu_ns": stamps}, self.meta))

    def test_reject_reordered_ticks(self):
        self.raw["tick_wall_us_cpu_ns"][2][0] -= 17000
        with self.assertRaises(ValueError):
            list(timeline(self.raw, self.meta))


if __name__ == "__main__":
    unittest.main()
