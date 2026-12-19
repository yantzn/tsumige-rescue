# 詳細設計書: ゲーム別冒険記録の作成・画像追加・感想入力・日付指定/修正・次回メモ入力・編集/削除・任意項目省略機能

対象チケット: TMGR-46 / TMGR-88（統合元 TMGR-90）、TMGR-45 / TMGR-94（統合元 TMGR-91）、TMGR-47 / TMGR-93（統合元 TMGR-92）、TMGR-48 / TMGR-95（統合元 TMGR-96）、TMGR-49 / TMGR-97（統合元 TMGR-99）、TMGR-50 / TMGR-98（統合元 TMGR-102）、TMGR-51 / TMGR-101（統合元 TMGR-100） / 機能要件: FR-M01・FR-M02・FR-M03・FR-M04・FR-M05・FR-M06・FR-M07

<!-- trace: FR-M01: detailed-design -->
<!-- trace: FR-M02: detailed-design -->
<!-- trace: FR-M03: detailed-design -->
<!-- trace: FR-M04: detailed-design -->
<!-- trace: FR-M05: detailed-design -->
<!-- trace: FR-M06: detailed-design -->
<!-- trace: FR-M07: detailed-design -->

## 1. 責務と依存関係

Feature-first MVVM に従い、依存方向を `presentation → domain ← data` に統一する。`domain` は Flutter および `sqflite` / `image_picker` / `path_provider` に依存しない。

- **`app/lib/app/database/app_database.dart`**（共有データ基盤）
  - 責務: `games.db` のオープン、スキーマバージョン管理（`schemaVersion = 3`）、`onCreate` および `onUpgrade`（v1→v2→v3）での `games`・`adventure_entries`・`media_assets` テーブル作成、クローズ管理。
  - 依存: `sqflite`
- **`app/lib/features/adventure_record/domain/media_asset.dart`**（Domain層）
  - 責務: 画像参照エンティティ `MediaAsset` の定義、必須項目・相対パス形式（`media/original/...`、パストラバーサル禁止）・MIMEタイプ（`image/jpeg`, `image/png`, `image/webp`）・ファイルサイズ（`1 <= fileSizeBytes <= 20MB`）・`sortOrder >= 0` の検証、編集時の `sortOrder` 再採番用 `copyWith({int? sortOrder})`、DB Map 相互変換。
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
  - 責務: 冒険記録エンティティ `AdventureEntry` の定義（`mediaAssets: List<MediaAsset>` を保持、既定は空リスト `const []`）、必須項目バリデーション（`id`・`gameId` 空拒否）、日付正規化、改行保持任意項目正規化、任意項目有無判定（`bool get hasComment`、`bool get hasNextTimeMemo`、`bool get hasMedia`、`bool get isDateOnly`＝`!hasComment && !hasNextTimeMemo && !hasMedia`）、日付修正用 `updatePlayedOn(DateTime playedOn, {DateTime? now})`、編集更新用 `copyWithUpdate({required DateTime playedOn, String? comment, String? nextTimeMemo, required List<MediaAsset> mediaAssets, DateTime? now})`（`id`・`gameId`・`createdAt` 不変、`comment`/`nextTimeMemo` 改行保持正規化・空欄クリア、`updatedAt` 更新）、DB Map 相互変換。
  - 依存: Dart 標準ライブラリおよび `media_asset.dart`。
