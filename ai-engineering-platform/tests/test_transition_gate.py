import importlib.util
from pathlib import Path
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "scripts/transition_gate.py"
SPEC = importlib.util.spec_from_file_location("transition_gate", SCRIPT)
GATE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GATE)


class TransitionGateTest(unittest.TestCase):
    def setUp(self):
        self.request = {
            "from": "REVIEWED", "to": "PR_READY", "targetSha": "a" * 40,
            "requirementsHash": "b" * 64, "highRisk": True, "unresolvedP0P1": 0,
        }
        self.record = {"status": "PASS", **{
            key: self.request[key] for key in ("targetSha", "requirementsHash")
        }}
        self.request["evidence"] = {
            name: dict(self.record) for name in (
                "tests", "code-review", "required-ci", "requirements-verify", "security-review"
            )
        }

    def test_completion_requires_current_complete_evidence(self):
        self.assertEqual(GATE.decide(self.request)["stage"], "PR_READY")
        for name, patch in (
            ("tests", {"status": "NOT_RUN"}),
            ("required-ci", {"targetSha": "c" * 40}),
            ("requirements-verify", {"requirementsHash": "d" * 64}),
            ("security-review", {"status": "FAIL"}),
        ):
            with self.subTest(name=name):
                evidence = dict(self.request["evidence"], **{name: dict(self.record, **patch)})
                with self.assertRaises(ValueError):
                    GATE.decide(dict(self.request, evidence=evidence))
        with self.assertRaises(ValueError):
            GATE.decide(dict(self.request, unresolvedP0P1=1))

    def test_skip_and_retry_limit(self):
        with self.assertRaises(ValueError):
            GATE.decide(dict(self.request, **{"from": "PLANNED"}))
        retry = dict(self.request, **{
            "from": "FIXED", "to": "FIXED", "findingId": "CR-001", "failedAttempts": 1,
            "evidence": {"fix-verification": dict(self.record, status="FAIL", findingId="CR-001")},
        })
        self.assertEqual(GATE.decide(retry)["stage"], "FIXED")
        for changes in ({"failedAttempts": 2}, {"findingId": "CR-002"}):
            with self.assertRaises(ValueError):
                GATE.decide(dict(retry, **changes))

    def test_verified_design_fix_returns_to_design(self):
        request = dict(self.request, **{
            "from": "FIX_VERIFIED", "to": "DESIGNED",
            "evidence": {"fix-verification": dict(self.record, reviewKind="design")},
        })
        self.assertEqual(GATE.decide(request)["stage"], "DESIGNED")
        with self.assertRaises(ValueError):
            GATE.decide(dict(request, to="IMPLEMENTED"))
