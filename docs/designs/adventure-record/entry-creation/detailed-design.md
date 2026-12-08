# 詳細設計書: ゲーム別冒険記録の作成・画像追加・感想入力・日付指定/修正・次回メモ入力機能

対象チケット: TMGR-46 / TMGR-88（統合元 TMGR-90）、TMGR-45 / TMGR-94（統合元 TMGR-91）、TMGR-47 / TMGR-93（統合元 TMGR-92）、TMGR-48 / TMGR-95（統合元 TMGR-96）、TMGR-49 / TMGR-97（統合元 TMGR-99） / 機能要件: FR-M01・FR-M02・FR-M03・FR-M04・FR-M05
<!-- trace: FR-M01: detailed-design -->
<!-- trace: FR-M02: detailed-design -->
<!-- trace: FR-M03: detailed-design -->
<!-- trace: FR-M04: detailed-design -->
<!-- trace: FR-M05: detailed-design -->

## 1. 責務と依存関係

Feature-first MVVM に従い、依存方向を `presentation → domain ← data` に統一する。`domain` は Flutter および `sqflite` / `image_picker` / `path_provider` に依存しない。

- **`app/lib/app/database/app_database.dart`**（共有データ基盤）
  - 責務: `games.db` のオープン、スキーマバージョン管理（`schemaVersion = 3`）、`onCreate` および `onUpgrade`（v1→v2→v3）での `games`・`adventure_entries`・`media_assets` テーブル作成、クローズ管理。
  - 依存: `sqflite`
- **`app/lib/features/adventure_record/domain/media_asset.dart`**（Domain層）
  - 責務: 画像参照エンティティ `MediaAsset` の定義、必須項目・相対パス形式（`media/original/...`、パストラバーサル禁止）・MIMEタイプ（`image/jpeg`, `image/png`, `image/webp`）・ファイルサイズ（`1 <= fileSizeBytes <= 20MB`）・`sortOrder >= 0` の検証、DB Map 相互変換。
  - 依存: Dart 標準ライブラリのみ。
- **`app/lib/features/adventure_record/domain/adventure_image_picker.dart`**（Domain層）
  - 責務: 画像選択の抽象インターフェース `AdventureImagePicker`、選択候補 `SelectedImageCandidate`（`sourcePath`, `displayName`）、選択結果 `AdventureImagePickResult`（`status`: `selected` / `cancelled` / `accessDenied` / `readFailed`, `candidates`, `message`）、画像取込・保存例外 `MediaStorageException`（種別: `unsupportedFormat` / `fileTooLarge` / `emptyFile` / `invalidPath` / `readFailed` / `writeFailed`）。
  - 依存: Dart 標準ライブラリのみ。
- **`app/lib/features/adventure_record/domain/media_storage_service.dart`**（Domain層）
  - 責務: アプリ管理領域への画像検証・コピー・補償削除・パス解決の抽象インターフェース `MediaStorageService`。
    - `Future<MediaAsset> importImage({required String mediaId, required String entryId, required String sourcePath, required int sortOrder, DateTime? now})`
    - `Future<void> deleteManagedFiles(Iterable<String> relativePaths)`
    - `Future<String?> resolveManagedFilePath(String relativePath)`（安全性検証済みの絶対パス解決、不正パスや存在しない場合は `null` または例外防止）
    - `Future<void> validateCandidateFile(String sourcePath)`（選択直後の事前検証用：存在・容量・マジックバイト検証）
  - 依存: Dart 標準ライブラリおよび `media_asset.dart`。
- **`app/lib/features/adventure_record/domain/adventure_entry.dart`**（Domain層）
  - 責務: 冒険記録エンティティ `AdventureEntry` の定義（`mediaAssets: List<MediaAsset>` を保持、既定は空リスト `const []`）、必須項目バリデーション、日付正規化、改行保持任意項目正規化、次回メモ有無判定 `bool get hasNextTimeMemo`（`nextTimeMemo != null && nextTimeMemo!.trim().isNotEmpty`）、日付修正用 `updatePlayedOn(DateTime playedOn, {DateTime? now})`（時刻切落し正規化・`updatedAt` 更新・その他のフィールド不変）、DB Map 相互変換。
  - 依存: Dart 標準ライブラリおよび `media_asset.dart`。
