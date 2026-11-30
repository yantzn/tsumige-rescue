---
name: test-execution
description: TMGRのtest-execution工程で使用する。
---

入力：実装、受入条件、テスト設計。
出力：実行コマンド、成功・失敗・未実行の証跡、網羅不足、回帰結果。
高リスクの保存処理では中断・復旧を検証する。テスト結果の説明は日本語とする。

## 完了・失敗
根拠と対象SHAを記録する。必須入力や証跡が不足する場合は BLOCKED として統括へ返す。

Flutter変更では flutter-testing と docs/designs/ai-engineering-platform/quality-checks/flutter-quality.md を適用し、対象SHA付きの証跡を取得する。
