# データ設計書: ゲーム別冒険アルバム閲覧・日付別時系列表示・写真と感想の一体表示機能

対象チケット: TMGR-52 / TMGR-103（統合元 TMGR-106）、TMGR-54 / TMGR-105（統合元 TMGR-108）、TMGR-53 / TMGR-104（統合元 TMGR-109） / 機能要件: FR-A01・FR-A02・FR-A03
<!-- trace: FR-A01: data-design -->
<!-- trace: FR-A02: data-design -->
<!-- trace: FR-A03: data-design -->

## 1. 永続化・参照方針

- ローカルファースト要件に従い、既存の `games.db`（SQLite スキーマバージョン 3：`games` / `adventure_entries` / `media_assets`）およびアプリ専用永続管理領域（`media/original/{mediaId}.{ext}`）を **読み取り専用** で参照する。
- Confluence「テーブル・ファイル要件定義書 v0.1」第5章・第6章・第12章の方針に従い、独立したアルバムマスタテーブルや日付別インデックス補助テーブル・並び順永続テーブル・一体表示用補助テーブルは新設せず、既存の 3 テーブルからゲーム別記録一覧・画像参照（`media_assets`）・アルバム一覧集計を取得し、日付別グルーピング・時系列順切替・写真と感想の一体表示モデル導出はすべて Domain 層の純粋関数で実行する。
- したがって TMGR-103・TMGR-105（FR-A02）・TMGR-104（FR-A03）では **DB スキーマ変更およびマイグレーションは発生しない（`AppDatabase.schemaVersion = 3` を維持）**。
- 外部通信は行わず、オフラインで完全に完結する。

## 2. 参照対象テーブルと既存インデックスの活用

既存テーブル（TBL-01 `games`、TBL-02 `adventure_entries`、TBL-03 `media_assets`）の定義は変更せず、以下の既存インデックスを活用する。

| テーブル | 活用するインデックス | 用途 |
| --- | --- | --- |
| `games` | `idx_games_created_at (created_at DESC)` | SC-18 アルバム一覧の登録ゲーム取得（`created_at DESC, id ASC`） |
| `adventure_entries` | `idx_adventure_entries_game_played (game_id, played_on DESC, created_at DESC, id ASC)` | SC-07 ゲーム別冒険記録の絞り込みと時系列安定ソート取得（同日複数記録を含む全件取得）、SC-18 の `GROUP BY game_id` 件数・`MAX(played_on)` 集計 |
| `media_assets` | `idx_media_assets_entry_sort (entry_id, sort_order ASC, id ASC)` | SC-07 記録別画像の順序取得、SC-18 代表写真の抽出 |

## 3. クエリ設計・日付グルーピングデータ契約と整合性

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
   - `played_on` は ISO-8601 `YYYY-MM-DD` 固定長文字列のため、`MAX(played_on)` および文字列比較順序は暦上の日付順序と完全に一致する。
   - 記録が存在しないゲームは結果行を持たないため、Dart 側で `entryCount = 0`, `latestPlayedOn = null` として補完し、0件ゲームも欠落させず一覧に含める。
<!-- trace: AC-TMGR-52-1: data-design -->
3. **ゲーム別代表写真候補の一括取得**:
   ```sql
   SELECT e.game_id AS album_game_id, m.*
   FROM media_assets m
   INNER JOIN adventure_entries e ON e.id = m.entry_id
   ORDER BY e.played_on DESC, e.created_at DESC, e.id ASC, m.sort_order ASC, m.id ASC;
   ```
   - Dart 側で `coverByGameId.putIfAbsent(gameId, () => MediaAsset.fromMap(row))` を実行し、各ゲームの最新写真（先頭1枚）のみを抽出する。

### 3.2 SC-07 ゲーム別冒険記録取得クエリおよび日付別・同日複数記録のデータ契約

1. **対象ゲーム存在確認**:
   ```sql
   SELECT id, title, platform, play_status, created_at, updated_at
   FROM games
   WHERE id = ?;
   ```
   - 0件の場合は `null` を返し、Controller 側で削除済み／未存在ゲームとして安全案内へ遷移する。
2. **対象ゲームの冒険記録取得（同日複数記録の全件安定取得）**:
   ```sql
   SELECT id, game_id, played_on, comment, next_time_memo, created_at, updated_at
   FROM adventure_entries
   WHERE game_id = ?
   ORDER BY played_on DESC, created_at DESC, id ASC;
   ```
   - `adventure_entries` に `(game_id, played_on)` の UNIQUE 制約は設定されておらず（FR-M01〜M07 / FR-A02 仕様）、同一ゲーム・同一日付に複数レコードを無制限に保存・取得できる。
   - `ORDER BY played_on DESC, created_at DESC, id ASC` により、同日複数記録も欠落・順序不定なく安定取得される。
   - 必ずパラメータバインド（`whereArgs: [gameId]`）を使用し、SQL インジェクションおよび他ゲーム混入を防止する。
3. **対象ゲームの添付画像一括取得**:
   ```sql
   SELECT m.*
   FROM media_assets m
   INNER JOIN adventure_entries e ON e.id = m.entry_id
   WHERE e.game_id = ?
   ORDER BY m.entry_id ASC, m.sort_order ASC, m.id ASC;
   ```
   - 同一日付に複数記録が存在し、それぞれに複数枚の画像が紐付く場合も、`entry_id` をキーとして正確に各 `AdventureEntry` へ結合する（同日別記録への画像誤結合を防止）。
