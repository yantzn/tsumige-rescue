# 詳細設計書: ゲーム手動登録機能

## 1. モジュール・ディレクトリ構成
Flutterアプリ（`app/`）のFeature-first構造に従い、共通テーマを `app/theme`、手動登録機能を `features/game_library` 配下に配置する（TMGR-40・TMGR-79）。
<!-- trace: FR-G01: detailed-design -->

```
app/lib/
├── main.dart
├── app/
│   └── theme/
│       └── antique_book_theme.dart     # 古書調共通テーマ・配色トークン・フォーム部品スタイル
└── features/
    └── game_library/
        ├── domain/
        │   ├── game.dart                         # ゲームEntityおよびPlayStatus Enum
        │   ├── game_repository.dart              # GameRepositoryインターフェース
        │   └── game_related_record_gateway.dart  # 関連記録件数取得・段階的削除の抽象境界
        ├── data/
        │   └── local_game_repository.dart        # ローカル永続化リポジトリ実装
        └── presentation/
            ├── game_shelf_screen.dart            # SC-03 ゲーム棚画面
            ├── game_form_screen.dart             # SC-04 ゲーム登録・編集画面
            ├── game_detail_screen.dart           # SC-05 ゲーム詳細画面
            ├── play_status_badge.dart            # プレイ状態バッジ共通部品
            └── game_controller.dart              # 画面状態管理Controller
```

## 2. ドメインモデル設計
### 2.1 Game エンティティ
- `id` (String): UUID v4形式
- `title` (String): ゲームタイトル
- `platform` (String?): 機種名
- `playStatus` (PlayStatus): プレイ状態
  - `notStarted`: 未プレイ（初期値）
  - `playing`: プレイ中
  - `paused`: 中断中
  - `completed`: クリア済み
  - `abandoned`: 終了／断念（旧表記 `終了・断念` も `PlayStatus.fromString` で後方互換読込する）
<!-- trace: FR-G03: detailed-design -->
<!-- trace: AC-TMGR-42-1: detailed-design -->
<!-- trace: AC-TMGR-42-2: detailed-design -->
<!-- trace: AC-TMGR-42-3: detailed-design -->
- `createdAt` (DateTime): 作成日時
- `updatedAt` (DateTime): 更新日時

### 2.2 GameRepository インターフェース
```dart
abstract class GameRepository {
  Future<List<Game>> getGames();
  Future<Game?> getGameById(String id);
  Future<void> saveGame(Game game);
  Future<void> updateGame(Game game);
  Future<void> deleteGame(String id);
}

abstract class GameRelatedRecordGateway {
  Future<int> countRelatedRecords(String gameId);
  Future<void> deleteRelatedRecords(String gameId);
}
```
<!-- trace: FR-G02: detailed-design -->
<!-- trace: FR-G05: detailed-design -->

- `Game.copyWithUpdate({required String title, String? platform, PlayStatus? playStatus, DateTime? updatedAt})`:
  - `id` および `createdAt` を保持したまま、タイトルの前後空白トリム（空欄・空白のみは `ArgumentError`）、プラットフォームの前後空白トリム（空欄・空白のみは `null` へ正規化）、プレイ状態、`updatedAt` を更新した `Game` を生成する。
- `LocalGameRepository.updateGame(Game game)`:
  - トランザクション内で `UPDATE games SET title = ?, platform = ?, play_status = ?, updated_at = ? WHERE id = ?` を実行し、更新対象行数が 0 件の場合は `StateError` をスローして呼び出し元へ通知する。
  - 既存の `saveGame(Game game)` は新規追加専用（重複IDは制約違反として拒否）を維持し、既存レコードの誤上書きを防止する。
- `GameController.updateGame({required Game original, required String title, String? platform, required PlayStatus playStatus})`:
  - タイトル必須チェック後、`original.copyWithUpdate(...)` で更新済みエンティティを生成し、`repository.updateGame(...)` → `repository.getGames()` で一覧を再同期する。
  - 例外発生時は `errorMessage` に「ゲームの更新に失敗しました」を設定し、一覧・既存レコードを破壊せず `null` を返す。
  - `findGameById(String id)` により、詳細画面が `controller` の最新状態を参照できるようにする。
<!-- trace: AC-TMGR-41-1: detailed-design -->
<!-- trace: AC-TMGR-41-2: detailed-design -->
<!-- trace: AC-TMGR-41-3: detailed-design -->