- **`app/lib/features/adventure_record/domain/adventure_entry_repository.dart`**（Domain層）
  - 責務: `AdventureEntryRepository` 抽象インターフェース。
    - `Future<List<AdventureEntry>> getEntriesByGameId(String gameId)`（紐付く `mediaAssets` も `sort_order ASC` で結合して返す）
    - `Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId)`（基本再開カード参照用：指定ゲームで次回メモが登録されている直近の冒険記録を `played_on DESC, created_at DESC, id ASC` で1件取得。該当なしまたは未登録時は `null` を返し、架空の予定を補完しない）
    - `Future<void> saveEntry(AdventureEntry entry)`（`adventure_entries` と `entry.mediaAssets` を同一トランザクションで保存）
    - `Future<void> updateEntryDate({required String entryId, required DateTime playedOn, required DateTime updatedAt})`（対象記録の `played_on` と `updated_at` のみを安全に部分更新し、未存在時は `StateError`）
    - `Future<int> countEntriesByGameId(String gameId)`
    - `Future<void> deleteEntriesByGameId(String gameId)`（`adventure_entries`・`media_assets`・管理コピー画像を段階的に削除）
- **`app/lib/features/adventure_record/data/local_media_storage_service.dart`**（Data層）
  - 責務: `MediaStorageService` のローカルファイル実装。
  - 端末の元ファイル（`sourcePath`）は読み取り専用でアクセスし、サイズ（1バイト〜20MB）と先頭バイトのマジックバイト（JPEG / PNG / WebP）を検証した後、アプリ専用永続ディレクトリ配下 `media/original/{mediaId}.{ext}` へコピーする。
  - パス解決・削除時は相対パスに `..` や絶対パス・バックスラッシュ等が含まれていないこと、および正規化後の絶対パスが管理ルート配下であることを必ず検証し、管理領域外のファイルへ一切アクセスしない。
  - 依存: `dart:io`, `path`, `path_provider`, Domain層。
- **`app/lib/features/adventure_record/data/device_adventure_image_picker.dart`**（Data層）
  - 責務: `image_picker` の `ImagePicker.pickMultiImage()` をラップした `AdventureImagePicker` 実装。
  - 選択結果0件は `AdventureImagePickResult.cancelled()`、`PlatformException` の権限拒否コード（`photo_access_denied` / `camera_access_denied` / `permission_denied` 等）は `AdventureImagePickResult.accessDenied(...)`、その他の例外は `AdventureImagePickResult.readFailed(...)` へ安全に変換する。
- **`app/lib/features/adventure_record/data/local_adventure_entry_repository.dart`**（Data層）
  - 責務: `AdventureEntryRepository` および `GameRelatedRecordGateway` の SQLite 実装。
  - `saveEntry` 時にトランザクション内で `games` 存在確認 → `adventure_entries` INSERT → `media_assets` INSERT を実行。
  - `getEntriesByGameId` 時に `adventure_entries` と対象 `entry_id` 群の `media_assets` を取得して結合する。
  - `getLatestEntryWithNextTimeMemo` 時に `game_id = ? AND next_time_memo IS NOT NULL` を `ORDER BY played_on DESC, created_at DESC, id ASC` で取得し、Dart 側で `hasNextTimeMemo`（`trim().isNotEmpty`）を満たす最初の1件を選定して紐付く `media_assets` を結合して返す（該当がなければ `null` を返す。SQLite の `trim()` では除去されない全角スペース・改行のみのレコードが万一混入していても次点の有効メモを安全に取得できる）。
  - `deleteEntriesByGameId` 時にトランザクションで `media_assets` の `original_path` 一覧を取得してから `media_assets`・`adventure_entries` を削除し、コミット成功後に `MediaStorageService.deleteManagedFiles` で管理コピーファイルを削除する。
  - `updateEntryDate` 時にトランザクション内で `UPDATE adventure_entries SET played_on = ?, updated_at = ? WHERE id = ?` を実行する。`comment`・`next_time_memo`・`created_at`・`game_id`・`media_assets` には一切触れず、更新件数が 0 件の場合は `StateError` をスローする。
