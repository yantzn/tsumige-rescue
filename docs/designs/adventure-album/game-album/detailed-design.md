# 詳細設計書: ゲーム別冒険アルバム閲覧・日付別時系列表示・写真と感想の一体表示機能

対象チケット: TMGR-52 / TMGR-103（統合元 TMGR-106）、TMGR-54 / TMGR-105（統合元 TMGR-108）、TMGR-53 / TMGR-104（統合元 TMGR-109） / 機能要件: FR-A01・FR-A02・FR-A03

<!-- trace: FR-A01: detailed-design -->
<!-- trace: FR-A02: detailed-design -->
<!-- trace: FR-A03: detailed-design -->

## 1. 責務と依存関係

Feature-first MVVM に従い、依存方向を `presentation → domain ← data` に統一する。`domain` は Flutter・`sqflite`・`dart:io` に依存しない。View（Screen / Widget）は SQLite やファイルパス操作を直接行わず、`AdventureAlbumController` を介して状態参照・パス解決を行う。

- **`app/lib/features/adventure_album/domain/game_album_summary.dart`**（Domain 層・FR-A01）
  - 責務: SC-18 ゲーム別アルバム一覧 1 件分の集計エンティティ `GameAlbumSummary` を定義する。
  - フィールド: `game: Game`, `entryCount: int`（0以上、`entryCount < 0` は `ArgumentError`）, `latestPlayedOn: DateTime?`（日付正規化済み）, `coverMediaAsset: MediaAsset?`。
  - プロパティ: `bool get hasEntries => entryCount > 0`, `bool get hasCoverMedia => coverMediaAsset != null`, `String get formattedLatestPlayedOn`（`latestPlayedOn` あり時は `YYYY/MM/DD`、なし時は `'まだ記録なし'`）。
  - 依存: Dart 標準ライブラリ、`game_library/domain/game.dart`、`adventure_record/domain/adventure_entry.dart`、`adventure_record/domain/media_asset.dart`。
- **`app/lib/features/adventure_album/domain/album_date_group.dart`**（Domain 層・**FR-A02 新規**）
  - 責務: 同一ゲームの冒険記録を暦日（`playedOn` の年月日）ごとに整理・安定ソートして保持する純粋 Dart ドメインモデル `AlbumDateGroup` と、時系列順を表す列挙型 `AlbumTimelineOrder` を定義する。
  - `enum AlbumTimelineOrder`:
    - `newestFirst`（`label: '新しい順'`）— 既定値。新しい日付から古い日付へ、同日内は `createdAt(UTC) DESC, id ASC`。
    - `oldestFirst`（`label: '古い順'`）— 古い日付から新しい日付へ、同日内は `createdAt(UTC) ASC, id ASC`。
  - `class AlbumDateGroup`:
    - フィールド:
      - `playedOn: DateTime`（コンストラクタで `AdventureEntry.normalizeDate` 正規化）
      - `entries: List<AdventureEntry>`（1件以上必須。空リストまたは正規化後の `entry.playedOn != playedOn` が含まれる場合は `ArgumentError` を送出。防御的コピー＋`List.unmodifiable` で不変保持）
    - プロパティ:
      - `int get entryCount => entries.length`
      - `bool get hasMultipleEntries => entries.length > 1`
      - `String get dateKey => AdventureEntry.formatIsoDate(playedOn)`（`YYYY-MM-DD`。Widget `Key` の安定識別子に使用）
      - `String get formattedDate`（`YYYY/MM/DD`）
    - 静的メソッド `static List<AlbumDateGroup> groupByDate(List<AdventureEntry> entries, {AlbumTimelineOrder order = AlbumTimelineOrder.newestFirst})`:
      1. `entries.isEmpty` なら `const []` を返す。
      2. 入力リストを変更せず防御的コピーを作成し、以下の決定的比較器でソートする:
         - `dateA = AdventureEntry.normalizeDate(a.playedOn)`, `dateB = AdventureEntry.normalizeDate(b.playedOn)`
         - `createdA = a.createdAt.toUtc()`, `createdB = b.createdAt.toUtc()`
         - `newestFirst`: `dateB.compareTo(dateA)` → 0 なら `createdB.compareTo(createdA)` → 0 なら `a.id.compareTo(b.id)`
         - `oldestFirst`: `dateA.compareTo(dateB)` → 0 なら `createdA.compareTo(createdB)` → 0 なら `a.id.compareTo(b.id)`
      3. ソート済みリストを先頭から走査し、同じ正規化 `playedOn` の記録をすべて同一バケットへ順序保持のまま追加（上書き・破棄なし）して `AlbumDateGroup` リストを生成する。
      4. `List<AlbumDateGroup>.unmodifiable(...)` として返す。
      - **無欠落不変条件（`AC-TMGR-54-1`）**: 返却グループ全件の `entryCount` 総和は常に `entries.length` に等しく、すべての入力要素が 1 回ずつ含まれる。
  - 依存: Dart 標準ライブラリおよび `adventure_record/domain/adventure_entry.dart` のみ（Flutter・`sqflite`・`dart:io` 非依存）。
