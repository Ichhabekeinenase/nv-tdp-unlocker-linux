#!/usr/bin/env python3
"""Verify Linux signal plumbing: watchdog loop + SIGTERM auto-revert path.

Setters are stubbed to no-ops because ClkDomainsSetControl & co. need elevation
(rc=-137 as non-root); the read-only telemetry/watchdog loop stays real.
Run: python3 test_sigterm.py   (send SIGTERM after ~2 s to exercise auto-revert)
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ga102_tuner_linux as T

for name in ("set_therm_target_c", "set_xbar_offset_mhz", "set_xbar_prop_ratio",
             "set_mclk_offset_mhz", "set_nvvdd_target_mv"):
    setattr(T.GA102SiliconTuner, name, lambda self, *a, **k: {"noop-stub": True})

sys.argv = ["ga102_tuner_linux.py", "--profile", "daily", "--poll-sec", "0.5"]
T.main()