- **`app/lib/features/adventure_record/domain/adventure_entry_repository.dart`**（Domain層）
  - 責務: `AdventureEntryRepository` 抽象インターフェース。
    - `Future<List<AdventureEntry>> getEntriesByGameId(String gameId)`（紐付く `mediaAssets` も `sort_order ASC` で結合して返す）
    - `Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId)`（基本再開カード参照用：指定ゲームで次回メモが登録されている直近の冒険記録を `played_on DESC, created_at DESC, id ASC` で1件取得。該当なしまたは未登録時は `null` を返し、架空の予定を補完しない）
    - `Future<void> saveEntry(AdventureEntry entry)`（`adventure_entries` と `entry.mediaAssets` を同一トランザクションで保存）
    - `Future<void> updateEntry(AdventureEntry entry)`（対象記録の存在を確認し、`played_on`・`comment`・`next_time_memo`・`updated_at` と紐付く `media_assets` を同一トランザクションで安全に更新。未存在時は `StateError`）
    - `Future<void> updateEntryDate({required String entryId, required DateTime playedOn, required DateTime updatedAt})`（対象記録の `played_on` と `updated_at` のみを安全に部分更新し、未存在時は `StateError`）
    - `Future<void> deleteEntry({required String gameId, required String entryId})`（対象記録の存在を確認し、紐付く `media_assets` と対象 `adventure_entries` を同一トランザクションで削除し、コミット後に該当管理コピー画像のみ削除。未存在時は `StateError`）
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
  - `updateEntry` 時にトランザクション内で `adventure_entries` の存在確認（`id = ? AND game_id = ?`、0件なら `StateError`）→ `played_on`・`comment`・`next_time_memo`・`updated_at` の更新 → 対象 `entry_id` の `media_assets` 差し替え（全 `asset.entryId == entry.id` 検証）を実行する。ファイル削除は行わず、DB コミット成功後にコントローラ側で外された既存管理コピーのみを削除する。
  - `deleteEntry` 時にトランザクション内で `adventure_entries` の存在確認（`id = ? AND game_id = ?`、0件なら `StateError`）→ 対象 `entry_id` の `media_assets.original_path` / `thumbnail_path` を控える → `media_assets` 削除 → `adventure_entries` 削除を実行し、コミット成功後に該当管理コピー画像のみを `MediaStorageService.deleteManagedFiles` で削除する。
  - `updateEntryDate` 時にトランザクション内で `UPDATE adventure_entries SET played_on = ?, updated_at = ? WHERE id = ?` を実行する。`comment`・`next_time_memo`・`created_at`・`game_id`・`media_assets` には一切触れず、更新件数が 0 件の場合は `StateError` をスローする。