- **`app/lib/features/adventure_album/domain/album_entry_presentation.dart`**（Domain 層・**FR-A03 新規**）
  - 責務: 1 件の `AdventureEntry` から SC-07 の写真・日付・感想・次回メモ一体表示に必要な表示モードと正規化済み表示データを決定的に導出する純粋 Dart モデル `AlbumEntryPresentation` および `AlbumEntryLayoutMode` を定義する。
  - `enum AlbumEntryLayoutMode`:
    - `photoAndComment`（写真あり・感想あり：主軸の一体表示。次回メモの有無は独立）
    - `photoOnly`（写真あり・感想なし：文章なしレイアウト。次回メモの有無は独立）
    - `commentOnly`（写真なし・感想あり：写真なしレイアウト。次回メモの有無は独立）
    - `nextMemoOnly`（写真なし・感想なし・次回メモあり）
    - `dateOnly`（写真なし・感想なし・次回メモなし：日付のみレイアウト）
  - `class AlbumEntryPresentation`（`factory AlbumEntryPresentation.fromEntry(AdventureEntry entry)`）:
    - フィールド・プロパティ:
      - `entry: AdventureEntry`
      - `layoutMode: AlbumEntryLayoutMode`（`(hasMedia, hasComment, hasNextTimeMemo)` の全 8 組み合わせを上記 5 モードへ決定的に写像）
      - `orderedMediaAssets: List<MediaAsset>`（入力リストを変更せず `sortOrder ASC, id ASC` で防御ソート＋`List.unmodifiable` で不変保持）
      - `photoCount: int`（`orderedMediaAssets.length`）
      - `hasMedia: bool`（`orderedMediaAssets.isNotEmpty`）
      - `hasMultiplePhotos: bool`（`orderedMediaAssets.length > 1`）
      - `displayComment: String?`（`entry.hasComment` 時のみ `entry.comment` を改行保持のまま返却。未入力・空白のみは `null` とし本文を捏造・補完しない）
      - `displayNextTimeMemo: String?`（`entry.hasNextTimeMemo` 時のみ `entry.nextTimeMemo` を返却。未入力・空白のみは `null`）
      - `hasComment: bool`（`displayComment != null`）
      - `hasNextTimeMemo: bool`（`displayNextTimeMemo != null`）
      - `isDateOnly: bool`（`layoutMode == AlbumEntryLayoutMode.dateOnly`）
      - `formattedDate: String`（`entry.formattedPlayedOn`）
    - 値等価性（`operator ==` / `hashCode`）を実装する（アクセシビリティ読み上げは View 側の `Semantics(container: true, explicitChildNodes: true)` と子要素の自然な順次読み上げ・写真 `semanticLabel` に委ね、重複読み上げや未使用プロパティとなる要約文字列は保持しない）。
  - 依存: Dart 標準ライブラリ、`adventure_record/domain/adventure_entry.dart`、`adventure_record/domain/media_asset.dart` のみ（Flutter・`sqflite`・`dart:io` 非依存）。
- **`app/lib/features/adventure_album/domain/adventure_album_repository.dart`**（Domain 層）
  - 責務: ゲーム別アルバム閲覧用の読み取り専用リポジトリ抽象インターフェース `AdventureAlbumRepository`。
    - `Future<List<GameAlbumSummary>> getGameAlbumSummaries()`
    - `Future<Game?> getGameById(String gameId)`
    - `Future<List<AdventureEntry>> getAlbumEntriesByGameId(String gameId)`
  - 依存: Dart 標準ライブラリ、Domain エンティティのみ。
- **`app/lib/features/adventure_album/data/local_adventure_album_repository.dart`**（Data 層）
  - 責務: `AdventureAlbumRepository` の SQLite（`AppDatabase` v3）読み取り専用実装 `LocalAdventureAlbumRepository`。
  - `getGameAlbumSummaries()`:
    1. `games` を `ORDER BY created_at DESC, id ASC` で全件取得。0件なら即座に空リストを返す。
    2. `adventure_entries` から `SELECT game_id, COUNT(*) AS entry_count, MAX(played_on) AS latest_played_on FROM adventure_entries GROUP BY game_id` を 1 クエリで集計。
    3. `media_assets m INNER JOIN adventure_entries e ON e.id = m.entry_id` を `ORDER BY e.played_on DESC, e.created_at DESC, e.id ASC, m.sort_order ASC, m.id ASC` で取得し、`game_id` ごとに最初に出現した `MediaAsset` を代表写真マップへ格納（N+1 クエリなし）。
    4. 各 `Game` に対し集計結果と代表写真を組み合わせて `GameAlbumSummary` リストを返す（記録0件のゲームも `entryCount: 0, latestPlayedOn: null, coverMediaAsset: null` として必ず含める）。
  - `getGameById(String gameId)`:
    - `gameId.trim().isEmpty` なら `ArgumentError` を送出。
    - `games` を `WHERE id = ?` で検索し、存在すれば `Game.fromMap`、なければ `null` を返す。
  - `getAlbumEntriesByGameId(String gameId)`:
    - `gameId.trim().isEmpty` なら `ArgumentError` を送出。
    - `adventure_entries` を `WHERE game_id = ? ORDER BY played_on DESC, created_at DESC, id ASC` で取得（同日複数記録も全件安定取得）。
    - 0件なら空リストを返す。
    - 1件以上あれば `media_assets m INNER JOIN adventure_entries e ON e.id = m.entry_id WHERE e.game_id = ? ORDER BY m.entry_id ASC, m.sort_order ASC, m.id ASC` で画像参照を一括取得し、対応する `AdventureEntry` へ結合して返す（別ゲームの記録・画像は一切取得・混入しない）。
  - 依存: `sqflite`、`AppDatabase`、Domain 層。書き込み系 SQL は一切実行しない。
