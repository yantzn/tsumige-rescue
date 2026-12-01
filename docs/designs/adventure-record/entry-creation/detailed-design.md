# 詳細設計書: ゲーム別冒険記録の作成機能

対象チケット: TMGR-46 / TMGR-88（統合元 TMGR-90） / 機能要件: FR-M01
<!-- trace: FR-M01: detailed-design -->

## 1. 責務と依存関係

Feature-first MVVM に従い、依存方向を `presentation → domain ← data` に統一する。`domain` は Flutter および `sqflite` に依存しない。

- **`app/lib/app/database/app_database.dart`**（共有データ基盤）
  - 責務: `games.db` のオープン、スキーマバージョン管理（`schemaVersion = 2`）、`onCreate` および `onUpgrade`（v1→v2）での `games`・`adventure_entries` テーブル作成、クローズ管理。
  - 依存: `sqflite`
- **`app/lib/features/adventure_record/domain/adventure_entry.dart`**（Domain層）
  - 責務: 冒険記録エンティティ `AdventureEntry` の定義、必須項目バリデーション（`id`・`gameId` の非空、`playedOn` の日付正規化）、改行を保持した任意項目（`comment`・`nextTimeMemo`）の正規化（空白のみ/空文字は `null`、有効テキストは改行・本文をそのまま保持）、DB Map 相互変換。
  - 依存: Dart 標準ライブラリのみ。
- **`app/lib/features/adventure_record/domain/adventure_entry_repository.dart`**（Domain層）
  - 責務: `AdventureEntryRepository` 抽象インターフェース。
    - `Future<List<AdventureEntry>> getEntriesByGameId(String gameId)`
    - `Future<void> saveEntry(AdventureEntry entry)`
    - `Future<int> countEntriesByGameId(String gameId)`
    - `Future<void> deleteEntriesByGameId(String gameId)`
- **`app/lib/features/adventure_record/data/local_adventure_entry_repository.dart`**（Data層）
  - 責務: `AdventureEntryRepository` および `GameRelatedRecordGateway` の SQLite 実装。
  - `saveEntry` 時にトランザクション内で `games` テーブルの対象 `game_id` 存在確認を行ってから `adventure_entries` へ INSERT する。存在しない `gameId` の場合は `StateError` をスローし、孤立レコードを作らない。
  - `getEntriesByGameId` は `WHERE game_id = ? ORDER BY played_on DESC, created_at DESC, id ASC` で取得し、別ゲームの記録が混入しないことを保証する。
  - `countRelatedRecords` / `deleteRelatedRecords` は `GameRelatedRecordGateway` 契約を実装し、TMGR-87 の段階的削除と連携する。
- **`app/lib/features/adventure_record/presentation/adventure_record_controller.dart`**（Presentation層・状態管理）
  - 責務: `ChangeNotifier` による対象ゲーム別冒険記録の状態管理。
  - 保持状態:
    - `Map<String, List<AdventureEntry>> _entriesByGameId`: ゲームIDごとのキャッシュ済み記録一覧
    - `Set<String> _loadingGameIds`: 読み込み中のゲームID
    - `bool _isSaving`: 保存処理中フラグ（二重送信防止）
    - `Map<String, String?> _loadErrorsByGameId`: ゲームIDごとの読み込みエラーメッセージ
    - `String? _saveErrorMessage`: 保存エラーメッセージ
  - 提供メソッド:
    - `List<AdventureEntry> entriesForGame(String gameId)`
    - `bool isLoadingGame(String gameId)`
    - `String? loadErrorForGame(String gameId)`
    - `Future<void> loadEntriesForGame(String gameId)`
    - `Future<AdventureEntry?> createEntry({required String gameId, required DateTime playedOn, String? comment, String? nextTimeMemo})`
    - `void clearEntriesForGame(String gameId)`（ゲーム削除後のメモリキャッシュ整合用）
- **`app/lib/features/adventure_record/presentation/adventure_entry_form_screen.dart`**（SC-06）
  - 責務: 対象ゲームを引継ぎ、冒険日・感想・次回メモを入力して `AdventureRecordController.createEntry` を呼び出す。写真欄は FR-M02 対象外案内として非活性表示する。
- **`app/lib/features/game_library/presentation/game_detail_screen.dart`**（SC-05 拡張）
  - 責務: `AdventureRecordController`（任意注入、本番では `main.dart` から注入）を受け取り、初期表示時に対象ゲームの冒険記録を読み込み、件数・最終記録日・「冒険を記録する」ボタン・対象ゲームの冒険記録一覧（0件空状態・エラー再試行含む）を表示する。

