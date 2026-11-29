import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "scripts/validate_design.py"


class DesignPackageTest(unittest.TestCase):
    def test_complete_package_and_rejected_changes(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            refs = {f"{kind}-design.md": "## REQ-01" for kind in ("basic", "detailed", "test")}
            for filename, marker in refs.items():
                (root / filename).write_text(marker, encoding="utf-8")
            ids = root / "approved.json"
            ids.write_text('["REQ-01"]', encoding="utf-8")
            package = {
                "requirementsConfirmed": True, "conflicts": [],
                "dataDesignRequired": False, "trace": {"REQ-01": refs},
            }
            for label, changes, expected in (
                ("complete", {}, "PASS"),
                ("missing", {"trace": {}}, "BLOCKED"),
                ("conflict", {"conflicts": ["REQ-01"]}, "BLOCKED"),
                ("data-design-required", {"dataDesignRequired": True}, "BLOCKED"),
                ("missing-heading", {"trace": {"REQ-01": dict(refs, **{
                    "test-design.md": "## Missing"
                })}}, "BLOCKED"),
                ("rechecked", {}, "PASS"),
            ):
                with self.subTest(label=label):
                    (root / "design-package.json").write_text(
                        json.dumps(dict(package, **changes)), encoding="utf-8"
                    )
                    result = subprocess.run(
                        [sys.executable, str(SCRIPT), str(root), "--approved-ids", str(ids)],
                        capture_output=True, check=False, timeout=10,
                    )
                    self.assertEqual(json.loads(result.stdout)["status"], expected)
                    self.assertEqual(result.returncode, 0 if expected == "PASS" else 1)