- **`app/lib/features/adventure_album/presentation/adventure_album_controller.dart`**（Presentation 層・状態管理）
  - 責務: `ChangeNotifier` による SC-18 一覧集計状態と SC-07 ゲーム別アルバム状態（`gameId` 単位キャッシュ、日付別グループ派生キャッシュ、時系列順選択状態、最新記録日算出、非同期レース抑止、および `MediaStorageService.resolveManagedFilePath` 委譲）の管理。
  - 依存: `flutter/foundation.dart`、Domain 層（`AdventureAlbumRepository`, `AlbumDateGroup`, `AlbumTimelineOrder`, `GameAlbumSummary`, `Game`, `AdventureEntry`, `MediaStorageService`）。Data 層・`sqflite`・`dart:io` 非依存。
- **`app/lib/features/adventure_album/presentation/album_media_thumbnail.dart`**（Presentation 層・共通表示部品）
  - 責務: `MediaAsset` の管理コピー画像を `AdventureAlbumController.resolveMediaFilePath` 経由で非同期解決し、`Image.file`（`cacheWidth` 制限付き）で表示する `StatefulWidget`。
  - ライフサイクル契約: `initState` で解決 `Future<String?>` を初期化し、`didUpdateWidget` で `oldWidget.asset.originalPath != widget.asset.originalPath || oldWidget.controller != widget.controller` の場合は必ず解決 `Future` を再生成して新しい代表写真・添付画像へ追従する。
  - カスタマイズ・防御契約: `width`・`height`・`cacheWidth`・`borderRadius`・`imageKey`・`semanticLabel`（**FR-A03 任意追加**、`Image.file` の `semanticLabel` へ透過）に加え、`WidgetBuilder missingBuilder` を受け取り、SC-07 用（「画像を読み込めませんでした」代替枠、`Key('album_entry_media_missing_${asset.id}')`）と SC-18 表紙用（古書表紙アイコン枠、`Key('album_summary_cover_placeholder_${gameId}')`）の欠損表示を切り替えられるようにする。`FutureBuilder` で `snapshot.hasError || snapshot.data == null` の場合、および `Image.file` の `errorBuilder` 発火時はいずれも例外を伝播させず `missingBuilder(context)` へフォールバックする。
- **`app/lib/features/adventure_album/presentation/adventure_album_screen.dart`**（Presentation 層・SC-07）
  - 引数契約: `required Game game`, `required AdventureAlbumController controller`, `AdventureRecordController? adventureRecordController`, `bool openedFromAlbumList = false`。
  - 責務: 対象ゲーム（`game.id`）の冒険アルバム画面。対象未存在・初回読み込み中／再試行中・エラー（キャッシュ空時／保持時）・記録0件空状態・記録あり日付別時系列一覧（`CustomScrollView` + 平坦化 `SliverList.builder` による遅延描画、冒険日数表示、時系列順切替バー「新しい順／古い順」、日付見出しセクション、縦タイムラインレール、同日複数記録の件数・同日内順序表示、**`AppBar.title` の `FittedBox(fit: BoxFit.scaleDown)` 縮小保護および対象ゲーム情報バー上段の `Wrap` 折り返し対応、`AlbumEntryPresentation` に基づく写真・日付・感想・次回メモの一体カード表示、単一写真の控えめな紙テープ装飾と欠損時フル幅維持、複数写真の順序バッジ `1 / N`・`semanticLabel`・欠損時 `FittedBox(fit: BoxFit.scaleDown)`＋下部余白によるオーバーフロー・重畳防止、未入力項目の空枠・捏造排除**、日付・写真枚数・同日順序行の `Wrap` 折り返しによる文字拡大耐性）・SC-06 への直接記録導線・起点に応じた戻る導線（`openedFromAlbumList == true` 時のみ `Key('album_back_to_list_button')` 表示）を提供。
- **`app/lib/features/adventure_album/presentation/adventure_album_list_screen.dart`**（Presentation 層・SC-18）
  - 引数契約: `required AdventureAlbumController controller`, `GameController? gameController`, `AdventureRecordController? adventureRecordController`。
  - 責務: ゲーム別アルバム一覧画面。初回読み込み中／再試行中・エラー（キャッシュ空時／保持時）・登録ゲーム0件空状態（`gameController != null` 時に SC-04 へ `popOnCreate: true` で遷移）・ゲーム別アルバムカード一覧（タップで `adventureRecordController` と `openedFromAlbumList: true` を引き継いで SC-07 へ遷移し、復帰時に `loadAlbumSummaries()` で再同期）を提供。
