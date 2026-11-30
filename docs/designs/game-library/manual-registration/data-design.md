# データ設計書: ゲーム手動登録機能

対象チケット: TMGR-40・TMGR-79・TMGR-41・TMGR-80・TMGR-42・TMGR-84 / 機能要件: FR-G01・FR-G02・FR-G03
<!-- trace: FR-G02: data-design -->
<!-- trace: FR-G03: data-design -->

## 1. 永続化方針
ローカルファーストの要件に従い、端末内のSQLiteデータベースに構造化データを保存する。
外部通信を行わず、オフラインで完全に動作する。
sqfliteが返すアプリ専用データベース領域に `games.db` を作成する。DBを開けない場合は画面にエラーを通知し、揮発性ストレージへの切り替えは行わない。
<!-- trace: FR-G01: data-design -->

## 2. テーブル定義 (TBL-01: games)
利用者が登録したゲームの基本情報およびプレイ状態を保持する。

| カラム名 | データ型 | NULL許容 | 制約 / 説明 |
| --- | --- | --- | --- |
| id | TEXT | NOT NULL | 主キー（UUID v4形式） |
| title | TEXT | NOT NULL | ゲームタイトル（空白のみ不可） |
| platform | TEXT | NULL | プレイ機種名 |
| play_status | TEXT | NOT NULL | プレイ状態（notStarted, playing, paused, completed, abandoned） |
| created_at | INTEGER | NOT NULL | 作成日時（UNIXミリ秒エポック） |
| updated_at | INTEGER | NOT NULL | 更新日時（UNIXミリ秒エポック） |

### DDL定義
```sql
CREATE TABLE IF NOT EXISTS games (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  platform TEXT,
  play_status TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_games_created_at ON games(created_at DESC);
```

## 3. 整合性と保全性
- **必須項目検証**:
  - `title` はNOT NULL制約を持ち、空文字や空白のみはアプリケーション層で弾く。
  - `id` は新規作成時に一意なUUIDを付与する。
  - 登録後にアプリを再起動、または再検索した際にも同一IDで同一内容が正しく復元される。
<!-- trace: AC-TMGR-40-1: data-design -->
- **空状態とクエリ**:
  - `SELECT * FROM games ORDER BY created_at DESC`
  - レコードが0件の場合は空リストを返し、例外を発生させない。
<!-- trace: AC-TMGR-40-2: data-design -->
- **データ消失防止**:
  - 単一レコード追加はトランザクション下で実行する。
  - 途中でエラーが発生した場合はロールバックし、既存のテーブルや他ゲームレコードに影響を与えない。
<!-- trace: AC-TMGR-40-3: data-design -->

## 4. 古書調スタイル適用時のデータ影響（TMGR-79）
- TMGR-79 の変更は UI テーマおよび手動登録フォームの表現層に限定し、`games` テーブル構造・保存形式・既存データの互換性に変更は生じない。
<!-- trace: AC-TMGR-79-1: data-design -->

## 5. プラットフォーム更新とデータ保全（FR-G02 / TMGR-80）
- 既存の `TBL-01: games` の `platform TEXT`（NULL許容）をそのまま利用し、DBスキーマ変更・マイグレーションは行わない。
- 更新クエリ: `UPDATE games SET title = ?, platform = ?, play_status = ?, updated_at = ? WHERE id = ?` をトランザクション内で実行する。
- `id` および `created_at` は変更せず保持する。
- `platform` に空欄または空白のみが指定された場合は `NULL` として保存し、表示層で「未設定」として扱う。
- 更新対象IDが存在しない場合（更新行数 0）は例外として扱い、他レコードへ影響を与えない。
<!-- trace: AC-TMGR-41-1: data-design -->
<!-- trace: AC-TMGR-41-2: data-design -->
<!-- trace: AC-TMGR-41-3: data-design -->

## 6. プレイ状態管理とデータ保全（FR-G03 / TMGR-84）
- `TBL-01: games` の `play_status TEXT NOT NULL` に enum 名（`notStarted`, `playing`, `paused`, `completed`, `abandoned`）を保存する。DBスキーマ変更は不要。
- 表示文言の変更（「終了・断念」→「終了／断念」）はドメイン層の表示名のみであり、保存済みレコードの `abandoned` 値はそのまま互換維持される。
- `updateGame` で `play_status` を変更する際も `id`・`created_at`・未変更の `title`・`platform`・他ゲームレコードを保持する。
<!-- trace: AC-TMGR-42-1: data-design -->
<!-- trace: AC-TMGR-42-2: data-design -->
<!-- trace: AC-TMGR-42-3: data-design -->

## 7. 変更履歴
| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-11-29 | TMGR-40 | 初版作成（TBL-01 games 定義・整合性方針） |
| 2026-11-30 | TMGR-79 | 古書調スタイル適用に伴うデータモデル非変更・互換性維持を明記 |
| 2026-11-30 | TMGR-80 | FR-G02 に伴う `platform` 更新トランザクション・NULL許容（空欄クリア）・`created_at` 保持方針を追加 |
| 2026-12-01 | TMGR-84 | FR-G03 に伴う `play_status` 5状態の永続化・後方互換・他項目保持方針を追加 |
