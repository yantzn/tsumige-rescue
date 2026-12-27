# データ設計書: ゲーム別冒険アルバム閲覧機能

対象チケット: TMGR-52 / TMGR-103（統合元 TMGR-106） / 機能要件: FR-A01
<!-- trace: FR-A01: data-design -->

## 1. 永続化・参照方針

- ローカルファースト要件に従い、既存の `games.db`（SQLite スキーマバージョン 3：`games` / `adventure_entries` / `media_assets`）およびアプリ専用永続管理領域（`media/original/{mediaId}.{ext}`）を **読み取り専用** で参照する。
- Confluence「テーブル・ファイル要件定義書 v0.1」第5章の推奨方針に従い、独立したアルバムマスタテーブルは新設せず、既存の 3 テーブルからゲーム別記録一覧とアルバム一覧集計（件数・最終記録日・代表写真）を動的に取得する。
- したがって本チケット（TMGR-103）では **DB スキーマ変更およびマイグレーションは発生しない（`AppDatabase.schemaVersion = 3` を維持）**。
- 外部通信は行わず、オフラインで完全に完結する。

## 2. 参照対象テーブルと既存インデックスの活用

既存テーブル（TBL-01 `games`、TBL-02 `adventure_entries`、TBL-03 `media_assets`）の定義は変更せず、以下の既存インデックスを活用する。

| テーブル | 活用するインデックス | 用途 |
| --- | --- | --- |
| `games` | `idx_games_created_at (created_at DESC)` | SC-18 アルバム一覧の登録ゲーム取得（`created_at DESC, id ASC`） |
| `adventure_entries` | `idx_adventure_entries_game_played (game_id, played_on DESC, created_at DESC, id ASC)` | SC-07 ゲーム別冒険記録の絞り込みと時系列順取得、SC-18 の `GROUP BY game_id` 件数・`MAX(played_on)` 集計 |
| `media_assets` | `idx_media_assets_entry_sort (entry_id, sort_order ASC, id ASC)` | SC-07 記録別画像の順序取得、SC-18 代表写真の抽出 |

## 3. クエリ設計と整合性契約

### 3.1 SC-18 ゲーム別アルバム一覧集計クエリ（N+1 回避）

1. **登録ゲーム一覧取得**:
   ```sql
   SELECT id, title, platform, play_status, created_at, updated_at
   FROM games
   ORDER BY created_at DESC, id ASC;
   ```
2. **ゲーム別記録件数・最終記録日集計**:
   ```sql
   SELECT game_id, COUNT(*) AS entry_count, MAX(played_on) AS latest_played_on
   FROM adventure_entries
   GROUP BY game_id;
   ```
   - `played_on` は ISO-8601 `YYYY-MM-DD` 固定長文字列のため、`MAX(played_on)` は暦上の最新日付と完全に一致する。
   - 記録が存在しないゲームは結果行を持たないため、Dart 側で `entryCount = 0`, `latestPlayedOn = null` として補完し、0件ゲームも欠落させず一覧に含める。
<!-- trace: AC-TMGR-52-1: data-design -->
3. **ゲーム別代表写真候補の一括取得**:
   ```sql
   SELECT e.game_id AS game_id, m.*
   FROM media_assets m
   INNER JOIN adventure_entries e ON e.id = m.entry_id
   ORDER BY e.played_on DESC, e.created_at DESC, e.id ASC, m.sort_order ASC, m.id ASC;
   ```
   - Dart 側で `coverByGameId.putIfAbsent(gameId, () => MediaAsset.fromMap(row))` を実行し、各ゲームの最新写真（先頭1枚）のみを抽出する。
   - 写真を持たないゲームは `coverMediaAsset = null` となり、UI 側で古書表紙プレースホルダーを表示する。

### 3.2 SC-07 ゲーム別冒険記録取得クエリ（別ゲーム非混入）

1. **対象ゲーム存在確認**:
   ```sql
   SELECT id, title, platform, play_status, created_at, updated_at
   FROM games
   WHERE id = ?;
   ```
   - 0件の場合は `null` を返し、Controller 側で削除済み／未存在ゲームとして安全案内へ遷移する。
2. **対象ゲームの冒険記録取得**:
   ```sql
   SELECT id, game_id, played_on, comment, next_time_memo, created_at, updated_at
   FROM adventure_entries
   WHERE game_id = ?
   ORDER BY played_on DESC, created_at DESC, id ASC;
   ```
   - 必ずパラメータバインド（`whereArgs: [gameId]`）を使用し、SQL インジェクションおよび他ゲーム混入を防止する。
   - `gameId` が空文字・空白のみの場合はクエリ実行前に `ArgumentError` で拒否する。
3. **対象ゲームの添付画像一括取得**:
   ```sql
   SELECT m.*
   FROM media_assets m
   INNER JOIN adventure_entries e ON e.id = m.entry_id
   WHERE e.game_id = ?
   ORDER BY m.entry_id ASC, m.sort_order ASC, m.id ASC;
   ```
   - 対象ゲームに属する `adventure_entries` と内部結合した `media_assets` のみを取得し、各 `AdventureEntry.mediaAssets` へ結合する。

<!-- trace: AC-TMGR-52-2: data-design -->

## 4. ファイル参照の安全性とデータ保全・復旧

- **相対パス解決の検証（パストラバーサル防止）**:
  - `media_assets.original_path` は `media/original/{mediaId}.{ext}` 形式の相対パスのみを保持しており、表示時は必ず `MediaStorageService.resolveManagedFilePath(relativePath)` を経由する。
  - `..`・絶対パス・バックスラッシュ・制御文字を含む不正パス、および管理ルート配下を指さないパスは `null` を返して読み込みを遮断する。
- **画像ファイル欠損時の継続性（TF-C06）**:
  - DB の `media_assets` 行が残っていても実体ファイルが欠損・破損している場合、`resolveManagedFilePath` が `null` を返すか `Image.file` の `errorBuilder` が代替枠を描画するため、DB レコードを勝手に削除せず冒険記録の閲覧を継続できる。
- **既存データ・元写真の不変性（`AC-TMGR-52-3`）**:
  - `LocalAdventureAlbumRepository` は `SELECT` クエリのみを実行し、`INSERT` / `UPDATE` / `DELETE` を一切実行しない。
  - `MediaStorageService.resolveManagedFilePath` は存在確認とパス解決のみを行い、管理コピーおよび端末の元写真ファイルを一切改変・削除しない。
  - アプリ再起動後も同一の `games.db` とアプリ専用永続領域から全ゲーム・冒険記録・画像参照がそのまま復元される。
- **スキーマ移行・復旧方針**:
  - スキーマバージョンは v3 のまま維持する。既存の v1→v3 / v2→v3 移行ロジックは変更せず、既存テストで引き続き回帰保護する。

<!-- trace: AC-TMGR-52-3: data-design -->

## 5. 変更履歴

| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-12-19 | TMGR-103 | 初版作成（FR-A01 / TMGR-52 / 統合元 TMGR-106：スキーマ v3 非変更・SC-18 一括集計クエリ・SC-07 ゲーム別読み取りクエリ・パス検証・読み取り専用データ保全を定義） |