- **既存画面の最小拡張（FR-A01 接続契約を維持）**:
  - `game_detail_screen.dart`（SC-05）: `adventureAlbumController` 任意引数を追加し、非 `null` 時に「アルバムを見る」ボタン（`Key('game_detail_album_button')`）で SC-07（`openedFromAlbumList: false`）へ遷移。編集時の `GameFormScreen` へも `adventureAlbumController` を引き継ぐ。ゲーム削除成功時に `adventureAlbumController?.clearCacheForGame(currentGame.id)` を呼び出す。
  - `game_form_screen.dart`（SC-04）: `adventureAlbumController` 任意引数および `bool popOnCreate = false` を追加。新規登録成功時は、`popOnCreate == true` の場合 `Navigator.of(context).pop(savedGame)` で呼び出し元（SC-18）へ直接復帰し、`popOnCreate == false`（既定・SC-03 起点等）の場合は既存の `pushReplacement` で `GameDetailScreen` へ遷移する際に `adventureAlbumController: widget.adventureAlbumController` を引き継ぐ。
  - `game_shelf_screen.dart`（SC-03）: `adventureAlbumController` 任意引数を追加し、非 `null` 時に AppBar 右上へ「アルバム一覧」アイコンボタン（`Key('shelf_album_list_button')`）を配置して SC-18（`controller`, `gameController`, `adventureRecordController` を引き継ぎ）へ遷移。`_openRegisterForm()`（SC-04）および `_openGameDetail()`（SC-05）へも `adventureAlbumController` を引き継ぐ。
  - `main.dart`: `LocalAdventureAlbumRepository` と `AdventureAlbumController` を初期化し、`TsumigeRescueApp` へ注入。

<!-- trace: AC-TMGR-54-1: detailed-design -->
<!-- trace: AC-TMGR-53-1: detailed-design -->

## 2. 状態遷移・インターフェース仕様

### 2.1 `AdventureAlbumController` 状態管理契約

すべての `gameId` 引数は Controller 入口および Repository 入口で `gameId.trim()` 正規化を統一適用する。空文字・空白のみは Controller では安全に未存在判定、Repository では `ArgumentError` とする。また、世代カウンタ（`_summaryLoadGeneration` / `_albumLoadGenerationByGameId[normalizedId]`）が最新世代と一致しない場合、**正常応答の反映・例外捕捉時のエラー設定・`finally` でのローディングフラグ解除・`notifyListeners()` のすべてをスキップ**し、古い非同期処理が進行中または先行完了した最新世代の状態を上書きしないことを保証する。

| 状態 / メソッド | 型 / シグネチャ | 仕様 |
| --- | --- | --- |
| `summaries` | `List<GameAlbumSummary>` | SC-18 アルバム一覧キャッシュ（不変リスト）。初期値は空 |
| `isLoadingSummaries` | `bool` | SC-18 集計読み込み中フラグ |
| `hasLoadedSummaries` | `bool` | SC-18 の初回ロードが 1 回以上完了（成功または失敗）したか |
| `summariesErrorMessage` | `String?` | SC-18 読み込み失敗メッセージ（成功時 `null`） |
| `loadAlbumSummaries()` | `Future<void>` | 世代カウンタを進め、`isLoadingSummaries = true`・エラークリア後に全ゲーム集計を読み込む。最新世代一致時のみ結果またはエラー定型文 `'アルバム一覧の取得に失敗しました'`（スタックトレース・例外詳細非露出）を反映し、`hasLoadedSummaries = true`・`isLoadingSummaries = false` を確定する。失敗時は既存の `_summaries` を消去せず保持する |
| `gameForAlbum(String gameId)` | `Game?` | `gameId.trim()` に対する取得済み最新ゲーム情報（未取得・空白のみ時は `null`） |
| `entriesForGame(String gameId)` | `List<AdventureEntry>` | `gameId.trim()` の冒険記録キャッシュ（不変リスト・リポジトリ取得順） |
| `timelineOrderForGame(String gameId)` | `AlbumTimelineOrder` | **FR-A02**: `gameId.trim()` の現在の時系列表示順（未指定・空白時は既定 `AlbumTimelineOrder.newestFirst`）。同一セッション内でゲームごとに保持し、アプリ再起動（新セッション）時は既定 `newestFirst` で開始する |
| `dateGroupsForGame(String gameId)` | `List<AlbumDateGroup>` | **FR-A02**: `gameId.trim()` の日付別グループキャッシュ（`timelineOrderForGame` に従った不変リスト。空白・未取得時は空リスト） |
| `latestPlayedOnForGame(String gameId)` | `DateTime?` | **FR-A02**: `gameId.trim()` の全記録中の最新 `playedOn`（正規化済み。並び順切替の影響を受けず常に最大日付を返す。記録0件時は `null`） |
| `setTimelineOrder(String gameId, AlbumTimelineOrder order)` | `void` | **FR-A02**: `normalizedId = gameId.trim()` が空または現在値と同一なら何もしない。変更時のみ `_timelineOrderByGameId[normalizedId] = order` を更新し、既存キャッシュから `_dateGroupsByGameId[normalizedId]` を再構築して `notifyListeners()`（DB 再クエリ・エラー変更・キャッシュ破棄は一切行わない） |
| `isLoadingAlbum(String gameId)` | `bool` | `gameId.trim()` の読み込み中フラグ |
| `hasLoadedAlbum(String gameId)` | `bool` | `gameId.trim()` のロードが 1 回以上完了（成功または失敗）したか |
| `isGameNotFound(String gameId)` | `bool` | `gameId.trim()` が空または存在しない／削除済みと確定したか |
| `albumErrorForGame(String gameId)` | `String?` | `gameId.trim()` の読み込み失敗メッセージ |
| `loadAlbumForGame(String gameId)` | `Future<void>` | `normalizedId = gameId.trim()` に対して、(1) 空文字なら即座に未存在確定（`isGameNotFound == true`・`hasLoadedAlbum == true`）、(2) 世代カウンタを進めローディング開始・エラークリア後、`getGameById(normalizedId)` を実行。(3) `null` なら未存在確定＋該当ゲームのキャッシュ・日付別グループ・最新日・並び順設定を除去。(4) 存在すれば `getAlbumEntriesByGameId(normalizedId)` を実行し、`_entriesByGameId` を更新するとともに選択中の `timelineOrderForGame(normalizedId)` で `_dateGroupsByGameId` と `_latestPlayedOnByGameId` を再構築する。例外発生時は最新世代一致時のみ既存キャッシュ・日付別グループ・最新日・並び順設定を保持したままエラー定型文 `'冒険アルバムの取得に失敗しました'`（スタックトレース・例外詳細非露出）を設定する。旧世代完了・失敗時は一切状態更新しない |
| `resolveMediaFilePath(String relativePath)` | `Future<String?>` | `_mediaStorageService?.resolveManagedFilePath(relativePath)` を呼び出す。未設定または例外時は `null` を返す（画面クラッシュ防止） |
| `clearCacheForGame(String gameId)` | `void` | ゲーム削除時などに `gameId.trim()` のキャッシュ・日付別グループ・最新日・並び順設定・ロード済みフラグ・エラー・一覧該当要素を安全に除去し `notifyListeners()` |