- **`app/lib/features/adventure_record/presentation/adventure_record_controller.dart`**（Presentation層・状態管理）
  - 責務: `ChangeNotifier` による対象ゲーム別冒険記録の状態管理、および画像選択・検証・コピー・補償ロールバック付き保存および日付修正のオーケストレーション。
  - 追加提供メソッド:
    - `AdventureEntry? latestNextTimeMemoEntryForGame(String gameId)`: 当該ゲームのキャッシュ済み冒険記録一覧（時系列降順）から `entry.hasNextTimeMemo` が `true` の先頭要素を返す。未登録（0件または全記録メモ未入力）の場合は `null` を返し、架空の予定を生成しない。
    - `Future<AdventureEntry?> updateEntryDate({required String gameId, required String entryId, required DateTime playedOn})`:
      1. `_isSaving` が `true` の場合は多重実行を抑止して `null` を返す。`gameId` または `entryId` が空の場合は `_saveErrorMessage` を設定して `null` を返す。
      2. `_repository.updateEntryDate(entryId: trimmedEntryId, playedOn: normalizedDate, updatedAt: updatedAt)` を実行する。
      3. 成功後は `_repository.getEntriesByGameId(trimmedGameId)` を再取得し、SQLite の `ORDER BY played_on DESC, created_at DESC, id ASC` による時系列順で `_entriesByGameId[trimmedGameId]` を更新して、更新後の `AdventureEntry` を返す（再取得失敗時は既存キャッシュの対象要素のみ `updatePlayedOn` で差し替え同一ソート順で並べ直し、読み込みエラーメッセージのみ設定する）。
      4. 対象未存在（`StateError`）または DB エラー時は `_saveErrorMessage` を設定し、既存の `_entriesByGameId[trimmedGameId]` を一切変更せずに `null` を返す。
    - `Future<AdventureImagePickResult> pickImages()`: `AdventureImagePicker` を呼び出し、選択された各候補に対して `MediaStorageService.validateCandidateFile` で事前検証を実施する。不正ファイルが含まれる場合は有効なファイルと失敗件数／理由を安全に返す（元画像・既存状態は変更しない）。
    - `Future<AdventureEntry?> createEntry({required String gameId, required DateTime playedOn, String? comment, String? nextTimeMemo, List<SelectedImageCandidate> selectedImages = const []})`:
      1. `selectedImages` があれば順番に `MediaStorageService.importImage` で管理コピーを作成し、`createdPaths` を追跡する。
      2. 1枚でもコピー・検証に失敗した場合、`createdPaths` を即座に `deleteManagedFiles` で補償削除し、原因に応じた `_saveErrorMessage` を設定して `null` を返す。
      3. `AdventureEntry`（`mediaAssets` 付き）を生成し `_repository.saveEntry(entry)` を実行する。
      4. DB 保存に失敗した場合、`createdPaths` を `deleteManagedFiles` で補償削除し、エラーメッセージを設定して `null` を返す。
    - `Future<String?> resolveMediaFilePath(String relativePath)`: UI の画像表示用に安全にファイルパスを解決する（View が `path_provider` やファイルシステムを直接操作しないようにする）。
- **`app/lib/features/adventure_record/presentation/adventure_entry_form_screen.dart`**（SC-06）
  - 責務: 対象ゲームを引継ぎ、冒険日・写真（複数枚選択・プレビュー・選択解除・例外通知）・感想・次回メモを入力して `AdventureRecordController.createEntry` を呼び出す。
- **`app/lib/features/game_library/presentation/game_detail_screen.dart`**（SC-05 拡張）
  - 責務: 冒険記録一覧カードに保存済み画像（`entry.mediaAssets`）を `sortOrder` 順で表示する。ファイル欠損・デコードエラー時は代替プレースホルダーを表示してクラッシュを防ぐ。

## 2. ドメインモデルと正規化・検証仕様

