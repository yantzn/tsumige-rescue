# データ設計書: ゲーム別冒険記録の作成機能

対象チケット: TMGR-46 / TMGR-88（統合元 TMGR-90） / 機能要件: FR-M01
<!-- trace: FR-M01: data-design -->

## 1. 永続化方針

- ローカルファースト要件に従い、既存の `games.db`（アプリ専用 SQLite 領域）に冒険記録テーブル `adventure_entries`（TBL-02）を追加する。
- 既存の `LocalGameRepository` と新規の `LocalAdventureEntryRepository` は共通の `AppDatabase` インスタンスを共有し、DB バージョン管理と接続ライフサイクルを一元化する。
- 外部通信は行わず、オフラインで完全に動作する。

## 2. テーブル定義 (TBL-02: adventure_entries)

Confluence「テーブル・ファイル要件定義書 v0.1」第3.2節に準拠する。

| カラム名 | データ型 | NULL許容 | 制約 / 説明 |
| --- | --- | --- | --- |
| id | TEXT | NOT NULL | 主キー（UUID v4形式） |
| game_id | TEXT | NOT NULL | `games.id` への論理外部キー（`ON DELETE CASCADE` 不使用） |
| played_on | TEXT | NOT NULL | 冒険日（ISO-8601 `YYYY-MM-DD` 形式、空白のみ不可） |
| comment | TEXT | NULL | 感想・出来事（任意、改行保持） |
| next_time_memo | TEXT | NULL | 次回プレイメモ（任意、非公開、改行保持） |
| created_at | INTEGER | NOT NULL | 作成日時（UNIXミリ秒エポック） |
| updated_at | INTEGER | NOT NULL | 更新日時（UNIXミリ秒エポック） |

### DDL定義

```sql
CREATE TABLE IF NOT EXISTS adventure_entries (
  id TEXT PRIMARY KEY NOT NULL,
  game_id TEXT NOT NULL CHECK (length(trim(game_id)) > 0),
  played_on TEXT NOT NULL CHECK (length(trim(played_on)) > 0),
  comment TEXT,
  next_time_memo TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_adventure_entries_game_played
  ON adventure_entries(game_id, played_on DESC, created_at DESC, id ASC);
```

## 3. スキーマ移行（DB version 1 → 2）と復旧方針

- **新規インストール（`onCreate`, version 2）**:
  - `games` テーブルおよび `idx_games_created_at` を作成する（v1 と完全同一）。
  - `adventure_entries` テーブルおよび `idx_adventure_entries_game_played` を作成する。
- **既存端末からのアップグレード（`onUpgrade`, oldVersion < 2）**:
  - 既存の `games` テーブルおよびレコードには一切変更・削除を行わない。
  - `CREATE TABLE IF NOT EXISTS adventure_entries (...)` と `CREATE INDEX IF NOT EXISTS idx_adventure_entries_game_played ...` のみを実行する。
- **異常時・復旧**:
  - `sqflite` の `onUpgrade` は SQLite トランザクション内で実行されるため、途中で失敗した場合は v1 の状態にロールバックされ、既存の `games` データは保護される。
  - テストでは v1 スキーマで実ファイル DB を作成しゲームを登録した後、v2 で再オープンして既存ゲームがそのまま残り、冒険記録を追加・永続化できることを検証する。

## 4. 整合性と保全性

- **別ゲームへの誤表示・誤紐付け防止**:
  - 登録時: トランザクション内で `SELECT id FROM games WHERE id = ?` を実行し、対象ゲームが存在する場合のみ `INSERT INTO adventure_entries` を実行する。存在しない場合は `StateError` をスローし、孤立レコードの生成を防ぐ。
  - 取得時: 必ず `SELECT * FROM adventure_entries WHERE game_id = ? ORDER BY played_on DESC, created_at DESC, id ASC` をパラメータバインドで実行し、別ゲームの記録が混入しないことを保証する。
<!-- trace: AC-TMGR-46-1: data-design -->
- **同一ゲーム・同日複数件と任意項目省略**:
  - `(game_id, played_on)` に一意制約は設けず、同一ゲーム・同一日付の複数記録を許容する。
  - `comment`・`next_time_memo` は NULL 許容とし、写真（FR-M02 対象外）・感想・次回メモがいずれも未入力でも保存可能とする。
<!-- trace: AC-TMGR-46-2: data-design -->
- **既存データ保護と段階的削除連携**:
  - 新規追加はトランザクション内で実行し、失敗時はロールバックして既存のゲームおよび他の冒険記録に影響を与えない。
  - `ON DELETE CASCADE` は使用せず、`LocalAdventureEntryRepository` が `GameRelatedRecordGateway` を実装して `SELECT COUNT(*) FROM adventure_entries WHERE game_id = ?` と `DELETE FROM adventure_entries WHERE game_id = ?` を提供することで、FR-G05 のゲーム削除確認ダイアログおよび段階的削除と整合させる。
<!-- trace: AC-TMGR-46-3: data-design -->

## 5. 変更履歴

| 日付       | チケット | 内容 |
| ---------- | -------- | ---- |
| 2026-12-01 | TMGR-88  | 初版作成（TBL-02 `adventure_entries` 定義、DB v1→v2 移行、整合性・段階的削除連携） |