<!-- trace: AC-TMGR-52-1: detailed-design -->
<!-- trace: AC-TMGR-52-2: detailed-design -->
<!-- trace: AC-TMGR-54-2: detailed-design -->
<!-- trace: AC-TMGR-53-2: detailed-design -->

### 2.2 SC-07 画面状態分岐（優先順位）およびタイムライン平坦化仕様

SC-07 で対象ゲームを表示する際は常に `final currentGame = controller.gameForAlbum(gameId) ?? widget.game`、`dateGroups = controller.dateGroupsForGame(gameId)`、`timelineOrder = controller.timelineOrderForGame(gameId)`、`latestPlayedOn = controller.latestPlayedOnForGame(gameId)` を参照し、対象ゲーム情報バーは状態分岐と連動して描画する。また画面全体の狭幅・文字拡大耐性（`320dp`/`360dp` × `TextScaler.linear(1.6)`〜`2.0` / Android `font_scale 1.5`）として、以下を共通適用する:
- **`AppBar.title`**: 中央タイトル `Column`（「冒険アルバム」＋「`SC-07`」）を `FittedBox(fit: BoxFit.scaleDown)` で包み、`toolbarHeight: 64` 内で 2 行折り返しや垂直・水平オーバーフローが発生しないようにする。
- **対象ゲーム情報バー上段（`_buildGameInfoBar`）**: タイトルチップ・プレイ状態バッジ・プラットフォーム群と、`openedFromAlbumList == true` 時の「一覧へ戻る」ボタン（`Key('album_back_to_list_button')`）を横幅いっぱいの `Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6)` で配置し、`320dp`＋`2.0x` 時も相互に圧迫せず自然に折り返すようにする。

