---
name: platform-improvement
description: AEPの回帰評価からKPIを記録し、改善案を作成する。
---

入力は対象SHA、platform-evaluation の結果と終了コード。docs/designs/ai-engineering-platform/evaluation/improvement.md に従いKPIを記録する。FAILはケースID・期待値・実測値を照合し、原因仮説と再現手順を提示する。BLOCKEDは実行条件の不足として扱い、合格率を推測しない。改善候補は製品PRから分け、人間承認を受けて基盤改善PRにする。評価の期待値、必須条件、品質基準を承認なしに変更しない。
