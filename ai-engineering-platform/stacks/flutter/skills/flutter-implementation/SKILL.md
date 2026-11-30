---
name: flutter-implementation
description: TMGRのFlutter実装と品質確認で使用する。
---

承認済み設計とFlutter方式規約を入力に実装する。ViewからSQL・ファイルを直接操作せず、Domainをフレームワーク非依存に保つ。設計逸脱やデータ保護の不明点は BLOCKED。

画面変更では docs/designs/asset-reference/README.md と対象の画面設計を確認する。採用済み素材を app/assets/ に配置し pubspec.yaml に登録する。素材不足は報告し、承認なしに新規生成・差し替えを行わない。実装画面のキャプチャを同一状態の参照プレビューと比較し、差分を報告する。
