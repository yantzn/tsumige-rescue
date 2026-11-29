# TMGR-416 指摘と独立修正検証

code-review は元指摘のID・重要度・レビュー時のSHA・根拠を記録する。fix はIDを維持して修正差分と試験結果を渡す。fix-verification は別コンテキストで、読み取り専用のツール設定を使い、対象SHA・差分・根本原因・回帰試験・副作用・根拠を記録する。新規指摘は別IDとする。

証跡JSONは `ai-engineering-platform/core/schemas/fix-verification.json` に従う。元レビューSHAと修正後SHAは異なってよい。統括が現在の完全なHEADと、今回の検証結果を数える前の同一指摘の失敗回数を指定する。

```text
python ai-engineering-platform/scripts/validate_fix_verification.py <証跡JSON> --target-sha <HEAD> --failed-attempts <0または1>
```

PASS（終了0）は対象レビューの再実行へ進む。初回FAIL（終了1）は同一指摘の修正へ戻り、2回目FAILはBLOCKED（終了2）で人間へ相談する。証跡不足や独立性未検証もBLOCKED。高リスク変更で別コンテキストを利用できなければ人間評価を追加する。P0/P1未解決は後続ゲートで拒否する。

CLIは証跡の整合性と判定条件を確認する。発行元や権限はAntigravityの実行記録で照合する。既存PoC（TMGR-423／424）で役割分離・差し戻し・2回目停止は確認済み。今回の実機検証では新しいJSON契約とCLIを通した動作を確認する。
