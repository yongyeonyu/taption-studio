#!/usr/bin/env python3
from __future__ import annotations

import copy
import json
import subprocess
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_help_guide_ship_gate as gate  # noqa: E402

SCRIPT = Path(__file__).with_name("check_help_guide_ship_gate.py")

GOOD_STEP = {
    "id": "s1",
    "captureStatus": "captured",
    "startStateID": "start-ch6",
    "beforeImage": "b",
    "afterImage": "a",
    "callouts": [{"number": 1, "x": 0.5, "y": 0.5, "labelKey": "label.1"}],
    "metrics": {"before": {"playheadFrame": 1}, "after": {"playheadFrame": 2}},
    "metricsToCapture": ["playheadFrame"],
    "changeChipSpecs": [{"metric": "playheadFrame", "labelKey": "chip.label"}],
    "shortcutIDs": ["play_pause"],
    "gestureSpecID": "help-touch-widget-slide-1",
}
COPY = {
    "label.1": {"eng": "Label", "kor": "라벨"},
    "chip.label": {"eng": "Frame", "kor": "프레임"},
}


def run(step: dict, **overrides) -> list[str]:
    manifest = {"steps": [step]}
    arguments = dict(
        copy=COPY,
        shortcuts={"play_pause"},
        gestures={"help-touch-widget-slide-1"},
        start_states={"start-ch6"},
        has_image=lambda name: name in {"a", "b"},
    )
    arguments.update(overrides)
    return [rule for _, rule, _ in gate.violations(manifest, **arguments)]


class RuleTests(unittest.TestCase):
    def test_a_captured_step_passes(self):
        self.assertEqual(run(GOOD_STEP), [])

    def test_each_missing_part_has_its_own_violation(self):
        def broken(**changes):
            step = copy.deepcopy(GOOD_STEP)
            step.update(changes)
            return step

        self.assertEqual(run(broken(captureStatus="placeholder")), ["placeholderStatus"])
        self.assertEqual(run(broken(beforeImage=None)), ["missingBeforeImage"])
        self.assertEqual(run(broken(afterImage=None)), ["missingAfterImage"])
        self.assertEqual(run(broken(beforeImage="ghost")), ["missingImageAsset"])
        self.assertEqual(run(broken(callouts=[])), ["missingCallouts"])
        self.assertEqual(run(broken(startStateID="start-ch99")), ["missingStartState"])
        self.assertEqual(run(broken(shortcutIDs=["nope"])), ["unresolvedShortcut"])
        self.assertEqual(run(broken(gestureSpecID="help-touch-widget-slide-99")), ["unresolvedGesture"])
        self.assertEqual(
            run(broken(metrics={"before": {}, "after": {"playheadFrame": 2}})), ["missingMetric"]
        )

    def test_callout_labels_need_korean_and_english(self):
        no_korean = {**COPY, "label.1": {"eng": "Label", "kor": ""}}
        no_english = {**COPY, "label.1": {"eng": "label.1", "kor": "라벨"}}
        self.assertEqual(run(GOOD_STEP, copy=no_korean), ["missingCalloutLabel"])
        self.assertEqual(run(GOOD_STEP, copy=no_english), ["missingCalloutLabel"])

    def test_beta_steps_can_be_skipped(self):
        beta = {"id": "b1", "availability": "beta"}
        manifest = {"steps": [GOOD_STEP, beta]}
        common = dict(copy=COPY, shortcuts={"play_pause"}, gestures={"help-touch-widget-slide-1"},
                      start_states={"start-ch6"}, has_image=lambda n: n in {"a", "b"})
        self.assertTrue(gate.violations(manifest, **common))
        self.assertFalse(gate.violations(manifest, public_only=True, **common))


class RepositoryTests(unittest.TestCase):
    def test_the_catalogs_are_found(self):
        self.assertGreaterEqual(len(gate.shortcut_ids()), 20)
        self.assertIn("help-touch-widget-slide-11", gate.gesture_ids())
        self.assertEqual(gate.start_state_ids(), {f"start-ch{n}" for n in range(1, 13)})

    def test_every_manifest_start_state_and_id_resolves_today(self):
        manifest = json.loads(gate.MANIFEST.read_text(encoding="utf-8"))
        rules = {
            rule
            for _, rule, _ in gate.violations(
                manifest,
                copy=gate.load_copy(),
                shortcuts=gate.shortcut_ids(),
                gestures=gate.gesture_ids(),
                start_states=gate.start_state_ids(),
            )
        }
        for resolved in ("missingStartState", "unresolvedShortcut", "unresolvedGesture"):
            self.assertNotIn(resolved, rules)

    def test_exit_status_follows_the_verdict(self):
        manifest = json.loads(gate.MANIFEST.read_text(encoding="utf-8"))
        unfinished = any(step.get("captureStatus") != "captured" for step in manifest["steps"])
        refused = subprocess.run([sys.executable, str(SCRIPT), "--summary"], capture_output=True, text=True)
        allowed = subprocess.run(
            [sys.executable, str(SCRIPT), "--summary", "--allow-placeholder"], capture_output=True, text=True
        )
        self.assertEqual(allowed.returncode, 0, allowed.stdout)
        if unfinished:
            self.assertEqual(refused.returncode, 1, refused.stdout)
            self.assertIn("placeholderStatus", refused.stdout)


if __name__ == "__main__":
    unittest.main()
