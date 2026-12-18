#!/usr/bin/env python3
"""Checks every scripts/test_*.py runs in a lane. Run: python3 scripts/test_every_script_test_runs.py"""

import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
LANES = ("android", "ios", "flutter", "expo")


class EveryScriptTestRuns(unittest.TestCase):
    def test_every_script_test_runs_in_a_lane(self):
        """A script test no verify.sh runs passes every lane however broken it is."""
        lines = [
            line.strip()
            for lane in LANES
            for line in (ROOT / lane / "verify.sh").read_text(encoding="utf-8").splitlines()
        ]
        commands = [line for line in lines if not line.startswith("#")]
        for test in sorted((ROOT / "scripts").glob("test_*.py")):
            with self.subTest(test.name):
                self.assertTrue(
                    any(f"scripts/{test.name}" in command for command in commands),
                    f"{test.name} runs in no verify.sh: add it to one",
                )


if __name__ == "__main__":
    unittest.main()
