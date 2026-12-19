# データ設計書: ゲーム別冒険記録の作成・画像追加・感想入力・日付指定/修正・次回メモ入力・編集/削除・任意項目省略機能

対象チケット: TMGR-46 / TMGR-88（統合元 TMGR-90）、TMGR-45 / TMGR-94（統合元 TMGR-91）、TMGR-47 / TMGR-93（統合元 TMGR-92）、TMGR-48 / TMGR-95（統合元 TMGR-96）、TMGR-49 / TMGR-97（統合元 TMGR-99）、TMGR-50 / TMGR-98（統合元 TMGR-102）、TMGR-51 / TMGR-101（統合元 TMGR-100） / 機能要件: FR-M01・FR-M02・FR-M03・FR-M04・FR-M05・FR-M06・FR-M07
<!-- trace: FR-M01: data-design -->
<!-- trace: FR-M02: data-design -->
<!-- trace: FR-M03: data-design -->
<!-- trace: FR-M04: data-design -->
<!-- trace: FR-M05: data-design -->
<!-- trace: FR-M06: data-design -->
<!-- trace: FR-M07: data-design -->

## 1. 永続化方針

- ローカルファースト要件に従い、既存の `games.db`（アプリ専用 SQLite 領域）に冒険記録テーブル `adventure_entries`（TBL-02）および画像参照テーブル `media_assets`（TBL-03）を管理する。
- 画像本体は DB の BLOB として保持せず、アプリ専用永続ディレクトリ配下の `media/original/{mediaId}.{ext}` に管理コピーとして保存し、`media_assets.original_path` に相対パス（POSIX形式 `media/original/{mediaId}.{ext}`）を保存する。
- 端末の元画像は読み取り専用とし、変更・移動・削除を行わない。
- 外部通信は行わず、オフラインで完全に動作する。

## 2. テーブル定義

### 2.1 TBL-02: adventure_entries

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

### 2.2 TBL-03: media_assets

Confluence「テーブル・ファイル要件定義書 v0.1」第3.3節に準拠する。

| カラム名 | データ型 | NULL許容 | 制約 / 説明 |
| --- | --- | --- | --- |
| id | TEXT | NOT NULL | 主キー（UUID v4形式） |
| entry_id | TEXT | NOT NULL | `adventure_entries.id` への論理外部キー（`ON DELETE CASCADE` 不使用） |
| original_path | TEXT | NOT NULL | アプリ管理領域内の相対パス（例: `media/original/{id}.jpg`） |
| thumbnail_path | TEXT | NULL | サムネイル相対パス（将来拡張用、FR-M02では `NULL`） |
| mime_type | TEXT | NOT NULL | 検証済み MIME タイプ（`image/jpeg` / `image/png` / `image/webp`） |
| file_size_bytes | INTEGER | NOT NULL | ファイルサイズ（1 バイト以上・上限 20MB 以下） |
| width | INTEGER | NULL | 画像横幅（任意・将来拡張用） |
| height | INTEGER | NULL | 画像縦幅（任意・将来拡張用） |
| sort_order | INTEGER | NOT NULL | 記録内の表示順（0始まりの整数） |
| created_at | INTEGER | NOT NULL | 登録日時（UNIXミリ秒エポック） |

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

