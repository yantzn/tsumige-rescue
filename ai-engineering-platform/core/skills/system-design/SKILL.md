---
name: system-design
description: TMGRのsystem-design工程で使用する。
---

入力：確認済み要件、アーキテクチャ規約。
出力：docs/designs/<領域>/<機能>/ 配下の基本・詳細・データ・テスト設計Markdown。既存機能は既存の設計を更新し、チケットキーと要件IDを本文・追跡表に記録する。配置の詳細は docs/designs/README.md に従う。
責務境界、状態遷移、外部IF、失敗復旧、DB移行、テストケース、設計判断を記述する。
Confluenceへ投稿しない。独立設計レビュー前に実装へ進まない。設計書本文は日本語とする。

## 完了・失敗
根拠と対象SHAを記録する。必須入力や証跡が不足する場合は BLOCKED として統括へ返す。

task-decomposition、requirements-traceability、test-design を適用する。設計パッケージの様式は docs/designs/TMGR-414/design-package.md を参照する。