## 2. ドメインモデルと正規化仕様

```dart
class AdventureEntry {
  final String id;
  final String gameId;
  final DateTime playedOn; // 時刻を持たないローカル日付 (year, month, day)
  final String? comment;
  final String? nextTimeMemo;
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

- `AdventureEntry.create(...)`:
  - `id.trim().isEmpty` または `gameId.trim().isEmpty` の場合は `ArgumentError` をスローする。
  - `playedOn` は `DateTime(playedOn.year, playedOn.month, playedOn.day)` に正規化し、SQLite には ISO-8601 日付文字列 `YYYY-MM-DD`（`formatPlayedOn`）として保存する。
  - `comment` / `nextTimeMemo` は `trim().isEmpty` のとき `null`、それ以外は改行や本文を改変せずそのまま保持する。
<!-- trace: AC-TMGR-46-1: detailed-design -->
<!-- trace: AC-TMGR-46-2: detailed-design -->

## 3. 画面状態遷移とイベント処理

### 3.1 SC-05（ゲーム詳細画面）の冒険記録状態

1. `initState` で `adventureRecordController?.loadEntriesForGame(widget.game.id)` を非同期実行する。
2. 読み込み中かつキャッシュ0件の場合はローディング表示を行う。
3. 読み込み成功かつ0件の場合は「まだ冒険記録がありません」の空状態カードを表示する。
4. 読み込み成功かつ1件以上の場合は、対象ゲームの記録件数・最終記録日（先頭レコードの `playedOn`）・記録カード一覧を表示する。
5. 読み込み失敗時は、既存キャッシュがあれば消去せず保持したまま上部にエラーバナーと「再試行」ボタンを表示し、キャッシュが0件ならエラーカードと「再試行」ボタンを表示する。
6. 「冒険を記録する」ボタンタップで `AdventureEntryFormScreen(game: currentGame, controller: adventureRecordController)` へ遷移する。
7. ゲーム削除成功時（FR-G05）は `adventureRecordController?.clearEntriesForGame(currentGame.id)` でキャッシュを整合させ、SC-03 へ戻る。

### 3.2 SC-06（冒険記録の登録画面）の状態遷移

1. 初期状態: `game`（必須引継ぎ）、`_selectedDate = DateTime.now()`（当日日付に正規化）、`_commentController` 空、`_nextTimeMemoController` 空、`_isSubmitting = false`。
2. 日付フィールドタップ: `showDatePicker`（範囲 `2000-01-01`〜`2100-12-31`、初期値 `_selectedDate`）を表示し、選択確定で `_selectedDate` を更新、キャンセル時は変更しない。
3. 「保存する」タップ:
   - `_isSubmitting` が `true` の場合は二重送信を抑止する。
   - `_isSubmitting = true` とし、入力欄とボタンを無効化して `controller.createEntry(...)` を実行する。
   - 成功（非null返却）時: `SnackBar('冒険記録を保存しました')` を表示し、`Navigator.of(context).pop(createdEntry)` で SC-05 へ戻る。
   - 失敗（`null`返却）時: `_isSubmitting = false` に戻し、`SnackBar`（背景 `#A62C2B`）でエラーメッセージを表示して SC-06 に留まる。入力内容はすべて保持される。
4. 「キャンセル」またはヘッダー戻るタップ: 保存処理中でなければ `Navigator.of(context).pop()` で SC-05 へ戻る（書き込みは一切行わない）。

## 4. 異常時の処理とデータ保全

- **DB書き込み失敗・例外**: `LocalAdventureEntryRepository.saveEntry` のトランザクションがロールバックされ、既存の `games`・他ゲームの `adventure_entries`・同一ゲームの既存 `adventure_entries` は一切影響を受けない。
- **対象ゲーム未存在（削除済みゲームへの保存）**: `saveEntry` 内の存在チェックで `StateError` を発生させ、孤立した冒険記録の登録を防ぐ。Controller はエラーメッセージ「対象のゲームが見つからないため保存できませんでした」を設定して `null` を返す。
- **一覧読み込み失敗**: `loadEntriesForGame` で例外を捕捉し、`_entriesByGameId[gameId]` の既存データを消去せず `_loadErrorsByGameId[gameId]` にエラーを設定する。
<!-- trace: AC-TMGR-46-3: detailed-design -->

## 5. 変更履歴

| 日付       | チケット | 内容 |
| ---------- | -------- | ---- |
| 2026-12-01 | TMGR-88  | 初版作成（AppDatabase 抽出、AdventureEntry ドメイン/リポジトリ/コントローラ、SC-06 フォーム・SC-05 連携） |
