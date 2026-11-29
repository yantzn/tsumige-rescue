---
name: implementation
description: TMGRのimplementation工程で使用する。
---

入力：承認済み設計書、TMGRの作業範囲。
出力：実装コード、テスト、同期したMarkdown設計書。
自己承認しない。製品要件を無断変更しない。承認が必要な設計逸脱では停止する。
説明、コミットメッセージ、PRへの報告は日本語とする。

## 完了・失敗
根拠と対象SHAを記録する。必須入力や証跡が不足する場合は BLOCKED として統括へ返す。

Flutter変更では flutter-implementation を適用する。