- **`app/lib/features/adventure_record/presentation/adventure_record_controller.dart`**（Presentation層・状態管理）
  - 責務: `ChangeNotifier` による対象ゲーム別冒険記録の状態管理、および画像選択・検証・コピー・補償ロールバック付き保存・編集・日付修正・削除のオーケストレーション。多重操作防止フラグ `bool get isBusy => _isSaving || _isDeleting` を提供する。
  - 追加提供メソッド:
    - `Future<AdventureEntry?> updateEntry({required AdventureEntry originalEntry, required DateTime playedOn, String? comment, String? nextTimeMemo, required List<MediaAsset> keptExistingAssets, List<SelectedImageCandidate> newlySelectedImages = const []})`:
      1. `isBusy` が `true` の場合は多重実行を抑止して `null` を返す。`newlySelectedImages` が空でないのに `_mediaStorageService == null` の場合はエラーメッセージを設定して `null` を返す。
      2. 新規追加画像（`newlySelectedImages`）のみを管理領域へコピーし `createdRelativePaths` に記録する（`sortOrder` は `keptExistingAssets.length + i`）。コピー失敗時は `createdRelativePaths` のみを補償削除し、既存画像・元画像・DB を保護して `null` を返す。
      3. `keptExistingAssets`（`sortOrder` を `0..k-1` で再採番）と新規追加画像を結合して `originalEntry.copyWithUpdate(...)` を生成し、`_repository.updateEntry(updatedEntry)` を実行する。
      4. DB 更新失敗時（`StateError`＝対象記録未存在または一般例外）は `createdRelativePaths` のみを補償削除し、削除予定だった既存管理コピー画像は一切削除せず既存キャッシュを保持して `null` を返す。
      5. **DB コミット成功後**は、外側のロールバック `catch` から完全に分離した独立 `try/catch` で以下を実行する: (a) `originalPaths.difference(keptPaths)` により外された既存画像の管理コピーのみ `deleteManagedFiles` で安全に削除（例外発生時も新規コピーの補償削除を発動させない）、(b) `_repository.getEntriesByGameId(gameId)` で一覧を再取得してキャッシュ更新（再取得失敗時は既存キャッシュの対象要素のみ `updatedEntry` へ差し替えて同一時系列順でソートし、読み込みエラーのみ設定する）。
    - `Future<bool> deleteEntry({required String gameId, required String entryId})`:
      1. `isBusy` が `true` の場合は多重実行を抑止して `false` を返す。
      2. `_repository.deleteEntry(gameId: trimmedGameId, entryId: trimmedEntryId)` を実行し、成功時は独立 `try/catch` で一覧を再取得してキャッシュ更新のうえ `true` を返す（再取得失敗時はキャッシュから対象 `entryId` のみ除去し読み込みエラーのみ設定）。
      3. `StateError`（対象未存在）または DB 失敗時は `_deleteErrorMessage` を設定し、他記録・既存データを保護して `false` を返す。
    - `AdventureEntry? latestNextTimeMemoEntryForGame(String gameId)`: 当該ゲームのキャッシュ済み冒険記録一覧（時系列降順）から `entry.hasNextTimeMemo` が `true` の先頭要素を返す。未登録（0件または全記録メモ未入力）の場合は `null` を返し、架空の予定を生成しない。
    - `Future<AdventureEntry?> updateEntryDate({required String gameId, required String entryId, required DateTime playedOn})`:
      1. `isBusy` が `true` の場合は多重実行を抑止して `null` を返す。`gameId` または `entryId` が空の場合は `_saveErrorMessage` を設定して `null` を返す。
      2. `_repository.updateEntryDate(entryId: trimmedEntryId, playedOn: normalizedDate, updatedAt: updatedAt)` を実行する。
      3. 成功後は `_repository.getEntriesByGameId(trimmedGameId)` を再取得し、SQLite の `ORDER BY played_on DESC, created_at DESC, id ASC` による時系列順で `_entriesByGameId[trimmedGameId]` を更新して、更新後の `AdventureEntry` を返す（再取得失敗時は既存キャッシュの対象要素のみ `updatePlayedOn` で差し替え同一ソート順で並べ直し、読み込みエラーメッセージのみ設定する）。
      4. 対象未存在（`StateError`）または DB エラー時は `_saveErrorMessage` を設定し、既存の `_entriesByGameId[trimmedGameId]` を一切変更せずに `null` を返す。
    - `Future<AdventureImagePickResult> pickImages()`: `AdventureImagePicker` を呼び出し、選択された各候補に対して `MediaStorageService.validateCandidateFile` で事前検証を実施する。不正ファイルが含まれる場合は有効なファイルと失敗件数／理由を安全に返す（元画像・既存状態は変更しない）。
    - `Future<AdventureEntry?> createEntry({required String gameId, required DateTime playedOn, String? comment, String? nextTimeMemo, List<SelectedImageCandidate> selectedImages = const []})`: 0. `isBusy` が `true` の場合は多重実行を抑止して `null` を返す。
      1. `selectedImages` があれば順番に `MediaStorageService.importImage` で管理コピーを作成し、`createdPaths` を追跡する。
      2. 1枚でもコピー・検証に失敗した場合、`createdPaths` を即座に `deleteManagedFiles` で補償削除し、原因に応じた `_saveErrorMessage` を設定して `null` を返す。
      3. `AdventureEntry`（`mediaAssets` 付き）を生成し `_repository.saveEntry(entry)` を実行する。
      4. DB 保存に失敗した場合、`createdPaths` を `deleteManagedFiles` で補償削除し、エラーメッセージを設定して `null` を返す。
    - `Future<String?> resolveMediaFilePath(String relativePath)`: UI の画像表示用に安全にファイルパスを解決する（View が `path_provider` やファイルシステムを直接操作しないようにする）。
- **`app/lib/features/adventure_record/presentation/adventure_entry_form_screen.dart`**（SC-06）
  - 責務: 対象ゲームを引継ぎ、新規登録および編集モードで冒険日・写真（複数枚選択・既存/新規プレビュー・選択解除・例外通知）・感想・次回メモを入力し、任意保存案内のもと全任意項目未入力や編集全クリアでも必須エラーとせず `AdventureRecordController.createEntry` / `updateEntry` を呼び出す。