### 2.3 タイトル検索と一覧状態管理（FR-G04 / TMGR-86）
<!-- trace: FR-G04: detailed-design -->
<!-- trace: AC-TMGR-43-1: detailed-design -->
<!-- trace: AC-TMGR-43-2: detailed-design -->
<!-- trace: AC-TMGR-43-3: detailed-design -->
- `Game.matchesTitleQuery(String query)`（ドメイン層純粋メソッド）:
  - `final normalized = query.trim().toLowerCase();`
  - `normalized.isEmpty` の場合は `true`（検索未指定として全件一致）。
  - それ以外は `title.toLowerCase().contains(normalized)` で部分一致（前方・中間・後方一致、英字大小文字非区別）を判定する。SQLの `LIKE` ワイルドカード（`%`, `_` 等）を解釈せずリテラル文字として安全に照合する。
- `GameController` の検索・一覧状態:
  - `_searchQuery`（初期値 `''`）、`searchQuery` getter、`isSearching` getter（`_searchQuery.trim().isNotEmpty`）。
  - `games` getter は全登録ゲーム（`_games`）を保持・返却し、検索クエリ変更によって元データを改変・削除しない。
  - `filteredGames` getter は `isSearching` が `false` のとき `_games` をそのまま返し、`true` のときは `_games.where((g) => g.matchesTitleQuery(_searchQuery)).toList()` を返す（作成日時降順を維持）。
  - `updateSearchQuery(String query)` で検索語を更新し `notifyListeners()` で画面へ即時反映する。
  - `clearSearchQuery()` で `_searchQuery = ''` とし、全件一覧へ戻す。
  - `loadGames()` で読み込みエラーが発生した場合、一覧読み込み専用の `loadErrorMessage`（および互換用の `errorMessage`）に「ゲーム一覧の取得に失敗しました」を設定するが、既に読み込み済みの `_games` は消去せず保護する。`registerGame()` / `updateGame()` のエラーは `errorMessage` のみに設定し、`loadErrorMessage` へは波及させない（登録・更新後の再取得成功時に `loadErrorMessage` をクリアする）。
- `GameShelfScreen`（SC-03・StatefulWidget 化）:
  - `TextEditingController` で検索欄（`Key('game_search_input')`）を管理し、`controller.searchQuery` が外部操作（「検索を解除」ボタン等）でクリアされた際も入力欄の表示を同期する。
  - 検索欄クリアボタン（`Key('game_search_clear_button')`）は入力がある間だけ表示し、タップで検索解除する。
  - 表示状態の優先順位:
    1. `controller.isLoading && controller.games.isEmpty`: ローディング表示
    2. `controller.loadErrorMessage != null && controller.games.isEmpty`: エラー状態カード（`Key('shelf_error_state')`、原因メッセージ＋「再試行」ボタン `Key('shelf_retry_button')`）
    3. `controller.games.isEmpty`: 登録0件空状態（`Key('empty_shelf_message')`、「ゲームが登録されていません」＋案内＋「ゲームを登録する」ボタン `Key('empty_shelf_register_button')` → SC-04）
    4. `controller.games.isNotEmpty`: `controller.loadErrorMessage != null` の場合は上部にエラーバナー（`Key('shelf_error_banner')`＋再試行ボタン `Key('shelf_retry_button')`）を常に併記しつつ、`controller.filteredGames.isEmpty` なら検索結果0件空状態（`Key('empty_search_result_message')`、「「<検索語>」に一致するゲームが見つかりません」＋案内＋「検索を解除」ボタン `Key('empty_search_clear_button')`）、それ以外は一覧表示（`Key('game_list_view')`）を描画する。
  - 各カードにタイトル・プラットフォーム（登録時）・`PlayStatusBadge`・右向き矢印を表示し、タップで `GameDetailScreen`（SC-05）へ遷移する。SC-03 プレビュー（`library.webp`）にある状態絞り込みチップ・下部4ナビ・設定アイコン・表紙画像は承認済み要件外のため配置しない。

