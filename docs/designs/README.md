# Markdown設計書の作成規約
製品設計は `docs/designs/<領域>/<機能>/` に置く。領域名と機能名は短い英小文字とハイフンを使う。同じ機能の設計を変更する場合は、既存のフォルダと設計書を更新する。

機能フォルダには、基本・詳細・テスト設計、適用時のデータ設計、要件追跡表を置く。機能を追加したら、この索引からリンクする。AEP基盤の設計・検証記録は `docs/designs/ai-engineering-platform/<テーマ>/` に置く。フォルダ名には内容が分かる名前を使い、チケットキーは本文や索引に記載する。
作成・更新前に、この索引と既存フォルダを確認して配置先を決める。チケットIDをフォルダ名・ファイル名に使わない。設計レビューへ渡す前に、変更ファイルのパスと索引リンクを確認する。
各設計書にはチケットキー、要件ID、対象・対象外、前提、設計、代替案、リスク、テスト対応、変更履歴を記載する。
本文は日本語とし、コード・識別子・パス・正式名称は原文を維持する。
設計変更とコード変更は同一PRでレビューする。

画面参照と画像・アニメーションは [画面・素材の参照表](asset-reference/README.md) を確認する。
## 製品機能

- ゲームライブラリ
  - [ゲームの手動登録・プラットフォーム・プレイ状態管理・一覧検索・編集削除](game-library/manual-registration/README.md)（FR-G01〜FR-G05・TMGR-40〜44・TMGR-79〜89）
- 冒険記録
  - [ゲーム別冒険記録の作成・画像追加・感想入力・日付指定/修正・次回メモ入力・編集/削除・任意項目省略](adventure-record/entry-creation/README.md)（FR-M01〜FR-M07・TMGR-45〜51・TMGR-88・TMGR-93〜95・TMGR-97〜98・TMGR-101・統合元 TMGR-90〜92・TMGR-96・TMGR-99〜100・TMGR-102）
- 冒険アルバム
  - [ゲーム別冒険アルバム閲覧・アルバム一覧・日付別時系列表示・写真と感想の一体表示](adventure-album/game-album/README.md)（FR-A01〜FR-A03・TMGR-52〜54・TMGR-103〜105・統合元 TMGR-106・TMGR-108・TMGR-109）

## AI開発基盤（AEP）

- 設計と要件追跡
  - [設計パッケージと要件追跡](ai-engineering-platform/design-process/design-package.md)（TMGR-414）
- 品質チェック
  - [Flutter品質チェック](ai-engineering-platform/quality-checks/flutter-quality.md)（TMGR-415）
- レビュー
  - [独立修正検証の証跡](ai-engineering-platform/review/review-evidence.md)（TMGR-416）
- チェックポイント
  - [チェックポイント保存](ai-engineering-platform/checkpoints/checkpoint-storage.md)（TMGR-426）
  - [中断再開とPR作成予約](ai-engineering-platform/checkpoints/checkpoint-resume.md)（TMGR-427）
- 工程管理
  - [工程ルーティング](ai-engineering-platform/orchestration/skill-routing.md)（TMGR-429）
  - [工程遷移ゲート](ai-engineering-platform/orchestration/transition-gate.md)（TMGR-430）
- 評価と改善
  - [回帰評価](ai-engineering-platform/evaluation/regression-evaluation.md)（TMGR-432）
  - [KPI記録と改善運用](ai-engineering-platform/evaluation/improvement.md)（TMGR-433）