- **`app/lib/features/game_library/presentation/game_detail_screen.dart`**（SC-05 拡張）
  - 責務: 冒険記録一覧カードにドメインプロパティ（`hasMedia`・`hasComment`・`hasNextTimeMemo`・`isDateOnly`）を用いて保存済み画像（`sortOrder` 順・欠損時代替枠）・感想・次回メモ・日付のみ表示（`Key('adventure_entry_date_only_${entry.id}')`）を描画し、日付変更・編集・削除確認ダイアログ操作を提供する。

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
  - 任意項目有無判定プロパティをドメインの単一真実として提供する:
    - `bool get hasComment => comment != null && comment!.trim().isNotEmpty;`
    - `bool get hasNextTimeMemo => nextTimeMemo != null && nextTimeMemo!.trim().isNotEmpty;`
    - `bool get hasMedia => mediaAssets.isNotEmpty;`
    - `bool get isDateOnly => !hasComment && !hasNextTimeMemo && !hasMedia;`
  - 既存レコード読込（`AdventureEntry.fromMap`）では保存済み文字列をそのまま復元し、既存データを改変しない。万一空白のみの文字列が保存されていた場合も、`hasComment` / `hasNextTimeMemo` / `isDateOnly` が安全に未設定として判定する。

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
<!-- trace: AC-TMGR-50-1: detailed-design -->
<!-- trace: AC-TMGR-50-2: detailed-design -->
<!-- trace: AC-TMGR-51-1: detailed-design -->
<!-- trace: AC-TMGR-51-2: detailed-design -->

## 3. 画面状態遷移とイベント処理

### 3.1 SC-06（冒険記録の登録・編集画面）の画像選択・任意入力・保存フロー

1. 初期状態と任意入力仕様: `_selectedImages = []`（空リスト）、`_isPickingImages = false`、`_isSubmitting = false`。導入案内文（`Key('adventure_form_optional_guidance')`）で写真や文章なしの日付のみ保存が可能であることを明示し、感想・出来事入力欄（`Key('adventure_comment_field')`）および次回プレイメモ入力欄（`Key('adventure_next_memo_field')`）はいずれも `keyboardType: TextInputType.multiline`、`textInputAction: TextInputAction.newline`、任意保存案内（`helperText`）を備え、空欄または空白のみのままでもエラーにせず保存できる。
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
   - 写真0枚・感想空欄（または空白/改行のみ）・次回メモ空欄（または空白/改行のみ）でも必須バリデーションエラーを出さず、また直前に写真選択の取消・アクセス拒否・読込失敗エラー（`_photoErrorMessage`）が発生していた場合でも写真なし・文章なしの日付のみ保存を妨げない。
   - 成功時: `SnackBar('冒険記録を保存しました')` を表示して SC-05 へ戻る。
   - 失敗時: `_isSubmitting = false` に戻し、封蝋エラー通知を表示して SC-06 に留まり、選択日付・`_selectedImages`・感想・次回メモをすべて保持する。
5. 「キャンセル」または戻るタップ:
   - 書き込みを行わず SC-05 へ戻る。
6. 編集モード（`initialEntry != null`）:
   - 初期値に `initialEntry.playedOn`・`comment`・`nextTimeMemo`・`mediaAssets`（既存保存済み画像リスト）を読み込む。AppBar タイトルは「冒険記録の編集」、主ボタンは「更新する」、完了通知は「冒険記録を更新しました」とする。
   - 既存保存済み画像は `resolveMediaFilePath` 経由でプレビュー表示し（欠損時は代替枠表示）、各カードの「外す」（`Key('adventure_existing_photo_remove_${asset.id}')`）は編集画面上のリストから外すのみ（保存まで DB・ファイルは削除しない）。既存・新規ともに 0 枚時は空状態案内を表示する。
   - 既存の画像・感想・次回メモをすべて外し・空欄（または空白/改行のみ）にして「更新する」を押下した場合も必須エラーとせず、`comment: null`・`nextTimeMemo: null`・`mediaAssets: []` として更新保存する。
   - 「更新する」押下で `widget.controller.updateEntry(...)` を実行し、失敗時は封蝋エラー通知を表示して SC-06 に留まり選択日付・入力・既存残存画像・新規選択画像を保持する。

