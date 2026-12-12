"""Small analytical fixtures, independent of the recorded benchmark."""
import unittest

from analyze import analyze, derive, p95_ms


class WindowTests(unittest.TestCase):
    def setUp(self):
        self.meta = {"actions": 8, "goals": 7, "vsync": False, "max_fps": 0, "physics_hz": 60,
                     "warmup_ticks": 26, "sample_ticks": 130, "trials": 20,
                     "width": 1280, "height": 720, "renderer": "forward_plus", "display": "X11"}
        self.raw = {
            "agents": 5, "trial": 1, "offset": 0, "seed": 420105, "phase_us": [0] * 5,
            "warmup": 26, "render_ticks": 130, "frames": 165,
            "frame_us": [10000] * 110 + [20000] * 55,
            "started_monotonic_us": 1000000, "finished_monotonic_us": 3200000,
            "plans": [[1 + 13 * cycle, i, 100 + 10 * i + cycle, 2]
                      for cycle in range(10) for i in range(5)],
        }

    def test_wall_clock_and_tick_peak(self):
        row = derive(self.raw, self.meta)
        self.assertEqual(row["fps"], 75)
        self.assertEqual(row["over_budget_frames"], 55)
        self.assertEqual(row["peak_concurrent_plans"], 5)
        self.assertEqual(row["peak_planning_ms"], 0.645)
        self.assertEqual(row["mean_planning_ms"], 0.1245)
        self.assertEqual(row["mean_nodes"], 2)

    def test_p95_nearest_rank(self):
        self.assertEqual(p95_ms([30000] + [12000] * 19), 12)
        self.assertEqual(p95_ms([30000] + [12000] * 18), 30)

    def test_first_tick_may_wrap_after_warmup(self):
        self.raw["warmup"] += 1
        for event in self.raw["plans"]:
            event[0] += 12
        self.assertEqual(derive(self.raw, self.meta)["plans"], 50)

    def test_wrong_variant_or_duration_or_count(self):
        for key, value in (("offset", 1), ("frames", 164), ("finished_monotonic_us", 3200001),
                           ("plans", self.raw["plans"][:-1])):
            with self.subTest(key=key), self.assertRaises(ValueError):
                derive({**self.raw, key: value}, self.meta)

    def test_duplicate_agent_or_wrong_phase(self):
        for bad in ([1, 1, 200, 2], [2, 0, 200, 2], [1, 0, 200, 3]):
            with self.subTest(event=bad), self.assertRaises(ValueError):
                derive({**self.raw, "plans": [bad] + self.raw["plans"][1:]}, self.meta)

    def test_reject_headless_and_partial_results(self):
        with self.assertRaisesRegex(ValueError, "metadata"):
            analyze({**self.meta, "display": "headless"}, [self.raw])
        with self.assertRaisesRegex(ValueError, "matrix"):
            analyze(self.meta, [self.raw, self.raw])


if __name__ == "__main__":
    unittest.main()