1. **対象ゲーム削除済み／未存在**: `isGameNotFound == true` → `Key('album_game_not_found_state')`（「このゲームは見つかりませんでした」案内と `Key('album_not_found_back_button')`）のみを表示し、対象ゲーム情報バー・時系列並び順切替バー・日付見出し・記録一覧・記録追加ボタンは描画しない。
2. **初回読み込み中／キャッシュ空再試行中**: `(!hasLoadedAlbum && errorMessage == null) || (isLoading && entries.isEmpty)` → `Key('album_loading_indicator')` のみを表示し、対象ゲーム情報バー（「0件」「0日」「未記録」）・並び順切替バー・空状態・記録追加ボタンは描画しない（初回フレームおよびキャッシュ空での再試行中に空状態へ誤遷移しないことを保証）。
3. **読み込み失敗（キャッシュ空時）**: `errorMessage != null && entries.isEmpty` → `Key('album_error_state')` と `Key('album_retry_button')` のみを表示し、対象ゲーム情報バー・並び順切替バー・空状態・記録追加ボタンは描画しない（データ消失の誤認を防止）。
4. **読み込み失敗（既存キャッシュあり時）**: 対象ゲーム情報バー（`currentGame`、件数、冒険日数、最終記録日、`openedFromAlbumList == true` 時のみ `Key('album_back_to_list_button')`）＋上部に `Key('album_error_banner')` と `Key('album_retry_button')` ＋「冒険を記録する」ボタン＋時系列並び順切替バー＋既存のキャッシュ済み日付別時系列一覧を維持表示する（並び順切替もキャッシュ上で安全に動作し、既存データを失わない）。
5. **記録0件（ロード完了確定の空状態）**: 対象ゲーム情報バー（`0件` / `0日` / `未記録`）＋古書ページ風空状態カード `Key('album_empty_state')` ＋「冒険を記録する」ボタン `Key('album_empty_add_record_button')`（`adventureRecordController != null` 時）を表示する（日付見出しおよび `Key('album_timeline_order_bar')` は非表示）。
6. **記録あり（ロード完了確定）**:
   - 対象ゲーム情報バー: `Key('album_entry_count')`（`${entries.length}件`）、`Key('album_date_group_count')`（`${dateGroups.length}日`）、`Key('album_last_played_on')`（`latestPlayedOn` の `YYYY/MM/DD`）。
   - 「冒険を記録する」ボタン（`Key('album_add_record_button')`、`adventureRecordController != null` 時）。
   - 時系列並び順切替バー（`Key('album_timeline_order_bar')`）: ラベル「表示順」＋「新しい順」（`Key('album_order_newest_button')`）＋「古い順」（`Key('album_order_oldest_button')`）。いずれも `minimumSize: Size(48, 48)`・`Semantics(button: true, selected: ...)`・`Wrap` 折り返し対応。
   - **遅延描画用タイムライン平坦化リスト（`List<_AlbumTimelineItem>`）**:
     - `dateGroups` を順に走査し、各 `group` について以下のアイテムを生成する:
       1. `_AlbumDateHeaderItem(group: group)` → `_DateSectionHeader(key: Key('album_date_section_${group.dateKey}'))` を描画。内部に日付見出し（`Key('album_date_section_title_${group.dateKey}')`: `YYYY/MM/DD`）と当日件数バッジ（`Key('album_date_section_count_${group.dateKey}')`: `この日 ${group.entryCount}件`）を `Wrap` で配置。
       2. `group.entries` の各 `entry`（`indexInDate = 1..group.entryCount`, `globalPageIndex = 1..entries.length`）について `_AlbumEntryRowItem` → タイムライン縦レール付き `_AlbumPageCard` を描画する。`_AlbumPageCard` 内部では `final presentation = AlbumEntryPresentation.fromEntry(entry)` を構築し、カード全体を `Semantics(container: true, explicitChildNodes: true)` で 1 記録としてまとめたうえで以下を描画する:
         - **写真エリア（`presentation.hasMedia` 時のみ）**:
           - 単一写真（`photoCount == 1`）: 控えめな紙テープ装飾（`ExcludeSemantics`）付き白台紙枠（`Key('album_entry_media_gallery_${entry.id}')`）内に `AlbumMediaThumbnail(width: double.infinity, height: 196, cacheWidth: 800, semanticLabel: '写真 1枚')` を描画。欠損時は `_buildMissingPhotoBox(asset, width: double.infinity, height: 196)` で台紙幅を維持する。
           - 複数写真（`hasMultiplePhotos`）: 横スクロール `ListView.separated`（`Key('album_entry_media_gallery_${entry.id}')`、高さ 152）内に `presentation.orderedMediaAssets` を順に描画。各タイルは `AlbumMediaThumbnail(width: 184, height: 138, cacheWidth: 600, semanticLabel: '写真 ${index + 1} / ${presentation.photoCount}')` と右下順序バッジ（`Key('album_entry_media_index_${asset.id}')`、`ExcludeSemantics`）を重ね、欠損時は `_buildMissingPhotoBox(asset, width: 184, height: 138, reserveBadgeBottomPadding: true)` 内部を `FittedBox(fit: BoxFit.scaleDown)`＋下部余白（`bottom: 28`）で保護し文字拡大時のオーバーフローおよび右下順序バッジとの重畳を防止する。
         - **メタ情報行**: 冒険日（`presentation.formattedDate`）、複数写真枚数（`写真 ${presentation.photoCount}枚`）、同日複数記録時の同日内順序バッジ（`Key('album_entry_same_day_order_${entry.id}')`: `同日 $indexInDate / ${group.entryCount}`）、全体ページ表記（`Key('album_entry_page_number_${entry.id}')`: `$globalPageIndex / ${entries.length}`）を `Wrap` で配置する。
         - **感想エリア（`presentation.hasComment` 時のみ）**: 古書調の細い区切り線（`Key('album_entry_comment_divider_${entry.id}')`）＋ `Text(presentation.displayComment!, key: Key('album_entry_comment_${entry.id}'), softWrap: true)` で改行・絵文字・長文をそのまま表示する。`!presentation.hasComment` 時は区切り線・感想枠・捏造文言を一切描画しない。
         - **次回プレイメモエリア（`presentation.hasNextTimeMemo` 時のみ）**: `Key('album_entry_next_memo_section_${entry.id}')` に非公開ラベル＋`Text(presentation.displayNextTimeMemo!, key: Key('album_entry_next_memo_${entry.id}'), softWrap: true)` を表示する。
         - **日付のみ表記（`presentation.isDateOnly` 時のみ）**: `Key('album_entry_date_only_${entry.id}')`（「日付のみの冒険記録」）を表示する。
     - `SliverList.builder(key: const Key('album_entries_list'), itemCount: timelineItems.length, itemBuilder: ...)` によりビューポート近傍の要素のみ遅延構築する。

