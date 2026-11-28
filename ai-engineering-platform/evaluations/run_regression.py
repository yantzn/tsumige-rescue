"""工程判定CLIの回帰フィクスチャを実行する。"""

import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
GATE = HERE.parent / "scripts/transition_gate.py"


def evaluate(path):
    cases = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(cases, list) or not cases:
        raise ValueError("評価ケースがありません。")
    results = []
    seen = set()
    with tempfile.TemporaryDirectory() as directory:
        request = Path(directory) / "request.json"
        for case in cases:
            case_id, expected = case["id"], case["expected"]
            status = expected["status"]
            field = {"PASS": "stage", "BLOCKED": "reason"}.get(status)
            if not isinstance(case_id, str) or not case_id or case_id in seen or field is None:
                raise ValueError("評価ケースIDまたは期待判定が不正です。")
            if not isinstance(expected[field], str) or not expected[field]:
                raise ValueError("期待する工程または停止理由が空です。")
            seen.add(case_id)
            request.write_text(json.dumps(case["request"]), encoding="utf-8")
            process = subprocess.run(
                [sys.executable, str(GATE), str(request)],
                capture_output=True, encoding="utf-8", timeout=30,
            )
            try:
                actual = json.loads(process.stdout)
            except ValueError:
                actual = None
            matched = False
            if isinstance(actual, dict) and actual.get("status") == status:
                if status == "PASS":
                    matched = process.returncode == 0 and actual.get(field) == expected[field]
                else:
                    reason = actual.get(field)
                    matched = (process.returncode == 1 and isinstance(reason, str)
                               and expected[field] in reason and "stage" not in actual)
            results.append({
                "id": case_id, "passed": matched, "exitCode": process.returncode,
                "expected": expected, "actual": actual,
            })
    return {"status": "PASS" if all(item["passed"] for item in results) else "FAIL", "cases": results}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fixtures", type=Path, default=HERE / "transition-cases.json")
    args = parser.parse_args()
    try:
        report = evaluate(args.fixtures)
    except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.TimeoutExpired) as error:
        print(json.dumps({"status": "BLOCKED", "reason": str(error)}, ensure_ascii=True))
        return 2
    print(json.dumps(report, ensure_ascii=True, indent=2))
    return 0 if report["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
