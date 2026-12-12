"""Guard the denominators and missing values in the sensitivity analysis."""

import unittest

from check_tables import check_battle, check_starts, step_metrics


def battle(result, seconds, alive):
    return {"winner": result, "duration_s": str(seconds), "alive_a": str(alive)}


class TestSensitivity(unittest.TestCase):
    def test_no_win(self):
        rows = [battle("timeout", 60, 2), battle("draw", 12, 0)] + [battle("b", 20, 0)] * 3
        win_var, win_mean, time_var, lost_mean, lost_var = step_metrics(rows)
        self.assertEqual(win_var, 0)
        self.assertIsNone(win_mean)
        self.assertIsNone(time_var)
        self.assertEqual(lost_mean, 5.6)
        self.assertAlmostEqual(lost_var, 0.8)

    def test_one_win(self):
        rows = [battle("a", 18, 3)] + [battle("timeout", 60, 2)] * 4
        win_var, win_mean, time_var, lost_mean, lost_var = step_metrics(rows)
        self.assertEqual(win_var, 0.2)
        self.assertEqual(win_mean, 18)
        self.assertIsNone(time_var)
        self.assertEqual(lost_mean, 3.8)
        self.assertEqual(lost_var, 0.2)

    def test_two_wins(self):
        rows = [battle("a", 10, 4), battle("a", 16, 5)] + [battle("b", 40, 0)] * 3
        win_var, win_mean, time_var, lost_mean, lost_var = step_metrics(rows)
        self.assertEqual(win_var, 0.3)
        self.assertEqual(win_mean, 13)
        self.assertEqual(time_var, 18)
        self.assertEqual(lost_mean, 4.2)
        self.assertAlmostEqual(lost_var, 6.2)

    def test_constant_wins_are_not_missing(self):
        self.assertEqual(step_metrics([battle("a", 18, 6)] * 5), (0, 18, 0, 0, 0))


class TestBattleProtocol(unittest.TestCase):
    def setUp(self):
        self.row = dict(seed="7", trial="1", side_a="left", winner="a",
                        duration_s="60", alive_a="1", alive_b="0",
                        leaders_a="2", leaders_b="2", escort_samples_a="4", escort_samples_b="3",
                        aggression_a="1.50", fear_a="0.50", loyalty_a="1.00",
                        aggression_b="0.50", fear_b="1.50", loyalty_b="1.00")

    def test_last_tick_elimination_precedes_timeout(self):
        check_battle(self.row, ("bravery", 0))
        check_battle({**self.row, "alive_b": "2", "winner": "timeout"}, ("bravery", 0))

    def test_wrong_profile_orientation_and_timeout(self):
        for changed in ({"aggression_a": "1.80"}, {"side_a": "right"}, {"leaders_a": "0"},
                        {"winner": "timeout"}, {"duration_s": "61"}, {"duration_s": "nan"},
                        {"duration_s": "59", "alive_b": "1", "winner": "timeout"}):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                check_battle({**self.row, **changed}, ("bravery", 0))

    def test_slots_order_and_roles(self):
        slots = []
        for i in range(6):
            x = 60 + 42 * i
            captain = int(i == 0)
            leader = 1 if i < 3 else 4
            slots.append(dict(seed=7, slot=i + 1, x_left=-x, x_right=x, y_left=1, y_right=1,
                              is_captain_left=captain, is_captain_right=captain,
                              leader_slot_left=leader, leader_slot_right=leader))
        check_starts(slots, {7})
        for change in ({"leader_slot_left": 4}, {"is_captain_right": 0}, {"x_left": 60},
                       {"x_left": -61, "x_right": 61}, {"slot": 2}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                check_starts([{**slots[0], **change}, *slots[1:]], {7})
        with self.assertRaises(ValueError):
            check_starts(slots[:-1], {7})


if __name__ == "__main__":
    unittest.main()
