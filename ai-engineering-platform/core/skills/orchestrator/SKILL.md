---
name: orchestrator
description: TMGRのorchestrator工程で使用する。
---

入力：TMGRキー、受入条件、関連要件、リポジトリ状態。
出力：工程計画、担当割当、状態履歴、検証証跡、PR要約。
状態：PLANNED、DESIGNED、DESIGN_REVIEWED、IMPLEMENTED、TESTED、REVIEWED、FIXED、FIX_VERIFIED、PR_READY、BLOCKED。
要件欠落、権限不足、P0/P1、CI失敗、修正失敗の繰り返しでは停止する。チケット・ブランチ単位で重複実行を防ぐ。
説明、報告、PRタイトル・本文・コメントは日本語とする。

着手時に git status -sb、git diff、git diff --cached を確認し、設計書・コードの編集前に対象チケット専用ブランチを確保する。既存の専用ブランチは安全に切り替えられることを確認して再利用する。main がクリーン、または未コミット差分が対象チケットだけの場合は、専用ブランチを作成して作業を引き継ぐ。他チケットの変更を安全に分離できない場合は変更を保持して BLOCKED とし、切り分け案を報告する。

## 完了・失敗
根拠と対象SHAを記録する。必須入力や証跡が不足する場合は BLOCKED として統括へ返す。

要件照合 → 設計 → 設計レビュー → 実装 → QA → コードレビュー → 対象時のセキュリティレビュー → 作業ブランチのコミット・push → CI証跡確認 → 最終ゲート → PR作成または更新 → PR上のCI確認の順に進める。設計・コードの指摘は fix と fix-verification に渡し、合格後に該当ゲートへ戻る。同一指摘の修正が2回失敗したら停止し、人間へ相談する。必須CI成功・P0/P1未解決ゼロ・設計追跡を確認し、マージは人間が承認する。

標準の開発依頼は、要件・設計・独立設計レビューから実装、開発チケット内の受入テスト、独立コードレビュー、該当時の独立セキュリティレビュー、指摘対応・独立修正検証・再レビューを経てPR作成または更新とCI確認まで進める。受入テスト完了後もレビューへ進む。レビューと修正検証は実装・修正担当から分離した読み取り専用コンテキストで行い、受入条件ごとの判定と証跡を残す。必須証跡が未取得なら BLOCKED として未達条件を報告する。標準開発依頼では対象チケットの変更だけを専用ブランチにコミットし、push と PR 操作を実施する。ローカル限定など依頼の制限を優先し、Jira更新は依頼で許可された範囲で行う。

要件確認時に atlassian-integration でスナップショットを採取する。PR_READY に進む直前に Verify を実行し、終了コード0かつ PASS の証跡を残す。変更・取得失敗・証跡なしは BLOCKED。差分は人間と確認し、承認した要件で新しいスナップショットを採取する。

工程境界で checkpoint-management を適用する。中断後は現在のHEADと最新照合済みの要件ハッシュを確認してから再開する。作業ブランチのpush後、同じブランチと対象HEADの必須CIを確認し、既存の品質・工程ゲートを通過した場合に PR_READY とする。PR操作前は同じ作業ブランチの既存PRを確認して再利用し、新規作成が必要な場合は PR_READY を保存して予約の PASS を確認する。PR作成・更新後は対象HEADの必須チェックを確認し、PR URL、チェック結果、残余リスクを報告する。必須チェックが失敗・取得不能の場合は未達理由を記録する。マージは人間が承認する。

工程ごとの呼び出しと分岐は docs/designs/ai-engineering-platform/orchestration/skill-routing.md に従う。quality-gate で判定し、失敗時は failure-analysis で再試行可否を判断する。各判定を対象SHA・指摘ID・入力と出力の参照先に結び付ける。

工程を更新する前に docs/designs/ai-engineering-platform/orchestration/transition-gate.md に従って transition_gate.py を実行する。終了コード0と候補工程への PASS を確認した場合だけ進める。BLOCKED・実行不能・証跡不足の場合は停止する。工程、指摘IDと失敗回数は履歴から取得し、再試行時にリセットしない。

修正検証の受領時は docs/designs/ai-engineering-platform/review/review-evidence.md に従って validate_fix_verification.py を先に実行する。FAIL は同じ指摘の修正へ、BLOCKED は停止、PASS は該当レビューの再実施へ進める。再試行に失敗した回数を保持し、今回の検証結果を二重に数えない。
