"""回帰評価の集計を、上書きしないJSONとして記録する。"""

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import sys


def summarize(report, sha):
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise ValueError("対象コミットは完全なSHAを指定してください。")
    if not isinstance(report, dict):
        raise ValueError("評価結果はJSONオブジェクトで指定してください。")
    status = report.get("status")
    cases = report.get("cases")
    failed = []
    if status == "BLOCKED":
        if cases or not isinstance(report.get("reason"), str) or not report["reason"].strip():
            raise ValueError("停止した評価の形式が不正です。")
        cases = []
    else:
        if not isinstance(cases, list) or not cases:
            raise ValueError("評価ケースがありません。")
        seen = set()
        for case in cases:
            if not isinstance(case, dict):
                raise ValueError("評価ケースの形式が不正です。")
            case_id = case.get("id")
            if not isinstance(case_id, str) or not case_id.strip() or case_id in seen:
                raise ValueError("評価ケースIDが欠落または重複しています。")
            if type(case.get("passed")) is not bool:
                raise ValueError("ケースの合否が不正です。")
            seen.add(case_id)
            if not case["passed"]:
                failed.append(case_id)
        if status != ("FAIL" if failed else "PASS"):
            raise ValueError("総合判定がケース別結果と一致しません。")
    count = len(cases)
    return {
        "schemaVersion": 1,
        "targetSha": sha,
        "recordedAt": datetime.now(timezone.utc).isoformat(),
        "status": status,
        "total": count,
        "passed": count - len(failed),
        "failed": len(failed),
        "passRate": (count - len(failed)) / count if count else None,
        "failedCaseIds": failed,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("--target-sha", required=True)
    parser.add_argument("--evaluation-exit", required=True, type=int)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    try:
        result = summarize(json.loads(args.report.read_text(encoding="utf-8-sig")), args.target_sha)
        if args.evaluation_exit != {"PASS": 0, "FAIL": 1, "BLOCKED": 2}[result["status"]]:
            raise ValueError("評価の終了コードと総合判定が一致しません。")
        result["evaluationExitCode"] = args.evaluation_exit
        content = json.dumps(result, ensure_ascii=True, indent=2) + "\n"
        with args.output.open("x", encoding="utf-8") as output:
            output.write(content)
    except (OSError, ValueError) as error:
        print(json.dumps({"status": "BLOCKED", "reason": str(error)}))
        return 2
    print(content, end="")
    return 0


if __name__ == "__main__":
    sys.exit(main())
