"""修正検証の証跡を確認し、次工程を判定する。"""

import argparse
import json
from pathlib import Path
import re


def validate(value, schema):
    kind = schema.get("type")
    if kind == "object":
        if not isinstance(value, dict) or value.keys() != set(schema["required"]):
            raise ValueError("必須項目が欠落、または未定義の項目があります。")
        for key, rule in schema["properties"].items():
            validate(value[key], rule)
    elif kind == "array":
        if not isinstance(value, list):
            raise ValueError("指摘ID一覧が不正です。")
        for item in value:
            validate(item, schema["items"])
        if len(set(value)) != len(value):
            raise ValueError("新規指摘IDが重複しています。")
    elif kind == "string":
        if not isinstance(value, str) or not re.search(schema["pattern"], value):
            raise ValueError("文字列の証跡が不正です。")
    elif kind == "boolean" and type(value) is not bool:
        raise ValueError("コンテキスト分離の記録が不正です。")
    if "enum" in schema and value not in schema["enum"]:
        raise ValueError("判定または重要度が不正です。")


SCHEMA = Path(__file__).resolve().parents[1] / "core/schemas/fix-verification.json"


def decide(record, target, failed_attempts):
    validate(record, json.loads(SCHEMA.read_text(encoding="utf-8")))
    finding, check = record["finding"], record["verification"]
    if check["targetSha"] != target or check["findingId"] != finding["id"]:
        raise ValueError("検証対象SHAまたは元指摘IDが一致しません。")
    if finding["id"] in check["newFindingIds"]:
        raise ValueError("新規指摘には別IDを付けてください。")
    if failed_attempts not in (0, 1):
        raise ValueError("再試行の上限に達したか、失敗回数が不正です。")
    if not check["independentContext"]:
        raise ValueError("独立性未検証です。高リスク変更では人間評価を追加してください。")
    if check["decision"] == "BLOCKED":
        raise ValueError("独立検証が判定不能です。")
    if check["decision"] == "FAIL":
        failures = failed_attempts + 1
        return {
            "status": "BLOCKED" if failures == 2 else "FAIL",
            "next": "human-review" if failures == 2 else "fix",
            "failedAttempts": failures,
        }
    if (check["regressionTest"]["status"] != "PASS"
            or check["sideEffects"]["status"] != "NONE" or check["newFindingIds"]):
        raise ValueError("回帰試験の合格または副作用がないことを確認できません。")
    return {"status": "PASS", "next": "repeat-review", "failedAttempts": failed_attempts}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("record", type=Path)
    parser.add_argument("--target-sha", required=True)
    parser.add_argument("--failed-attempts", required=True, type=int)
    args = parser.parse_args()
    try:
        record = json.loads(args.record.read_text(encoding="utf-8-sig"))
        result = decide(record, args.target_sha, args.failed_attempts)
    except (OSError, ValueError) as error:
        result = {"status": "BLOCKED", "reason": str(error), "next": "human-review"}
    print(json.dumps(result))
    return {"PASS": 0, "FAIL": 1, "BLOCKED": 2}[result["status"]]


if __name__ == "__main__":
    raise SystemExit(main())