### 3.2 SC-05（ゲーム詳細画面）の保存済み画像・感想表示・編集/削除

1. `_AdventureEntryCard` および削除確認ダイアログのスニペット生成は、ドメインプロパティ `entry.hasMedia`・`entry.hasComment`・`entry.hasNextTimeMemo`・`entry.isDateOnly` を参照し、UI 側の重複判定を排除する。
2. `_AdventureEntryCard` は `entry.hasMedia` が `true` の場合、`sortOrder` 順で画像サムネイル帯を表示する。
3. 各画像は `adventureRecordController.resolveMediaFilePath(asset.originalPath)` 経由で解決されたファイルパスから表示し、`cacheWidth` を指定してメモリ使用量を抑える。
4. ファイルが存在しない場合、パス解決に失敗した場合、または `Image.file` の `errorBuilder` が呼ばれた場合は、クラッシュさせず「画像を読み込めませんでした」の古書調代替枠を表示する。
5. 感想・出来事（`entry.hasComment`）および次回プレイメモ（`entry.hasNextTimeMemo`）はそれぞれ有効な本文があるときのみ表示し、`maxLines` や `overflow` による省略を行わず複数行・改行をそのまま表示する（感想表示ウィジェットには `Key('adventure_entry_comment_${entry.id}')`、次回プレイメモ領域には `Key('adventure_entry_next_memo_section_${entry.id}')`、次回プレイメモ本文には `Key('adventure_entry_next_memo_${entry.id}')` を付与）。未入力時はメモ領域自体を表示せず、架空の予定を補完しない。`entry.isDateOnly` が `true` の場合は `Key('adventure_entry_date_only_${entry.id}')` を付与した「日付のみの冒険記録」を表示し、画像のみ／感想のみ／次回メモのみの記録には表示しない。
6. `_AdventureEntryCard` は「日付を変更」（`Key('adventure_entry_edit_date_${entry.id}')`）、「編集」（`Key('adventure_entry_edit_${entry.id}')`）、「削除」（`Key('adventure_entry_delete_${entry.id}')`、封蝋の深紅）を備え、いずれもタップ領域 48dp 以上とし、ゲーム削除・日付ピッカー・記録削除進行中または `adventureCtrl.isBusy` の間は無効化する。
   - 「編集」タップ: `AdventureEntryFormScreen(game: currentGame, controller: adventureCtrl, initialEntry: entry)` へ遷移する。
   - 「削除」タップ: 確認ダイアログ（タイトル「冒険記録を削除しますか？」、対象ゲーム名・冒険日・写真枚数・本文抜粋（本文未入力時は `entry.hasMedia` に応じて「写真のみの冒険記録」または「日付のみの冒険記録」を案内）・「削除すると元に戻せません。端末の元の写真ファイルは削除されません。」、`Key('adventure_entry_delete_cancel_button')`、`Key('adventure_entry_delete_confirm_button')`）を表示する。キャンセル時は一切変更せず、削除確定時は `adventureCtrl.deleteEntry(...)` を実行し、成功時は「冒険記録を削除しました」を通知して一覧・件数・最終記録日（最後の 1 件削除時は 0 件空状態・`未記録`）を更新する。失敗時は封蝋の深紅でエラー通知し既存データを保持する。

## 4. 異常時の処理とデータ保全

