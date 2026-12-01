# データ設計書: ゲーム手動登録機能

対象チケット: TMGR-40・TMGR-79・TMGR-41・TMGR-80・TMGR-42・TMGR-84・TMGR-43・TMGR-86・TMGR-44・TMGR-87 / 機能要件: FR-G01・FR-G02・FR-G03・FR-G04・FR-G05
<!-- trace: FR-G02: data-design -->
<!-- trace: FR-G03: data-design -->
<!-- trace: FR-G04: data-design -->
<!-- trace: FR-G05: data-design -->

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

## 7. 一覧表示・タイトル検索とデータ保全（FR-G04 / TMGR-86）
- 既存の `TBL-01: games`（`created_at DESC` インデックス含む）をそのまま参照し、DBスキーマ変更・マイグレーションは行わない。
- タイトル検索は `getGames()` で取得済みのドメインエンティティに対する読み取り専用の絞り込み（`Game.matchesTitleQuery`）として実装するため、SQLite への書き込みや既存レコードの改変・削除は一切発生しない。
- SQL `LIKE` 句にユーザー入力を直接埋め込まないため、`%`・`_` などのワイルドカード文字を含む検索語でも安全にリテラル検索でき、SQLインジェクションリスクを排除する。
- `loadGames()` の取得に失敗した場合も、既に保持している一覧データおよび SQLite 上の既存レコードを消去・破壊せず、エラー通知と再試行を提供する。
<!-- trace: AC-TMGR-43-1: data-design -->
<!-- trace: AC-TMGR-43-2: data-design -->
<!-- trace: AC-TMGR-43-3: data-design -->

## 8. 登録ゲームの削除と関連記録の段階的削除・データ保全（FR-G05 / TMGR-87）
- 既存の `TBL-01: games` をそのまま利用し、DBスキーマ変更・マイグレーションおよび外部キーへの `ON DELETE CASCADE` 設定は行わない（Confluence テーブル・ファイル要件定義書 v0.1 第8章・TF-D06 および人間承認方針に準拠）。
- 削除前に対象ゲームIDに紐付く関連記録件数を `GameRelatedRecordGateway.countRelatedRecords(gameId)` で参照し、確認ダイアログに対象ゲーム名と関連記録件数への影響を明示する。キャンセル時は書き込み操作を一切行わず、対象ゲームと関連記録の両方を保持する。
- 削除確定時は段階的削除として、まず `GameRelatedRecordGateway.deleteRelatedRecords(gameId)` を実行し、成功した場合のみ `LocalGameRepository.deleteGame(gameId)` を実行する。
- `LocalGameRepository.deleteGame(id)` はトランザクション内で `DELETE FROM games WHERE id = ?` をパラメータバインドで実行する。削除対象行が0件の場合は `StateError` をスローし、他レコードへ影響を与えない。
- 関連記録削除が失敗した場合はゲーム本体削除へ進まず処理を中断し、ゲーム本体削除が失敗した場合もエラーを通知して既存一覧および他ゲームレコードを保護する。
- 現時点の DB には `adventure_entries` / `media_assets` テーブルが未実装のため、本番既定実装は `NoopGameRelatedRecordGateway`（件数0・削除無処理）とし、将来の冒険記録・画像テーブル導入時に補償可能な段階的削除実装へ差し替える設計境界を確保する。
<!-- trace: AC-TMGR-44-1: data-design -->
<!-- trace: AC-TMGR-44-2: data-design -->
<!-- trace: AC-TMGR-44-3: data-design -->

## 9. 変更履歴
| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-11-29 | TMGR-40 | 初版作成（TBL-01 games 定義・整合性方針） |
| 2026-11-30 | TMGR-79 | 古書調スタイル適用に伴うデータモデル非変更・互換性維持を明記 |
| 2026-11-30 | TMGR-80 | FR-G02 に伴う `platform` 更新トランザクション・NULL許容（空欄クリア）・`created_at` 保持方針を追加 |
| 2026-12-01 | TMGR-84 | FR-G03 に伴う `play_status` 5状態の永続化・後方互換・他項目保持方針を追加 |
| 2026-12-01 | TMGR-86 | FR-G04 に伴う読み取り専用タイトル検索・スキーマ非変更・取得失敗時データ保全方針を追加 |
| 2026-12-01 | TMGR-87 | FR-G05 に伴う段階的削除（`ON DELETE CASCADE` 不使用）・`DELETE FROM games WHERE id = ?` トランザクション・失敗時データ保全方針を追加 |