### 2.3 SC-18 画面状態分岐（優先順位）

1. **初回読み込み中／キャッシュ空再試行中**: `(!hasLoadedSummaries && summariesErrorMessage == null) || (isLoadingSummaries && summaries.isEmpty)` → ローディングインジケータ（`Key('album_list_loading_indicator')`）表示（初回フレーム・キャッシュ空再試行中の空状態誤遷移を防止）。
2. **読み込み失敗（キャッシュ空時）**: `summariesErrorMessage != null && summaries.isEmpty` → `Key('album_list_error_state')` と `Key('album_list_retry_button')` を表示。
3. **読み込み失敗（既存キャッシュあり時）**: 上部に `Key('album_list_error_banner')` と `Key('album_list_retry_button')` を表示しつつ、既存の一覧を維持表示。
4. **登録ゲーム0件（ロード完了確定の空状態）**: `summaries.isEmpty` → `Key('album_list_empty_state')` と「ゲームを登録する」ボタン `Key('album_list_register_game_button')`（`gameController != null` 時、SC-04 へ `popOnCreate: true` で遷移）を表示。
5. **登録ゲームあり**: `Key('album_list_view')` に対象ゲームごとの `GameAlbumSummary` カードを表示し、タップで対象 `summary.game`・`openedFromAlbumList: true`・`adventureRecordController` を渡して SC-07 へ遷移。

### 2.4 SC-07 / SC-18 / SC-05 / SC-04 / SC-03 の画面遷移と再同期

- **SC-03 → SC-18（アルバム一覧）**:
  - `GameShelfScreen` ヘッダーの `Key('shelf_album_list_button')` から `AdventureAlbumListScreen(controller: albumController, gameController: gameController, adventureRecordController: adventureRecordController)` へ遷移する。
- **SC-03 → SC-04（ゲーム新規登録）→ SC-05（ゲーム詳細）**:
  - `GameShelfScreen._openRegisterForm()` は `GameFormScreen(controller: gameController, adventureRecordController: adventureRecordController, adventureAlbumController: adventureAlbumController)` を `popOnCreate: false`（既定）で開く。登録成功時は `pushReplacement` 先の `GameDetailScreen` へ `adventureAlbumController` を引き継ぐため、登録直後の SC-05 でも「アルバムを見る」ボタンと削除時キャッシュ同期が有効に機能する。
- **SC-18（0件空状態）→ SC-04（ゲーム登録）→ SC-18 復帰同期**:
  - `AdventureAlbumListScreen` は `GameFormScreen(controller: gameController, adventureRecordController: adventureRecordController, adventureAlbumController: controller, popOnCreate: true)` を `await Navigator.push<Game?>` で開く。
  - 新規登録成功時は `Navigator.pop(savedGame)` で SC-18 へ直接復帰するため、`await` が完了したタイミングで `controller.loadAlbumSummaries()` を確実に再実行し、登録したゲームのアルバムカード（`記録：0件` / `最終：まだ記録なし`）を即時表示する。キャンセル時は `null` が返り再読込を行わず空状態を維持する。
- **SC-18 → SC-07（ゲーム別アルバム閲覧）→ SC-18 復帰同期**:
  - タップした `summary.game` に `openedFromAlbumList: true` と `adventureRecordController` を渡して `AdventureAlbumScreen` を開く。SC-07 上の「一覧へ戻る」（`Key('album_back_to_list_button')`）または左上戻るボタン（`Key('album_back_button')`）で `Navigator.pop()` すると SC-18 へ復帰し、`controller.loadAlbumSummaries()` を再実行して SC-07 側で追加された記録の件数・最終記録日・代表写真を即時更新する。
- **SC-05 → SC-07（アルバム閲覧）→ SC-05 復帰**:
  - `GameDetailScreen` の「アルバムを見る」（`Key('game_detail_album_button')`）から `AdventureAlbumScreen(game: currentGame, controller: adventureAlbumController, adventureRecordController: adventureRecordController, openedFromAlbumList: false)` を開く。SC-05 起点のため `Key('album_back_to_list_button')` は非表示とし、左上戻るボタンまたは OS 戻る操作で SC-05 へ 1 段戻る。
- **SC-07 → SC-06（記録追加）→ SC-07 復帰同期**:
  - `AdventureEntryFormScreen(game: currentGame, controller: adventureRecordController)` へ遷移し、`await Navigator.push<AdventureEntry?>` で保存結果（非 `null`）を受け取った場合は即座に `controller.loadAlbumForGame(currentGame.id)` を再実行して、選択中の時系列順を維持したまま最新の日付別グループへ即時反映する（同時に `AdventureRecordController` は保存時にキャッシュ更新済みのため SC-05 側も整合する）。キャンセル／戻る時は `null` のため既存表示を維持する。
- **FR-M04 日付変更（SC-05 → SC-06 編集）→ SC-07 再同期（FR-A02）**:
  - SC-05 から既存記録の日付を SC-06 編集モードで変更したのち同一セッション内で SC-07 を再び開いた場合、`initState` の `loadAlbumForGame(gameId)` が SQLite から最新の `played_on` を再取得し、選択中の `timelineOrderForGame(gameId)`（同一セッション内保持値）に従って `AlbumDateGroup` と `latestPlayedOnForGame` を再構築する。変更元の日に他に記録がなくなれば旧日付見出しは自動消滅し、変更先の日付に既存記録があれば同一日付セクションへ自動統合（`この日 N件`・`同日 1 / N` 等に更新）される。