```dart
class MediaAsset {
  final String id;
  final String entryId;
  final String originalPath; // 例: media/original/{id}.jpg
  final String? thumbnailPath;
  final String mimeType; // image/jpeg, image/png, image/webp
  final int fileSizeBytes;
  final int? width;
  final int? height;
  final int sortOrder;
  final DateTime createdAt;
}

class AdventureEntry {
  final String id;
  final String gameId;
  final DateTime playedOn;
  final String? comment;
  final String? nextTimeMemo;
  final List<MediaAsset> mediaAssets;
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

- `MediaAsset.validateRelativePath(String path)`:
  - `media/original/` で始まり、単一ファイル名（`[a-zA-Z0-9_-]+\.(jpg|png|webp)`）のみ許可する。`..`、`/` の重複、`\`、制御文字、絶対パスをすべて拒否する。
- `MediaAsset.maxFileSizeBytes = 20 * 1024 * 1024`（20MB）。
- `AdventureEntry.create(...)`:
  - 既存の `id` / `gameId` / `playedOn` / `comment` / `nextTimeMemo` 検証・正規化を維持し、`mediaAssets` は不変リストとして保持する。
  - `_normalizeOptionalMultiline(String? value)` は `null` または空白・改行・全角スペースのみ（`value.trim().isEmpty`）の場合は `null` を返す。本文がある場合は、貼り付け等で混入し得る `\r\n` および `\r` を `\n` へ統一し、内容・連続空行・インデント・記号・絵文字を改変せず保持する。
  - 既存レコード読込（`AdventureEntry.fromMap`）では保存済み文字列をそのまま復元し、既存データを改変しない。
<!-- trace: AC-TMGR-46-1: detailed-design -->
<!-- trace: AC-TMGR-46-2: detailed-design -->
<!-- trace: AC-TMGR-45-1: detailed-design -->
<!-- trace: AC-TMGR-45-2: detailed-design -->
<!-- trace: AC-TMGR-47-1: detailed-design -->
<!-- trace: AC-TMGR-47-2: detailed-design -->
<!-- trace: AC-TMGR-48-1: detailed-design -->
<!-- trace: AC-TMGR-48-2: detailed-design -->
<!-- trace: AC-TMGR-49-1: detailed-design -->
<!-- trace: AC-TMGR-49-2: detailed-design -->

## 3. 画面状態遷移とイベント処理

### 3.1 SC-06（冒険記録の登録画面）の画像選択・保存フロー

1. 初期状態: `_selectedImages = []`（空リスト）、`_isPickingImages = false`、`_isSubmitting = false`。
2. 「画像を選ぶ」／「画像を追加」タップ:
   - `_isSubmitting` または `_isPickingImages` が `true` の場合は多重起動を抑止する。
   - `_isPickingImages = true` とし、`widget.controller.pickImages()` を呼び出す。
   - 結果ハンドリング:
     - `selected`: 検証を通過した候補を `_selectedImages` の末尾に追加する（同一 `sourcePath` の重複追加は抑止）。一部に非対応・読込失敗ファイルが混在していた場合は、有効な画像を追加しつつ失敗分がある旨のエラー通知を表示する。
     - `cancelled`: 何も変更せず、既存の `_selectedImages` と入力内容を保持する（エラー通知なし）。
     - `accessDenied`: 封蝋の深紅（`#A62C2B`）のエラーバナー／SnackBar で権限拒否を通知し、既存の `_selectedImages` と入力内容を保持する。
     - `readFailed`: 封蝋の深紅で読み込み失敗理由を通知し、既存の `_selectedImages` と入力内容を保持する。
3. プレビューカードの「外す」タップ:
   - `_selectedImages` から対象候補のみを除去する。端末の元画像には一切触れない。
4. 「保存する」タップ:
   - `_isSubmitting = true` とし、`widget.controller.createEntry(..., selectedImages: _selectedImages)` を実行する。
   - 成功時: `SnackBar('冒険記録を保存しました')` を表示して SC-05 へ戻る。
   - 失敗時: `_isSubmitting = false` に戻し、封蝋エラー通知を表示して SC-06 に留まり、`_selectedImages`・感想・次回メモをすべて保持する。
5. 「キャンセル」または戻るタップ:
   - 書き込みを行わず SC-05 へ戻る。

### 3.2 SC-05（ゲーム詳細画面）の保存済み画像・感想表示