- **選択取消**: 状態変化なし。既存の選択済み画像、入力テキスト、端末の元画像、既存記録をすべて保持する。
- **アクセス拒否**: 封蝋エラー通知を表示。アプリをクラッシュさせず、写真なし・文章なしでの日付のみ保存や既存データ閲覧を継続できる。
- **読み込み失敗（存在しない・空ファイル・非対応形式・20MB超過・IOエラー）**: 対象画像を拒否しエラー通知を表示。元画像・他の有効な選択画像・既存記録を保持し、写真なし・文章なしでの日付のみ保存も継続できる。
- **保存途中の部分失敗（コピー失敗・DB失敗・削除済みゲーム）**: 今回新規作成した管理コピーファイルのみを補償削除し、DB をロールバックする。日付のみ記録の保存失敗時も封蝋エラー通知を表示して SC-06 に留まり選択日付を維持する。端末の元画像・既存 DB レコード・既存の管理コピー画像・過去の次回プレイメモ参照には一切影響を与えない。
- **保存後のファイル欠損**: 欠損を安全にハンドリングして代替表示を行い、同一記録の日付・感想・次回メモや他の記録の表示を維持する。
- **日付修正キャンセル・未存在記録・DB更新失敗**: 日付ピッカーのキャンセル時は書き込みを行わない。対象記録が既に削除されている場合（`StateError`）や DB 更新失敗時はトランザクションをロールバックし、封蝋エラー通知を表示して既存の記録・感想・次回メモ・添付画像・管理コピーを一切失わない。
- **編集・削除時の対象未存在・DB更新/削除失敗・多重操作**: 編集保存または削除実行中に別操作を受け付けない（`isBusy` + 画面状態ガード）。編集保存で対象記録が未存在（`StateError`）または DB 失敗した場合は、今回新規コピーした画像のみ補償削除し、外す予定だった既存管理コピー画像・既存 DB・端末元画像をすべて保護して SC-06 に留まり入力内容を保持する。削除確認ダイアログのキャンセル時は一切削除せず、削除実行で対象未存在・DB 失敗が発生した場合も封蝋エラー通知を表示して他記録・既存データを保護する。

<!-- trace: AC-TMGR-46-3: detailed-design -->
<!-- trace: AC-TMGR-45-3: detailed-design -->
<!-- trace: AC-TMGR-47-3: detailed-design -->
<!-- trace: AC-TMGR-48-3: detailed-design -->
<!-- trace: AC-TMGR-49-3: detailed-design -->
<!-- trace: AC-TMGR-50-3: detailed-design -->
<!-- trace: AC-TMGR-51-3: detailed-design -->

## 5. 変更履歴

| 日付       | チケット | 内容                                                                                                                                                                                                                                                                 |
| ---------- | -------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-12-01 | TMGR-88  | 初版作成（AppDatabase 抽出、AdventureEntry ドメイン/リポジトリ/コントローラ、SC-06 フォーム・SC-05 連携）                                                                                                                                                            |
| 2026-12-01 | TMGR-94  | MediaAsset・AdventureImagePicker・MediaStorageService・LocalMediaStorageService・補償ロールバック・SC-06画像UI・SC-05画像表示と欠損代替を追加                                                                                                                        |
| 2026-12-01 | TMGR-93  | FR-M03 / TMGR-47 対応（改行コード統一正規化、SC-06 `TextInputAction.newline`・任意案内、SC-05 空白のみ防御と感想表示キー付与）を追加                                                                                                                                 |
| 2026-12-02 | TMGR-95  | FR-M04 / TMGR-48 対応（`AdventureEntry.updatePlayedOn`、`AdventureEntryRepository.updateEntryDate`、`AdventureRecordController.updateEntryDate`、SC-05 カードの日付変更ボタンとピッカー連携）を追加                                                                  |
| 2026-12-02 | TMGR-97  | FR-M05 / TMGR-49 対応（`AdventureEntry.hasNextTimeMemo`、`AdventureEntryRepository.getLatestEntryWithNextTimeMemo`、`AdventureRecordController.latestNextTimeMemoEntryForGame`、SC-06 次回メモ任意案内、SC-05 次回メモ表示キー付与・未入力時非表示）を追加           |
| 2026-12-08 | TMGR-98  | FR-M06 / TMGR-50 対応（`AdventureEntry.copyWithUpdate`、`MediaAsset.copyWith`、`AdventureEntryRepository.updateEntry`/`deleteEntry`、`AdventureRecordController.updateEntry`/`deleteEntry`/`isBusy`、SC-06 編集モード、SC-05 編集/削除ボタンと確認ダイアログ）を追加 |
| 2026-12-19 | TMGR-101 | FR-M07 / TMGR-51 対応（`AdventureEntry.hasComment`/`hasMedia`/`isDateOnly` 追加、SC-06 任意保存案内 `Key('adventure_form_optional_guidance')`・写真エラー後の日付のみ保存継続・編集全クリア、SC-05 判定統一と `Key('adventure_entry_date_only_${entry.id}')` 追加） |
