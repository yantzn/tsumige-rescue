import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "scripts/flutter_quality.py"
SPEC = importlib.util.spec_from_file_location("flutter_quality", SCRIPT)
QUALITY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(QUALITY)


class FlutterQualityTest(unittest.TestCase):
    def test_uses_actual_command_results_and_rejects_unrun_or_stale(self):
        sha = "a" * 40
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            with patch.object(QUALITY, "git", side_effect=lambda directory, command, *args: (
                sha if command == "rev-parse" else ""
            )):
                self.assertEqual(QUALITY.evaluate(root, sha)["status"], "BLOCKED")
                (root / "pubspec.yaml").touch()
                with patch.object(QUALITY.shutil, "which", return_value="sdk-entry"), patch.object(
                    QUALITY.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)
                ) as command:
                    self.assertEqual(QUALITY.evaluate(root, sha)["status"], "PASS")
                    self.assertEqual(command.call_count, 4)
                    command.return_value = subprocess.CompletedProcess([], 1)
                    self.assertEqual(QUALITY.evaluate(root, sha)["status"], "FAIL")
                    command.reset_mock()
                    self.assertEqual(QUALITY.evaluate(root, "b" * 40)["status"], "BLOCKED")
                    command.assert_not_called()
                with patch.object(QUALITY.shutil, "which", return_value=None):
                    result = QUALITY.evaluate(root, sha)
                    self.assertEqual(result["status"], "BLOCKED")
                    self.assertTrue(all(item["status"] == "NOT_RUN" for item in result["checks"].values()))
