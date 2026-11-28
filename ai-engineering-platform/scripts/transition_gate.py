"""工程遷移を証跡と照合する。"""

import argparse
import json
from pathlib import Path
import re


FORWARD = {
    ("PLANNED", "DESIGNED"): ("requirements", "design"),
    ("DESIGNED", "DESIGN_REVIEWED"): ("design-review",),
    ("DESIGN_REVIEWED", "IMPLEMENTED"): ("implementation",),
    ("IMPLEMENTED", "TESTED"): ("tests",),
    ("TESTED", "REVIEWED"): ("code-review",),
    ("REVIEWED", "PR_READY"): ("tests", "code-review", "required-ci", "requirements-verify"),
}


def decide(request):
    sha, digest = request["targetSha"], request["requirementsHash"]
    if not re.fullmatch(r"[0-9a-f]{40}", sha) or not re.fullmatch(r"[0-9a-f]{64}", digest):
        raise ValueError("対象SHAまたは要件ハッシュが不正です。")
    edge = (request["from"], request["to"])
    evidence = request["evidence"]

    def require(name, expected="PASS"):
        record = evidence.get(name)
        if not isinstance(record, dict) or (
            record.get("status"), record.get("targetSha"), record.get("requirementsHash")
        ) != (expected, sha, digest):
            raise ValueError(f"必須証跡が欠落、不一致または未合格です: {name}")
        return record

    if edge in FORWARD:
        for name in FORWARD[edge]:
            require(name)
        if edge[1] in ("REVIEWED", "PR_READY"):
            high_risk = request["highRisk"]
            if type(high_risk) is not bool:
                raise ValueError("リスク区分が未確定です。")
            if high_risk:
                require("security-review")
        if edge[1] == "PR_READY":
            unresolved = request["unresolvedP0P1"]
            if type(unresolved) is not int or unresolved != 0:
                raise ValueError("P0/P1指摘が残存、または未確認です。")
    elif edge == ("IMPLEMENTED", "IMPLEMENTED"):
        count = request["failedAttempts"]
        if type(count) is not int or count != 1:
            raise ValueError("テスト再試行の上限に達したか、失敗回数が不正です。")
        require("tests", "FAIL")
        require("implementation-retry")
    elif edge in (("DESIGNED", "FIXED"), ("TESTED", "FIXED"), ("FIXED", "FIXED")):
        finding = request["findingId"]
        count = request["failedAttempts"]
        if not isinstance(finding, str) or not finding.strip() or type(count) is not int:
            raise ValueError("指摘IDまたは失敗回数が不正です。")
        if edge[0] == "FIXED":
            if count != 1 or require("fix-verification", "FAIL").get("findingId") != finding:
                raise ValueError("再試行条件を満たしません。")
        else:
            review = "design-review" if edge[0] == "DESIGNED" else "code-review"
            if count != 0 or require(review, "FAIL").get("findingId") != finding:
                raise ValueError("修正開始条件を満たしません。")
    elif edge == ("FIXED", "FIX_VERIFIED"):
        finding = request["findingId"]
        count = request["failedAttempts"]
        if (not isinstance(finding, str) or not finding.strip()
                or type(count) is not int or count not in (0, 1)
                or require("fix-verification").get("findingId") != finding):
            raise ValueError("修正検証の指摘または再試行条件が不一致です。")
    elif edge in (("FIX_VERIFIED", "DESIGNED"), ("FIX_VERIFIED", "IMPLEMENTED")):
        record = require("fix-verification")
        expected = "design" if edge[1] == "DESIGNED" else "code"
        if record.get("reviewKind") != expected:
            raise ValueError("差し戻し先が修正検証の対象と一致しません。")
    else:
        raise ValueError("許可されていない工程遷移です。")
    return {"status": "PASS", "stage": edge[1]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("request", type=Path)
    args = parser.parse_args()
    try:
        result = decide(json.loads(args.request.read_text(encoding="utf-8-sig")))
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        print(json.dumps({"status": "BLOCKED", "reason": str(error)}))
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