CREATE TABLE IF NOT EXISTS media_assets (
  id TEXT PRIMARY KEY NOT NULL,
  entry_id TEXT NOT NULL CHECK (length(trim(entry_id)) > 0),
  original_path TEXT NOT NULL CHECK (length(trim(original_path)) > 0),
  thumbnail_path TEXT,
  mime_type TEXT NOT NULL CHECK (length(trim(mime_type)) > 0),
  file_size_bytes INTEGER NOT NULL CHECK (file_size_bytes > 0),
  width INTEGER,
  height INTEGER,
  sort_order INTEGER NOT NULL CHECK (sort_order >= 0),
  created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_media_assets_entry_sort
  ON media_assets(entry_id, sort_order ASC, id ASC);
```

## 3. ファイル配置とセキュリティ検証ルール（FILE-02）

- **論理配置**: `{appDocumentsDir}/media/original/{mediaId}.{ext}`
  - 相対パス保存形式: `media/original/{mediaId}.{ext}`（OS依存の絶対パスをDBに保存しない）
  - ファイル名: 利用者の元ファイル名を一切使用せず、`UUID v4` + 検証済み拡張子（`jpg` / `png` / `webp`）のみを使用する。
- **検証ルール**:
  - **存在・読込可否**: 選択元の画像ファイルが読み取り可能であること。存在しない・開けない場合は読込失敗エラーとする。
  - **ファイルサイズ**: `1 <= size <= 20 * 1024 * 1024`（20MB）。0バイトの空ファイルまたは 20MB 超の過大ファイルは拒否する。
  - **形式（マジックバイト検証）**: 先頭バイト列を確認し、以下のいずれかに一致する場合のみ許可する（拡張子偽装を防止）。
    - JPEG: `FF D8 FF` → `image/jpeg` / `.jpg`
    - PNG: `89 50 4E 47 0D 0A 1A 0A` → `image/png` / `.png`
    - WebP: 先頭4バイト `52 49 46 46`（`RIFF`）かつオフセット8〜11が `57 45 42 50`（`WEBP`）→ `image/webp` / `.webp`
  - **パス安全性検証**: 相対パスに `..`・`\`・先頭 `/`・制御文字・ドライブ文字を含めない。解決後の絶対パスがアプリ管理ルート（`{appDocumentsDir}/media/original`）の正規化パス配下にあることを検証する。
<!-- trace: AC-TMGR-45-1: data-design -->
<!-- trace: AC-TMGR-45-2: data-design -->

## 4. スキーマ移行（DB version 1 → 2 → 3）と復旧方針

- **新規インストール（`onCreate`, version 3）**:
  - `games`、`adventure_entries`、`media_assets` テーブルおよび各インデックスを作成する。
- **既存端末からのアップグレード（`onUpgrade`）**:
  - `oldVersion < 2`: `adventure_entries` テーブルおよびインデックスを作成する。
  - `oldVersion < 3`: `media_assets` テーブルおよびインデックスを作成する。
  - 既存の `games` および `adventure_entries` テーブル・レコードには一切変更・削除を行わない。
- **異常時・復旧**:
  - `sqflite` の `onUpgrade` は SQLite トランザクション内で実行されるため、途中で失敗した場合は直前バージョンへロールバックされ既存データは保護される。
  - テストでは v1→v3 および v2→v3 の実ファイル DB 移行を行い、既存の `games` と `adventure_entries` が完全に保持されたまま `media_assets` を保存・復元できることを検証する。

## 5. 整合性と保全性（TF-C01〜TF-C08）

- **別ゲームへの誤表示・誤紐付け防止**:
  - 登録時: トランザクション内で `SELECT id FROM games WHERE id = ?` を実行し、対象ゲームが存在する場合のみ `adventure_entries` と紐付く `media_assets` を INSERT する。
  - 取得時: 対象 `game_id` の `adventure_entries` を取得し、その `entry_id` 群に紐付く `media_assets` のみを `ORDER BY sort_order ASC, id ASC` で取得・結合する。別ゲームの記録・画像は一切混入しない。
<!-- trace: AC-TMGR-46-1: data-design -->
- **同一ゲーム・同日複数件・画像0〜複数枚と任意項目省略・改行保持**:
  - `(game_id, played_on)` に一意制約は設けず、同一ゲーム・同日の複数記録を許容する。
  - 画像0枚（`media_assets` 0件）でも、画像複数枚でも保存・表示可能とする。`sort_order` で選択順を保持する。
  - `comment` カラムは `TEXT NULL` とし、感想未入力または空白・改行のみの入力は `NULL` として保存する。本文がある場合は `\r\n` / `\r` を `\n` に統一した UTF-8 文字列をそのまま保存し、再読込時に内容と改行（連続空行・インデント含む）を完全一致で復元する。スキーマバージョン（v3）の変更は不要であり、既存レコードと添付画像（`media_assets`・管理コピー）を完全に保持する。
<!-- trace: AC-TMGR-46-2: data-design -->
<!-- trace: AC-TMGR-47-1: data-design -->
<!-- trace: AC-TMGR-47-2: data-design -->
- **DBとファイルの部分失敗補償・元画像と既存データ保護**:
  - 画像付き記録の保存手順:
    1. 選択された全画像候補に対して存在・容量・マジックバイトを検証し、管理コピーを `media/original/{mediaId}.{ext}` へ書き込む（一時リスト `createdRelativePaths` に記録）。
    2. 1枚でも検証またはコピーに失敗した場合、`createdRelativePaths` に記録した今回新規作成ファイルのみを削除し、例外をスローする（DB未更新、元画像・既存ファイル無傷）。
    3. SQLite トランザクション内で `games` 存在確認 → `adventure_entries` INSERT → `media_assets` INSERT を実行する。
    4. DB トランザクションが失敗した場合、ロールバックに加えて `createdRelativePaths` のファイルのみを補償削除する（元画像・既存DB・既存画像ファイル無傷）。
  - **段階的削除連携（FR-G05）**:
    - `deleteEntriesByGameId(gameId)` はトランザクション内で対象 `game_id` の `adventure_entries.id` を取得し、紐付く `media_assets` の `original_path` を控えたうえで `media_assets` と `adventure_entries` を削除し、コミット成功後に対象の管理コピーファイルのみを削除する（他ゲームのデータ・ファイルおよび端末の元画像は一切変更・削除しない）。
  - **ファイル欠損時の耐障害性（TF-C06）**:
    - 読み込み時に管理コピーファイルが欠損していても例外でクラッシュさせず、UI 側で代替表示を行う。
  - **冒険日の部分更新と時系列順序の一貫性（FR-M04）**:
    - 日付修正時は SQLite トランザクション内で `UPDATE adventure_entries SET played_on = ?, updated_at = ? WHERE id = ?` のみを実行する。`played_on` は ISO-8601 の `YYYY-MM-DD` 固定長文字列で保存されるため、既存の複合インデックス `idx_adventure_entries_game_played(game_id, played_on DESC, created_at DESC, id ASC)` による時系列順ソートがそのまま機能し、スキーマバージョン（v3）の変更は不要。
    - `comment`・`next_time_memo`・`created_at`・`game_id` および `media_assets` テーブル・アプリ管理コピー画像ファイルには一切変更を加えない。対象 `id` が存在しない場合（更新件数 0 件）は `StateError` をスローしてロールバックする。
  - **次回プレイメモの任意保存・基本再開カード向け参照と非補完（FR-M05）**:
    - `next_time_memo` カラムは既存の `TEXT NULL` をそのまま使用するため、スキーマバージョン（v3）の変更は不要であり、既存のゲーム・冒険記録・感想・添付画像・管理コピーを完全に保持する。
    - 未入力または空白・改行・全角スペースのみの入力は `NULL` として保存し、架空の予定やダミー文字列を DB に書き込まない。本文がある場合は `\r\n` / `\r` を `\n` に統一した UTF-8 文字列を改行保持のまま保存・復元する。
    - 基本再開カード向け直近次回メモ参照（`getLatestEntryWithNextTimeMemo(gameId)`）は、既存の複合インデックス `idx_adventure_entries_game_played(game_id, played_on DESC, created_at DESC, id ASC)` を用いて対象ゲームの `next_time_memo IS NOT NULL` レコードを時系列降順で走査し、最初に `hasNextTimeMemo`（`trim().isNotEmpty`）を満たす1件（および紐付く `media_assets`）を返す。該当レコードが0件の場合は `null` を返し、別ゲームのメモ混入や架空予定の補完を行わない。
  - **冒険記録の編集・単一記録削除と DB・画像ファイルの整合性保証（FR-M06）**:
    - 既存スキーマ（v3: `adventure_entries` / `media_assets`）を変更せず非破壊のまま維持する。
    - 編集時: (1) 新規追加画像のみ事前検証・管理領域コピー（`createdRelativePaths` 追跡）→ (2) SQLite トランザクション内で対象記録の存在確認（`id = ? AND game_id = ?`）→ `adventure_entries` 更新（`played_on`・`comment`・`next_time_memo`・`updated_at`、`id`/`game_id`/`created_at` 不変）→ 対象 `entry_id` の `media_assets` 差し替え（`sort_order` 0始まり連番）→ (3) DB コミット成功後にのみ、外された既存画像の管理コピーを `deleteManagedFiles` で安全に削除する。コピー失敗または DB 失敗時は `createdRelativePaths` のみを補償削除し、既存管理コピー・既存 DB・端末元画像を完全に保護する。
    - 単一記録削除時: SQLite トランザクション内で対象記録の存在確認（`id = ? AND game_id = ?`）→ 対象 `entry_id` の `media_assets` 相対パス控除 → `media_assets` 削除 → `adventure_entries` 削除（`ON DELETE CASCADE` 不使用）を実行し、DB コミット成功後にのみ対象管理コピー画像を削除する。他記録・他ゲーム・ゲーム本体・端末の元画像には一切触れない。
  - **任意項目全省略・日付のみ記録の永続化と必須制約・データ保全（FR-M07）**:
    - 既存スキーマ（v3: `adventure_entries` / `media_assets`）を変更せず非破壊のまま維持する。
    - `comment` および `next_time_memo` はいずれも `TEXT NULL` 許容であり、未入力・空文字・半角/全角スペース・タブ・改行のみの入力は新規登録（`saveEntry`）および編集更新（`updateEntry`）の双方で空文字ではなく `NULL` として正規化保存する。写真未選択（0枚）時は `media_assets` に不要行を一切作成しない。
    - 一方、必須項目である `game_id`（`CHECK (length(trim(game_id)) > 0)` およびトランザクション内 `games` 存在確認）と `played_on`（`CHECK (length(trim(played_on)) > 0)` および ISO-8601 実在日形式）は引き続き厳格に検証し、削除済み・未存在ゲームへの孤立レコード作成を拒否する。
    - 任意項目全省略の日付のみ記録を追加しても、同一ゲームの既存記録・添付画像・過去の直近次回メモ（`getLatestEntryWithNextTimeMemo` 参照対象）・他ゲーム記録・端末の元画像は一切変更・消失しない。既存記録を編集して全任意項目をクリアした場合のみ、DB コミット成功後に当該記録から外された旧管理コピー画像だけを削除する。
<!-- trace: AC-TMGR-46-3: data-design -->
<!-- trace: AC-TMGR-45-3: data-design -->
<!-- trace: AC-TMGR-47-3: data-design -->
<!-- trace: AC-TMGR-48-1: data-design -->
<!-- trace: AC-TMGR-48-2: data-design -->
<!-- trace: AC-TMGR-48-3: data-design -->
<!-- trace: AC-TMGR-49-1: data-design -->
<!-- trace: AC-TMGR-49-2: data-design -->
<!-- trace: AC-TMGR-49-3: data-design -->
<!-- trace: AC-TMGR-50-1: data-design -->
<!-- trace: AC-TMGR-50-2: data-design -->
<!-- trace: AC-TMGR-50-3: data-design -->
<!-- trace: AC-TMGR-51-1: data-design -->
<!-- trace: AC-TMGR-51-2: data-design -->
<!-- trace: AC-TMGR-51-3: data-design -->

## 6. 変更履歴

| 日付       | チケット | 内容 |
| ---------- | -------- | ---- |
| 2026-12-01 | TMGR-88  | 初版作成（TBL-02 `adventure_entries` 定義、DB v1→v2 移行、整合性・段階的削除連携） |
| 2026-12-01 | TMGR-94  | TBL-03 `media_assets` 定義、DB v2→v3 移行、FILE-02 管理コピー・マジックバイト/容量/パス検証・部分失敗補償・段階的削除連携を追加 |
| 2026-12-01 | TMGR-93  | FR-M03 / TMGR-47 対応（`comment` カラムの NULL 許容・改行コード統一正規化・スキーマ非破壊維持を明記） |
| 2026-12-02 | TMGR-95  | FR-M04 / TMGR-48 対応（`played_on`/`updated_at` 部分更新・既存複合インデックスによる時系列ソート・スキーマ非破壊維持と添付画像/本文保全を明記） |
| 2026-12-02 | TMGR-97  | FR-M05 / TMGR-49 対応（`next_time_memo` の NULL 許容・改行保持・スキーマ非破壊維持・基本再開カード向け直近次回メモ参照クエリと未登録時 `null` 返却を明記） |
| 2026-12-08 | TMGR-98  | FR-M06 / TMGR-50 対応（編集時のトランザクション更新・新規コピー補償削除・コミット後旧管理コピー削除、単一記録の段階削除と管理コピー削除を明記） |
| 2026-12-19 | TMGR-101 | FR-M07 / TMGR-51 対応（任意項目全省略・空白のみ入力時の `NULL` 永続化・`media_assets` 0件維持・必須制約維持・既存記録と直近次回メモおよび元画像の保全を明記） |
