---
name: platform-evaluation
description: AEPの工程判定を回帰評価する。
---

入力は評価対象のコミットSHAと評価フィクスチャ。docs/designs/ai-engineering-platform/evaluation/regression-evaluation.md に従い回帰評価を実行し、対象SHA、終了コード、ケース別の期待値と実測値を記録する。全件一致を PASS、不一致を FAIL、入力不備や実行不能を BLOCKED とする。期待値や品質基準を自動変更しない。
