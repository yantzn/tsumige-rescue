"""Flutterの必須コマンドを実行し、対象コミットと結果を記録する。"""

import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys


COMMANDS = {
    "dart-format": ("dart", "format", "--output=none", "--set-exit-if-changed", "."),
    "flutter-analyze": ("flutter", "analyze", "--fatal-infos"),
    "flutter-test": ("flutter", "test"),
    "android-build": ("flutter", "build", "apk", "--debug"),
}


def git(directory, *arguments):
    return subprocess.check_output(
        ["git", *arguments], cwd=directory, encoding="utf-8"
    ).strip()


def evaluate(directory, target_sha):
    records = {
        name: {"command": list(command), "status": "NOT_RUN"}
        for name, command in COMMANDS.items()
    }
    result = {"status": "BLOCKED", "targetSha": target_sha, "checks": records}
    try:
        if git(directory, "rev-parse", "HEAD") != target_sha or git(directory, "status", "--porcelain"):
            raise ValueError("対象SHAとクリーンな作業ツリーを確認できません。")
        if not (directory / "pubspec.yaml").is_file():
            raise ValueError("Flutterアプリの pubspec.yaml がありません。")
        for record in records.values():
            executable = shutil.which(record["command"][0])
            if executable is None:
                record["reason"] = "SDKのコマンドを実行できません。"
                continue
            try:
                process = subprocess.run(
                    [executable, *record["command"][1:]], cwd=directory, stdout=sys.stderr
                )
            except FileNotFoundError:
                record["reason"] = "SDKのコマンドを実行できません。"
                continue
            record["exitCode"] = process.returncode
            record["status"] = "PASS" if process.returncode == 0 else "FAIL"
        if git(directory, "rev-parse", "HEAD") != target_sha or git(directory, "status", "--porcelain"):
            raise ValueError("実行中に対象SHAまたは作業ツリーが変わりました。")
        statuses = {record["status"] for record in records.values()}
        if "NOT_RUN" not in statuses:
            result["status"] = "FAIL" if "FAIL" in statuses else "PASS"
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        result["reason"] = str(error)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--target-sha", required=True)
    args = parser.parse_args()
    result = evaluate(args.app, args.target_sha)
    print(json.dumps(result))
    return {"PASS": 0, "FAIL": 1, "BLOCKED": 2}[result["status"]]


if __name__ == "__main__":
    sys.exit(main())
