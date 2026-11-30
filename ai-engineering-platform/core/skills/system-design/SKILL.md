---
name: system-design
description: TMGRのsystem-design工程で使用する。
---

入力：確認済み要件、アーキテクチャ規約。
出力：docs/designs/<領域>/<機能>/ 配下の基本・詳細・データ・テスト設計Markdown。既存機能は既存の設計を更新し、チケットキーと要件IDを本文・追跡表に記録する。配置の詳細は docs/designs/README.md に従う。
作成・更新前に docs/designs/README.md の索引と既存フォルダを確認し、採用する配置先を作業計画に記録する。既存機能・テーマは同じ場所を使い、新規の場合は内容が分かる英小文字とハイフンの名前を付け、索引に追加する。チケットIDをフォルダ名・ファイル名に使わない。設計レビューへ渡す前に、変更ファイルのパスと索引リンクを確認する。
画面を設計する場合は docs/designs/asset-reference/README.md を確認し、画面ID・参照プレビュー・採用素材・不足素材を設計書に記録する。
責務境界、状態遷移、外部IF、失敗復旧、DB移行、テストケース、設計判断を記述する。
Confluenceへ投稿しない。独立設計レビュー前に実装へ進まない。設計書本文は日本語とする。

## 完了・失敗
根拠と対象SHAを記録する。必須入力や証跡が不足する場合は BLOCKED として統括へ返す。

task-decomposition、requirements-traceability、test-design を適用する。設計パッケージの様式は docs/designs/ai-engineering-platform/design-process/design-package.md を参照する。