### 2.4 登録ゲームの削除と関連記録影響確認（FR-G05 / TMGR-87）
<!-- trace: AC-TMGR-44-1: detailed-design -->
<!-- trace: AC-TMGR-44-2: detailed-design -->
<!-- trace: AC-TMGR-44-3: detailed-design -->
- `GameRelatedRecordGateway`（Domain 抽象、`app/lib/features/game_library/domain/game_related_record_gateway.dart`）:
  - `countRelatedRecords(String gameId)`: 対象ゲームに紐付く関連記録（冒険記録等）の件数を返す。
  - `deleteRelatedRecords(String gameId)`: 対象ゲームに紐付く関連記録を段階的に削除する。
  - 既定実装 `NoopGameRelatedRecordGateway`: 現時点では `adventure_entries` / `media_assets` が未実装のため、`countRelatedRecords` は `0`、`deleteRelatedRecords` は無処理とする。
- `LocalGameRepository.deleteGame(String id)`:
  - トランザクション内で `DELETE FROM games WHERE id = ?` を実行し、削除件数が `0` 件の場合は `StateError('削除対象のゲームが見つかりません: $id')` をスローして他レコードへの影響を防ぐ。
- `GameController` の削除関連メソッド:
  - コンストラクタで任意の `GameRelatedRecordGateway? relatedRecordGateway`（既定 `const NoopGameRelatedRecordGateway()`）を受け取る。
  - `Future<int?> getRelatedRecordCount(String gameId)`: 削除確認ダイアログ表示前に関連記録件数を取得する。例外発生時は `_errorMessage = '関連記録の確認に失敗しました'` を設定して `null` を返し、確認なしで削除へ進ませない。
  - `Future<bool> deleteGame(String id)`:
    1. 処理開始時に `_isLoading = true; _errorMessage = null; notifyListeners();` とする。
    2. 承認済み方針（D-F01 / TF-D06：`ON DELETE CASCADE` 不使用）に従い、まず `_relatedRecordGateway.deleteRelatedRecords(id)` を実行し、成功した場合のみ `_repository.deleteGame(id)` を実行する段階的削除を行う。
    3. 削除後に `_games = await _repository.getGames(); _loadErrorMessage = null;` で最新一覧を同期し、`true` を返す。
    4. いずれかの段階で例外が発生した場合は `_errorMessage = 'ゲームの削除に失敗しました'` を設定して `false` を返し、既存の `_games` を破壊しない（関連記録削除失敗時はゲーム本体削除を行わない）。
- `GameDetailScreen`（SC-05・StatefulWidget 化）:
  - 既存「編集」ボタンの下に破壊的操作ボタン「削除」（`Key('game_detail_delete_button')`、`crimsonError` 枠線・アイコン・テキスト、高さ 48dp 以上、`controller != null` 時に表示）を配置する（削除導線は人間承認方針により SC-05 のみに配置し、SC-04 には配置しない）。
  - 処理中フラグ `_isDeleting` により二重押下を防止する。
  - 「削除」ボタン押下時:
    1. `controller.getRelatedRecordCount(currentGame.id)` で関連記録件数を取得。`null`（取得失敗）の場合は `crimsonError` のエラー SnackBar を表示してダイアログを開かずに留まる。
    2. 削除確認ダイアログ（`AlertDialog`, `Key('game_delete_confirm_dialog')`）を表示する:
       - タイトル: `ゲームを削除しますか？`
       - 本文: 対象ゲーム名 `「${currentGame.title}」を削除します。` と関連記録への影響（1件以上: `このゲームに紐付く関連記録（${count}件）もあわせて削除されます。削除後は元に戻せません。` / 0件: `関連記録（0件）を含め、このゲームの情報は元に戻せません。`）。
       - 操作ボタン: `キャンセル`（`Key('game_delete_cancel_button')`）および `削除する`（`Key('game_delete_confirm_button')`, `crimsonError` 背景 + `onLeather` 文字）。
    3. キャンセル（またはダイアログ外/戻るによる閉じ）時は削除処理を呼び出さず、対象ゲーム・関連記録ともに保持したまま詳細画面に留まる。
    4. 確定時は `controller.deleteGame(currentGame.id)` を呼び出し、成功時は詳細画面を閉じて `GameShelfScreen` へ戻り SnackBar「ゲームを削除しました」を表示する（最後の1件削除時は SC-03 の登録0件空状態が表示される）。失敗時は詳細画面に留まり、`crimsonError` のエラー SnackBar を表示する。

## 3. 入力バリデーション・エラー処理
- **タイトル入力仕様**:
  - `title.trim().isEmpty` の場合、エラーメッセージ「タイトルを入力してください」を表示する。
  - バリデーションエラー時は保存処理を実行せず、入力フォームに留まる。
