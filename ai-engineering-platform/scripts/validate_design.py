"""承認済み要件と設計・テスト設計の対応を確認する。"""

import argparse
import json
from pathlib import Path
import sys


def validate(directory, approved):
    package = json.loads((directory / "design-package.json").read_text(encoding="utf-8-sig"))
    if not isinstance(approved, list) or not approved or any(
        not isinstance(item, str) or not item.strip() for item in approved
    ) or len(set(approved)) != len(approved):
        raise ValueError("照合済みの要件ID一覧が不正です。")
    if package["requirementsConfirmed"] is not True or package["conflicts"] != []:
        raise ValueError("未確認または矛盾のある要件が残っています。")
    if type(package["dataDesignRequired"]) is not bool:
        raise ValueError("データ設計の適用条件が未確定です。")
    required = {"basic-design.md", "detailed-design.md", "test-design.md"}
    if package["dataDesignRequired"]:
        required.add("data-design.md")
    for filename in sorted(required):
        if not (directory / filename).read_text(encoding="utf-8-sig").strip():
            raise ValueError(f"設計文書が空です: {filename}")
    trace = package["trace"]
    if not isinstance(trace, dict) or set(trace) != set(approved):
        raise ValueError("追跡表と照合済みの要件IDが一致しません。")
    for requirement, references in trace.items():
        if not isinstance(references, dict) or set(references) != required:
            raise ValueError(f"設計・テスト設計の対応が不足しています: {requirement}")
        for filename, marker in references.items():
            if not isinstance(marker, str) or not marker.strip() or not any(
                line.rstrip() == marker for line in
                (directory / filename).read_text(encoding="utf-8-sig").splitlines()
            ):
                raise ValueError(f"追跡先が見つかりません: {requirement}, {filename}")
    return len(trace)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--approved-ids", required=True, type=Path)
    args = parser.parse_args()
    try:
        approved = json.loads(args.approved_ids.read_text(encoding="utf-8-sig"))
        count = validate(args.directory, approved)
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(json.dumps({"status": "BLOCKED", "reason": str(error)}))
        return 1
    print(json.dumps({"status": "PASS", "requirements": count}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