1. `_AdventureEntryCard` は `entry.mediaAssets` が1件以上ある場合、`sortOrder` 順で画像サムネイル帯を表示する。
2. 各画像は `adventureRecordController.resolveMediaFilePath(asset.originalPath)` 経由で解決されたファイルパスから表示し、`cacheWidth` を指定してメモリ使用量を抑える。
3. ファイルが存在しない場合、パス解決に失敗した場合、または `Image.file` の `errorBuilder` が呼ばれた場合は、クラッシュさせず「画像を読み込めませんでした」の古書調代替枠を表示する。
4. 感想・出来事（`entry.comment`）および次回プレイメモ（`entry.nextTimeMemo`）はそれぞれ有効な本文があるとき（次回プレイメモは `entry.hasNextTimeMemo`）のみ表示し、`maxLines` や `overflow` による省略を行わず複数行・改行をそのまま表示する（感想表示ウィジェットには `Key('adventure_entry_comment_${entry.id}')`、次回プレイメモ領域には `Key('adventure_entry_next_memo_section_${entry.id}')`、次回プレイメモ本文には `Key('adventure_entry_next_memo_${entry.id}')` を付与）。未入力時はメモ領域自体を表示せず、架空の予定を補完しない。
5. SC-06 の感想・出来事入力欄（`Key('adventure_comment_field')`）および次回プレイメモ入力欄（`Key('adventure_next_memo_field')`）はいずれも `keyboardType: TextInputType.multiline`、`textInputAction: TextInputAction.newline`、任意保存案内（`helperText`）を備え、空欄または空白のみのままでもエラーにせず保存できる。
6. `_AdventureEntryCard` は各記録の日付（`Key('adventure_entry_date_${entry.id}')`）と「日付を変更」ボタン（`Key('adventure_entry_edit_date_${entry.id}')`、タップ領域 48dp 以上）を備える。タップで `showDatePicker(initialDate: entry.playedOn, firstDate: DateTime(2000, 1, 1), lastDate: DateTime(2100, 12, 31))` を開き、キャンセル時および同一日付選択時は更新を実行しない。別日付を確定すると `adventureCtrl.updateEntryDate(...)` を呼び出し、成功時は完了通知（`冒険日を更新しました`）とともに一覧の時系列順・カード日付・最終記録日を即時反映し、失敗時は封蝋の深紅でエラー通知して既存表示・データを維持する。

## 4. 異常時の処理とデータ保全

- **選択取消**: 状態変化なし。既存の選択済み画像、入力テキスト、端末の元画像、既存記録をすべて保持する。
- **アクセス拒否**: 封蝋エラー通知を表示。アプリをクラッシュさせず、写真なしでの保存や既存データ閲覧を継続できる。
- **読み込み失敗（存在しない・空ファイル・非対応形式・20MB超過・IOエラー）**: 対象画像を拒否しエラー通知を表示。元画像・他の有効な選択画像・既存記録を保持する。
- **保存途中の部分失敗（コピー失敗・DB失敗）**: 今回新規作成した管理コピーファイルのみを補償削除し、DB をロールバックする。端末の元画像・既存 DB レコード・既存の管理コピー画像には一切影響を与えず、SC-06 に留まって入力中の複数行感想・次回メモ・選択画像を保持する。
- **保存後のファイル欠損**: 欠損を安全にハンドリングして代替表示を行い、同一記録の日付・感想・次回メモや他の記録の表示を維持する。
- **日付修正キャンセル・未存在記録・DB更新失敗**: 日付ピッカーのキャンセル時は書き込みを行わない。対象記録が既に削除されている場合（`StateError`）や DB 更新失敗時はトランザクションをロールバックし、封蝋エラー通知を表示して既存の記録・感想・次回メモ・添付画像・管理コピーを一切失わない。
<!-- trace: AC-TMGR-46-3: detailed-design -->
<!-- trace: AC-TMGR-45-3: detailed-design -->
<!-- trace: AC-TMGR-47-3: detailed-design -->
<!-- trace: AC-TMGR-48-3: detailed-design -->
<!-- trace: AC-TMGR-49-3: detailed-design -->

## 5. 変更履歴

| 日付       | チケット | 内容 |
| ---------- | -------- | ---- |
| 2026-12-01 | TMGR-88  | 初版作成（AppDatabase 抽出、AdventureEntry ドメイン/リポジトリ/コントローラ、SC-06 フォーム・SC-05 連携） |
| 2026-12-01 | TMGR-94  | MediaAsset・AdventureImagePicker・MediaStorageService・LocalMediaStorageService・補償ロールバック・SC-06画像UI・SC-05画像表示と欠損代替を追加 |
| 2026-12-01 | TMGR-93  | FR-M03 / TMGR-47 対応（改行コード統一正規化、SC-06 `TextInputAction.newline`・任意案内、SC-05 空白のみ防御と感想表示キー付与）を追加 |
| 2026-12-02 | TMGR-95  | FR-M04 / TMGR-48 対応（`AdventureEntry.updatePlayedOn`、`AdventureEntryRepository.updateEntryDate`、`AdventureRecordController.updateEntryDate`、SC-05 カードの日付変更ボタンとピッカー連携）を追加 |
| 2026-12-02 | TMGR-97  | FR-M05 / TMGR-49 対応（`AdventureEntry.hasNextTimeMemo`、`AdventureEntryRepository.getLatestEntryWithNextTimeMemo`、`AdventureRecordController.latestNextTimeMemoEntryForGame`、SC-06 次回メモ任意案内、SC-05 次回メモ表示キー付与・未入力時非表示）を追加 |
