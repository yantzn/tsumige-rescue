from copy import deepcopy
import importlib.util
from pathlib import Path
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "scripts/validate_fix_verification.py"
SPEC = importlib.util.spec_from_file_location("fix_verification", SCRIPT)
VERIFY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(VERIFY)


class FixVerificationTest(unittest.TestCase):
    def setUp(self):
        self.sha = "a" * 40
        self.record = {
            "finding": {"id": "CR-01", "severity": "P1", "targetSha": "b" * 40,
                        "evidence": "元指摘"},
            "verification": {
                "findingId": "CR-01", "targetSha": self.sha, "decision": "PASS",
                "diff": "差分", "rootCause": "根本原因",
                "regressionTest": {"command": "test", "status": "PASS"},
                "sideEffects": {"status": "NONE", "evidence": "副作用確認"},
                "independentContext": True, "evidence": "検証根拠", "newFindingIds": [],
            },
        }

    def test_pass_retries_review_and_fail_stops_on_second_attempt(self):
        self.assertEqual(VERIFY.decide(self.record, self.sha, 0)["next"], "repeat-review")
        check = self.record["verification"]
        check.update(decision="FAIL", sideEffects={"status": "FOUND", "evidence": "副作用"},
                     newFindingIds=["CR-02"])
        self.assertEqual(VERIFY.decide(self.record, self.sha, 0)["next"], "fix")
        result = VERIFY.decide(self.record, self.sha, 1)
        self.assertEqual((result["status"], result["failedAttempts"]), ("BLOCKED", 2))

    def test_rejects_unverified_or_mismatched_evidence(self):
        for changes in (
            {"independentContext": False}, {"targetSha": "c" * 40},
            {"newFindingIds": ["CR-01"]}, {"regressionTest": {"command": "test", "status": "NOT_RUN"}},
            {"sideEffects": {"status": "FOUND", "evidence": "副作用"}},
        ):
            with self.subTest(changes=changes):
                record = deepcopy(self.record)
                record["verification"].update(changes)
                with self.assertRaises(ValueError):
                    VERIFY.decide(record, self.sha, 0)