4. **Domain 層の日付グルーピング契約（FR-A02）**:
   - 取得済み `List<AdventureEntry>` の各 `playedOn` は `AdventureEntry.normalizeDate`（`DateTime(year, month, day)`）で暦日に正規化されるため、時刻差・タイムゾーン差によって同一日の記録が別グループへ分裂しない。
   - グループキーは正規化 `playedOn`（ISO 表現 `YYYY-MM-DD`）とし、同一日付の全記録をリスト保持する（`SUM(group.entryCount) == entries.length` の無欠落契約）。
   - 同日内の並び順は `AlbumTimelineOrder.newestFirst` で `createdAt(UTC) DESC, id ASC`、`AlbumTimelineOrder.oldestFirst` で `createdAt(UTC) ASC, id ASC` として決定的に整列する。
   - FR-M04 による `adventure_entries.played_on` 更新（`UPDATE`）後は、次回 `getAlbumEntriesByGameId` 実行時に SQLite の最新 `played_on` から再グルーピングされ、日付見出しと時系列順が自動整合する。

5. **Domain 層の写真・感想一体表示データ契約（FR-A03）**:
   - `adventure_entries.comment`（NULL 許容）・`adventure_entries.next_time_memo`（NULL 許容）・`media_assets`（0 件以上）の任意の組み合わせ（全 8 パターン）を `AlbumEntryPresentation.fromEntry` で非破壊に読み取る。
   - 複数画像は `media_assets.sort_order ASC, id ASC` の順序を Domain 層でも防御的に保証した不変リストとして扱い、入力の `AdventureEntry` や DB レコードを一切改変しない。
   - 未保存・`NULL`・空白のみの項目は `null` として扱い、存在しない文章や写真を補完・捏造しない。

<!-- trace: AC-TMGR-52-2: data-design -->
<!-- trace: AC-TMGR-54-1: data-design -->
<!-- trace: AC-TMGR-54-2: data-design -->
<!-- trace: AC-TMGR-53-1: data-design -->
<!-- trace: AC-TMGR-53-2: data-design -->

## 4. ファイル参照の安全性とデータ保全・復旧

- **相対パス解決の検証（パストラバーサル防止）**:
  - `media_assets.original_path` は `media/original/{mediaId}.{ext}` 形式の相対パスのみを保持しており、表示時は必ず `MediaStorageService.resolveManagedFilePath(relativePath)` を経由する。
  - `..`・絶対パス・バックスラッシュ・制御文字を含む不正パス、および管理ルート配下を指さないパス・シンボリックリンクは `null` を返して読み込みを遮断する。
- **画像ファイル欠損時の継続性（TF-C06）**:
  - DB の `media_assets` 行が残っていても実体ファイルが欠損・破損している場合、`resolveManagedFilePath` が `null` を返すか `Image.file` の `errorBuilder` が代替枠を描画するため、DB レコードを勝手に削除せず同日他記録を含む冒険記録の閲覧を継続できる。
- **既存データ・元写真の不変性（`AC-TMGR-52-3` / `AC-TMGR-54-3` / `AC-TMGR-53-3`）**:
  - `LocalAdventureAlbumRepository` は `SELECT` クエリのみを実行し、`INSERT` / `UPDATE` / `DELETE` を一切実行しない。
  - 日付別グルーピング、時系列順切替（新しい順／古い順）、および写真・日付・感想一体表示モデルの構築はすべてインメモリ派生処理であり、DB・管理コピー画像・端末元写真を一切変更・削除しない。
  - アプリ再起動後も同一の `games.db` とアプリ専用永続領域から全ゲーム・同日複数記録および写真なし／文章なし／複数写真を含む全冒険記録・画像参照がそのまま復元される。
- **スキーマ移行・復旧方針**:
  - スキーマバージョンは v3 のまま維持する。既存の v1→v3 / v2→v3 移行ロジックは変更せず、既存テストで引き続き回帰保護する。

<!-- trace: AC-TMGR-52-3: data-design -->
<!-- trace: AC-TMGR-54-3: data-design -->
<!-- trace: AC-TMGR-53-3: data-design -->

## 5. 変更履歴

| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-12-19 | TMGR-103 | 初版作成（FR-A01 / TMGR-52 / 統合元 TMGR-106：スキーマ v3 非変更・SC-18 一括集計クエリ・SC-07 ゲーム別読み取りクエリ・パス検証・読み取り専用データ保全を定義） |
| 2026-12-28 | TMGR-105 | FR-A02（TMGR-54 / 統合元 TMGR-108）追加：スキーマ v3 非変更確認、同日複数記録の全件安定取得・画像 `entry_id` 結合・Domain 層日付グルーピング無欠落契約・FR-M04 日付変更後の再整合・インメモリ時系列切替によるデータ不変性を追記 |
| 2026-12-30 | TMGR-104 | FR-A03（TMGR-53 / 統合元 TMGR-109）追加：スキーマ v3 非変更確認、`comment`/`next_time_memo` NULL 許容と `media_assets` 0..N 件の全 8 組み合わせ非破壊読み取り、`sort_order ASC, id ASC` 防御保証、未保存項目の非捏造契約を追記 |