## 3. 異常時の処理とデータ保全

- **同日複数記録・同一作成時刻の決定的処理**: 同一 `playedOn`・同一 `createdAt` の記録が存在しても、キー衝突や上書きを起こさず `id ASC` タイブレークで全件を順序保持して表示する。
- **DB 読み込み失敗**: 例外を握りつぶして空状態に誤変換せず、必ずエラー状態またはエラーバナーを表示する。既存キャッシュ・日付別グループ・選択済み並び順がある場合は絶対にクリアしない。再試行成功時はエラーを解除し最新の日付別一覧へ復旧する。
- **対象ゲーム削除済み／未存在**: `getGameById(gameId)` が `null` を返した場合は別ゲームの記録を取得・表示せず、専用案内画面のみを表示する。
- **空 `gameId` の指定**: `LocalAdventureAlbumRepository` は `ArgumentError` を送出し、`AdventureAlbumController` は安全に未存在状態として扱いクラッシュさせない。
- **画像ファイル欠損・破損・不正パス**: `resolveMediaFilePath` が `null` を返すか `Image.file` の `errorBuilder` が呼ばれた場合、例外を伝播させず代替プレースホルダー（SC-07 単一写真は横幅維持の「画像を読み込めませんでした」枠、複数写真は `FittedBox` で文字拡大オーバーフロー防止済みの代替枠、SC-18 表紙は古書表紙アイコン枠）を表示し、同一記録の感想・日付・他写真や同日付の他記録の閲覧を妨げない。
- **任意項目の省略・空白のみ入力（FR-A03）**: `AlbumEntryPresentation` が未入力・空白のみの感想／次回メモを `null` 扱いとし、写真なし・文章なし・次回メモなし・日付のみの全パターンで空枠や架空文言を描画せず、元の保存データを改変しない。
- **多重遷移・非同期競合**: `AdventureAlbumController` の世代カウンタで遅延レスポンスによる上書きを防止し、SC-05 では `isGameActionDisabled` により削除・編集中にアルバム画面へ誤遷移しないよう抑止する。
- **読み取り専用・インメモリ保全**: アルバム関連のすべての操作（日付別グルーピング、時系列順切替、および `AlbumEntryPresentation` による一体表示モデル生成を含む）で DB 書き込み・ファイル削除・元写真へのアクセスを一切行わず、既存ゲーム・冒険記録・管理コピー・端末元写真を完全に保護する。

<!-- trace: AC-TMGR-52-3: detailed-design -->
<!-- trace: AC-TMGR-54-3: detailed-design -->
<!-- trace: AC-TMGR-53-3: detailed-design -->

## 4. 変更履歴

| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-12-19 | TMGR-103 | 初版作成（FR-A01 / TMGR-52 / 統合元 TMGR-106：責務・依存方向・状態遷移・レース抑止・異常処理・画面遷移契約を定義） |
| 2026-12-19 | TMGR-103 | 設計レビュー指摘対応（DR-TMGR-103-01〜05） |
| 2026-12-27 | TMGR-103 | コード／セキュリティレビュー軽微指摘対応（SR-TMGR-103-01: `CustomScrollView` + `SliverList.builder` 遅延描画、CR-TMGR-103-03: `Wrap` 折り返し） |
| 2026-12-28 | TMGR-105 | FR-A02（TMGR-54 / 統合元 TMGR-108）追加：`AlbumDateGroup`・`AlbumTimelineOrder`・Controller 日付別派生状態・SC-07 平坦化タイムライン遅延描画・日付見出し・同日内順序・並び順切替契約を定義 |
| 2026-12-28 | TMGR-105 | 設計レビュー指摘対応（DR-TMGR-105-02: FR-A01 の `AlbumMediaThumbnail`・SC-18 5段階状態分岐・SC-03/04/05 接続契約・エラー定型文・`ArgumentError` 契約を正本へ完全復元し、FR-A02 セッション内並び順保持とアプリ再起動時既定復帰を明記） |
| 2026-12-30 | TMGR-104 | FR-A03（TMGR-53 / 統合元 TMGR-109）追加：純粋 Dart `AlbumEntryPresentation`・`AlbumEntryLayoutMode`、`AlbumMediaThumbnail.semanticLabel`、SC-07 一体表示カード（紙テープ装飾・複数写真順序バッジ・欠損時フル幅＆文字拡大耐性・省略時非表示契約・Semantics コンテナ構造）を定義 |
| 2026-12-30 | TMGR-104 | 設計レビュー指摘対応（DR-TMGR-104-01: `AppBar.title` の `FittedBox` 保護と `_buildGameInfoBar` 上段の `Wrap` 化・複数写真欠損時の下部バッジ余白確保を明記、DR-TMGR-104-02: `semanticSummaryLabel` を削除し `Semantics(container: true, explicitChildNodes: true)`＋子要素順次読み上げへ統一） |
