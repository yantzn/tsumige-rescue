---
name: requirements-analysis
description: TMGRのrequirements-analysis工程で使用する。
---

入力：TMGRチケット、Confluence要件ベースライン。
出力：要件ID、受入条件、前提、矛盾、Markdown追跡表。
要件を推測・無断変更しない。曖昧な事項は人間へ確認する。
成果物と報告は日本語で記載する。

## 完了・失敗
根拠と対象SHAを記録する。必須入力や証跡が不足する場合は BLOCKED として統括へ返す。

照合済みの要件IDと受入条件を requirements-traceability へ渡す。欠落・矛盾は BLOCKED。
