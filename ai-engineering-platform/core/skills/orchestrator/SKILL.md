---
name: orchestrator
description: TMGRのorchestrator工程で使用する。
---

入力：TMGRキー、受入条件、関連要件、リポジトリ状態。
出力：工程計画、担当割当、状態履歴、検証証跡、PR要約。
状態：PLANNED、DESIGNED、DESIGN_REVIEWED、IMPLEMENTED、TESTED、REVIEWED、FIXED、FIX_VERIFIED、PR_READY、BLOCKED。
要件欠落、権限不足、P0/P1、CI失敗、修正失敗の繰り返しでは停止する。チケット・ブランチ単位で重複実行を防ぐ。
説明、報告、PRタイトル・本文・コメントは日本語とする。

## 完了・失敗
根拠と対象SHAを記録する。必須入力や証跡が不足する場合は BLOCKED として統括へ返す。

要件照合 → 設計 → 設計レビュー → 実装 → QA → コードレビュー → 対象時のセキュリティレビュー → 最終ゲート → PR・CIの順に進める。設計・コードの指摘は fix と fix-verification に渡し、合格後に該当ゲートへ戻る。同一指摘の修正が2回失敗したら停止し、人間へ相談する。必須CI成功・P0/P1未解決ゼロ・設計追跡を確認し、マージは人間が承認する。

要件確認時に atlassian-integration でスナップショットを採取する。PR_READY に進む直前に Verify を実行し、終了コード0かつ PASS の証跡を残す。変更・取得失敗・証跡なしは BLOCKED。差分は人間と確認し、承認した要件で新しいスナップショットを採取する。

工程境界で checkpoint-management を適用する。中断後は現在のHEADと最新照合済みの要件ハッシュを確認してから再開する。PR作成前は既存PRを確認し、新規作成が必要な場合は予約の PASS を確認する。

工程ごとの呼び出しと分岐は docs/designs/ai-engineering-platform/orchestration/skill-routing.md に従う。quality-gate で判定し、失敗時は failure-analysis で再試行可否を判断する。各判定を対象SHA・指摘ID・入力と出力の参照先に結び付ける。

工程を更新する前に docs/designs/ai-engineering-platform/orchestration/transition-gate.md に従って transition_gate.py を実行する。終了コード0と候補工程への PASS を確認した場合だけ進める。BLOCKED・実行不能・証跡不足の場合は停止する。工程、指摘IDと失敗回数は履歴から取得し、再試行時にリセットしない。

修正検証の受領時は docs/designs/ai-engineering-platform/review/review-evidence.md に従って validate_fix_verification.py を先に実行する。FAIL は同じ指摘の修正へ、BLOCKED は停止、PASS は該当レビューの再実施へ進める。再試行に失敗した回数を保持し、今回の検証結果を二重に数えない。