<!-- trace: AC-TMGR-40-1: detailed-design -->
- **空状態・一覧表示**:
  - `getGames()` の結果が0件の場合、`GameShelfScreen` は空状態ウィジェット（「ゲームが登録されていません」）を表示する。
<!-- trace: AC-TMGR-40-2: detailed-design -->
- **例外発生時の保護**:
  - DB書き込み等で例外が発生した場合は、SnackBar等でエラーメッセージ「ゲームの保存に失敗しました」を表示し、ユーザーの入力内容をクリアせずに保持する。
  - 既存のゲームデータへの上書きや予期せぬ削除は発生させない。
<!-- trace: AC-TMGR-40-3: detailed-design -->

## 4. 画面遷移フロー
1. アプリ起動 → `GameShelfScreen`（SC-03）を表示。
2. FAB「＋」タップ → `GameFormScreen`（SC-04・新規登録モード）へ画面遷移。
3. `GameFormScreen`（新規登録モード）でタイトル等を入力し「登録する」タップ:
   - バリデーション成功 → リポジトリに保存 → `GameDetailScreen`（SC-05）へ遷移。
4. `GameShelfScreen` で登録済みカードをタップ → `GameDetailScreen`（SC-05）へ遷移。
5. `GameDetailScreen`（SC-05）の「編集」ボタンタップ → `GameFormScreen(controller: controller, initialGame: currentGame)`（SC-04・編集モード）へ遷移。
   - 初期値として対象ゲームのタイトル・プラットフォーム（`null` の場合は空欄）・プレイ状態を表示する。
   - ヘッダータイトルは「ゲーム編集」（画面ID `SC-04`）、導入見出しは「ゲーム情報を編集」、リボンは「ゲームの編集」、主ボタンは「更新する」とする。
   - バリデーション成功 → `controller.updateGame(...)` で永続化 → SnackBar「ゲーム情報を更新しました」を表示し、`GameDetailScreen` へ戻る（詳細画面・ゲーム棚ともに最新プラットフォームへ即時反映）。
   - 「キャンセル」または戻るボタン押下時は更新せず `GameDetailScreen` へ戻り、既存データを保持する。
   - 保存失敗時はエラーSnackBarを表示し、入力内容を保持したまま編集画面に留まる。

## 5. 古書調デザイン詳細仕様（TMGR-79 / SC-04基準）
<!-- trace: AC-TMGR-79-1: detailed-design -->

- **参照プレビュー**: `docs/designs/asset-reference/screens/gameForm.webp`（SC-04）
- **参照素材（未承認）**: `docs/designs/asset-reference/sc-04-cover-preview.webp`（本番同梱は承認待ち。`app/assets/` への配置・`pubspec.yaml` 登録は行わない）

### 5.1 配色トークン（`AntiqueBookColors`）
| トークン | HEX | 用途 | コントラスト設計（WCAG AA 4.5:1 以上） |
| --- | --- | --- | --- |
| `parchmentBackground` | `#F5EFE0` | 画面全体背景（羊皮紙ベース） | `inkPrimary` と 約13.2:1 |
| `paperSurface` | `#FBF7EE` | ヘッダー背景・フォームカード・入力欄・表紙枠背景（明るい紙面） | `inkPrimary` と 約14.2:1 |
| `agedPaperSurface` | `#EAE0CA` | 表紙枠内側プレースホルダー等の控えめな古紙背景 | `inkPrimary` と 約11.4:1 |
| `inkPrimary` | `#2E241B` | ヘッダータイトル・導入見出し・外部ラベル・入力文字（濃茶インク） | 高視認性 |
| `inkSecondary` | `#5E4D3B` | 案内文・ヒント・補助説明・画面ID表記（茶インク） | `paperSurface` と 約7.5:1 |
| `leatherPrimary` | `#6E3F24` | 主ボタン背景・フォーカス枠・FAB（革装丁） | `onLeather` (`#FFFBF2`) と 約8.5:1 |
| `ribbonLeather` | `#7D4E2D` | フォーム左上リボン「ゲームの登録」背景（暖色の革茶） | `onLeather` (`#FFFBF2`) と 約6.4:1 |
| `onLeather` | `#FFFBF2` | 主ボタン・リボン上の文字 | 高視認性 |
| `antiqueGold` | `#9A7B4F` | 導入キッカー `✦ MY ADVENTURE MEMORIES`・ヘッダー下線アクセント | `parchmentBackground` と視認性確保 |
| `borderDefault` | `#C7B697` | 入力欄通常枠・カード外枠・戻るボタン枠・表紙枠（紙の縁） | 明確な境界視認 |
| `crimsonError` | `#A62C2B` | 必須項目エラー文字・エラー枠・失敗SnackBar（封蝋の深紅） | `paperSurface` と 約6.5:1、`parchmentBackground` と 約6.1:1 |
| `errorSurface` | `#F8E5E3` | エラー時の補助強調背景 | `crimsonError` と 約5.6:1 |
| `disabledSurface` | `#E3D9C6` | 無効ボタン背景 | 状態識別可能 |
| `disabledText` | `#8B7B65` | 無効ボタン文字・保存中インジケータ | 無効状態識別用 |

