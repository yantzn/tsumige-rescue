# データ設計書: ゲーム手動登録機能

対象チケット: TMGR-40・TMGR-79 / 機能要件: FR-G01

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

## 5. 変更履歴
| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-11-29 | TMGR-40 | 初版作成（TBL-01 games 定義・整合性方針） |
| 2026-11-30 | TMGR-79 | 古書調スタイル適用に伴うデータモデル非変更・互換性維持を明記 |