### 5.2 文字・タイポグラフィ
- ヘッダータイトル: `18sp` / `FontWeight.w700` / `letterSpacing: 0.6` / `inkPrimary`（中央寄せ）
- ヘッダー画面ID（`SC-04`）: `11sp` / `FontWeight.w600` / `letterSpacing: 1.0` / `inkSecondary`
- 導入キッカー（`✦ MY ADVENTURE MEMORIES`）: `11sp` / `FontWeight.w700` / `letterSpacing: 1.4` / `antiqueGold`
- 導入見出し（`新しいゲームを登録`）: `24sp` / `FontWeight.w700` / `letterSpacing: 0.6` / `inkPrimary`
- 案内文（`あなたのゲーム棚に、一冊を加えよう。`）: `14sp` / `FontWeight.w400` / `inkSecondary`
- フォーム左上リボン（`ゲームの登録`）: `13sp` / `FontWeight.w700` / `letterSpacing: 0.6` / `onLeather`
- 入力欄外部ラベル（`タイトル（必須）` 等）: `14sp` / `FontWeight.w700` / `inkPrimary`
- 入力テキスト: `16sp` / `FontWeight.w500` / `inkPrimary`
- ヒントテキスト: `14sp` / `FontWeight.w400` / `inkSecondary`
- エラーテキスト: `13sp` / `FontWeight.w600` / `crimsonError`
- ボタンラベル: `15sp` / `FontWeight.w700` / `letterSpacing: 0.6`

### 5.3 余白・角丸・表紙枠・タップ領域・キーボード操作
- **明るい紙色ヘッダー**: 背景 `paperSurface`、下枠線 `1.2dp` (`borderDefault`)、左側に角丸 `10dp` の戻るボタン枠（タップ領域 48dp×48dp）、中央に「ゲーム登録」＋「SC-04」、右側はバランス用余白（ホーム遷移ボタンは今回対象外）。
- **導入エリア**: 画面外側余白 `horizontal: 16dp, top: 16dp, bottom: 24dp`。キッカー → `6dp` → 見出し → `8dp` → 案内文 → `18dp` → フォームカード。
- **フォームカード**: 背景 `paperSurface`、内側余白 `20dp`、外枠 `1.2dp` (`borderDefault`)、角丸 `16dp`、控えめな影。
- **左上リボン**: カード内左上に配置。背景 `ribbonLeather`、内側余白 `horizontal: 16dp, vertical: 7dp`、角丸（右上のみ `14dp`、他 `4dp`）、下辺に控えめな影。
- **表紙枠（承認待ちプレースホルダー）**: カード中央に配置。寸法 `204dp × 204dp`（SC-04 プレビューの正方形比率・幅比率準拠）、外枠 `paperSurface`＋`borderDefault` (`1.2dp`)＋影、内側余白 `10dp`。未承認のため画像は組み込まず、`agedPaperSurface` の枠内に本アイコンと「表紙イメージ（承認待ち）」を表示する。
- **入力欄と外部ラベル**: 外部ラベルと入力欄の間隔 `8dp`、各項目ブロック間隔 `18dp`、ボタン群との間隔 `24dp`。入力欄・ドロップダウンは角丸 `10dp`、`contentPadding: horizontal 14dp / vertical 16dp`（高さ 52dp 以上）。
- **ボタン（「登録する」「キャンセル」）**: 角丸 `10dp`、`minimumSize: Size(0, 48)`（高さ 48dp 以上を保証）。
- **キーボード操作**: `SingleChildScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag)` により、キーボード表示中でも全入力欄・エラーメッセージ・保存ボタンへスクロールして操作可能とする。

### 5.4 コンポーネント表示状態
| 部品 | 通常状態 | フォーカス / 操作状態 | エラー / 無効状態 |
| --- | --- | --- | --- |
| ヘッダー戻るボタン | 背景 `paperSurface`、枠線 `borderDefault` (`1.2dp`)、`<` アイコン `inkPrimary` | 押下時リップル、前画面へ戻る | — |
| タイトル・プラットフォーム入力欄 | 上部に外部ラベル `inkPrimary`、入力欄背景 `paperSurface`、枠線 `borderDefault` (`1.2dp`) | 枠線 `leatherPrimary` (`2.0dp`) | エラー時: 枠線 `crimsonError` (`1.8dp` / フォーカス時 `2.2dp`)、直下に「タイトルを入力してください」を `crimsonError` で表示 |
| プレイ状態ドロップダウン | 上部に外部ラベル `inkPrimary`、背景 `paperSurface`、枠線 `borderDefault` (`1.2dp`)、メニュー背景 `paperSurface` | 枠線 `leatherPrimary` (`2.0dp`) | 保存中は変更不可 |
| 保存ボタン（「登録する」） | 背景 `leatherPrimary`、文字 `onLeather`、高さ 48dp+ | 押下時リップル強調 | 保存中（無効）: 背景 `disabledSurface`、インジケータ表示、二重送信防止 |
| キャンセルボタン | 背景 `paperSurface`、枠線 `leatherPrimary` (`1.2dp`)、文字 `leatherPrimary`、高さ 48dp+ | 押下時リップル強調 | 保存中（無効）: 操作不可 |
| 通知（SnackBar） | 成功時: `leatherPrimary` 背景 + `onLeather` 文字 | — | 失敗時: `crimsonError` 背景 + `onLeather` 文字、フォーム入力内容を保持 |

### 5.5 画像素材の扱いとモック差分
- 表紙風イラスト（`docs/designs/asset-reference/sc-04-cover-preview.webp`）は同梱未承認のため、今回は枠の寸法と中央配置のみを実装し、画像の組み込みは承認待ちとする。承認後に `app/assets/` へ配置し `pubspec.yaml` へ登録する。
- SC-04 モックに含まれる「ジャンル（モック表示項目）」「下部4ナビ」「ヘッダー右のホームボタン」「編集・削除機能」は TMGR-79（FR-G01 手動登録）の対象外とする。
- SC-04 モックのプラットフォームは選択式だが、既存仕様・テストとの互換性を維持するためテキスト入力欄（自由入力）を継続する。

## 6. 変更履歴
| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-11-29 | TMGR-40 | 初版作成（モジュール構成・ドメイン・バリデーション・画面遷移） |
| 2026-11-30 | TMGR-79 | 古書調共通テーマ（`AntiqueBookTheme`）の配色・文字・余白・入力欄/ボタン/エラー状態仕様を追加 |
| 2026-11-30 | TMGR-79 | SC-04 プレビュー基準（明るい紙色ヘッダー・導入見出し/案内文・左上リボン・表紙枠承認待ち・外部ラベル配置・モック対象外整理）に更新 |
| 2026-11-30 | TMGR-80 | FR-G02（`Game.copyWithUpdate`・`GameRepository.updateGame`・`GameController.updateGame`・SC-04編集モード・SC-05編集導線と即時反映）を追加 |
| 2026-12-01 | TMGR-84 | FR-G03（`PlayStatus.abandoned` 表記を「終了／断念」へ統一＋旧表記互換、SC-03/SC-05共通の古書調 `PlayStatusBadge` を追加） |
| 2026-12-01 | TMGR-86 | FR-G04（`Game.matchesTitleQuery`・`GameController` 検索状態管理・SC-03 プレビュー基準の検索欄/登録0件/検索0件/エラー再試行UI詳細を追加） |
| 2026-12-01 | TMGR-87 | FR-G05（`GameRelatedRecordGateway`・`GameRepository.deleteGame`・`LocalGameRepository.deleteGame`・`GameController` 段階的削除・SC-05 削除ボタン/確認ダイアログ/エラー時保持詳細を追加） |
