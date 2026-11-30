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
        │   ├── game.dart               # ゲームEntityおよびPlayStatus Enum
        │   └── game_repository.dart    # GameRepositoryインターフェース
        ├── data/
        │   └── local_game_repository.dart # ローカル永続化リポジトリ実装
        └── presentation/
            ├── game_shelf_screen.dart  # SC-03 ゲーム棚画面
            ├── game_form_screen.dart   # SC-04 ゲーム登録画面
            ├── game_detail_screen.dart # SC-05 ゲーム詳細画面
            └── game_controller.dart    # 画面状態管理Controller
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
  - `abandoned`: 終了・断念
- `createdAt` (DateTime): 作成日時
- `updatedAt` (DateTime): 更新日時

### 2.2 GameRepository インターフェース
```dart
abstract class GameRepository {
  Future<List<Game>> getGames();
  Future<Game?> getGameById(String id);
  Future<void> saveGame(Game game);
}
```

## 3. 入力バリデーション・エラー処理
- **タイトル入力仕様**:
  - `title.trim().isEmpty` の場合、エラーメッセージ「タイトルを入力してください」を表示する。
  - バリデーションエラー時は保存処理を実行せず、入力フォームに留まる。
<!-- trace: AC-TMGR-40-1: detailed-design -->
- **空状態・一覧表示**:
  - `getGames()` の結果が0件の場合、`GameShelfScreen` は空状態ウィジェット（「登録されているゲームはありません」）を表示する。
<!-- trace: AC-TMGR-40-2: detailed-design -->
- **例外発生時の保護**:
  - DB書き込み等で例外が発生した場合は、SnackBar等でエラーメッセージ「ゲームの保存に失敗しました」を表示し、ユーザーの入力内容をクリアせずに保持する。
  - 既存のゲームデータへの上書きや予期せぬ削除は発生させない。
<!-- trace: AC-TMGR-40-3: detailed-design -->

## 4. 画面遷移フロー
1. アプリ起動 → `GameShelfScreen`（SC-03）を表示。
2. FAB「＋」タップ → `GameFormScreen`（SC-04）へ画面遷移。
3. `GameFormScreen` でタイトル等を入力し「保存」タップ:
   - バリデーション成功 → リポジトリに保存 → `GameDetailScreen`（SC-05）へ遷移（または前画面に戻り再描画）。
4. `GameShelfScreen` で登録済みカードをタップ → `GameDetailScreen`（SC-05）へ遷移。

## 5. 古書調デザイン詳細仕様（TMGR-79）
<!-- trace: AC-TMGR-79-1: detailed-design -->

### 5.1 配色トークン（`AntiqueBookColors`）
| トークン | HEX | 用途 | コントラスト設計（WCAG AA 4.5:1 以上） |
| --- | --- | --- | --- |
| `parchmentBackground` | `#F5EFE0` | 画面全体背景（羊皮紙ベース） | `inkPrimary` と 約13.2:1 |
| `paperSurface` | `#FBF7EE` | フォームカード・入力欄背景（明るい紙面） | `inkPrimary` と 約14.2:1 |
| `agedPaperSurface` | `#EAE0CA` | 見出しリボン・控えめな装飾背景 | `inkPrimary` と 約11.4:1 |
| `inkPrimary` | `#2E241B` | 本文・入力文字・見出し（濃茶インク） | 高視認性 |
| `inkSecondary` | `#5E4D3B` | ラベル・ヒント・補助説明（茶インク） | `paperSurface` と 約7.5:1 |
| `leatherPrimary` | `#6E3F24` | 主ボタン背景・フォーカス枠・AppBar（革装丁） | `onLeather` (`#FFFBF2`) と 約7.9:1 |
| `onLeather` | `#FFFBF2` | 主ボタン・AppBar上の文字 | 高視認性 |
| `antiqueGold` | `#B28A47` | 見出しリボン枠・アクセント線 | 装飾用途 |
| `borderDefault` | `#C7B697` | 入力欄通常枠・カード外枠（紙の縁） | 明確な境界視認 |
| `crimsonError` | `#A62C2B` | 必須項目エラー文字・エラー枠・失敗SnackBar（封蝋の深紅） | `paperSurface` と 約6.5:1、`parchmentBackground` と 約6.1:1 |
| `errorSurface` | `#F8E5E3` | エラー時の補助強調背景 | `crimsonError` と 約5.6:1 |
| `disabledSurface` | `#E3D9C6` | 無効ボタン背景 | `disabledText` (`#8B7B65`) と区別可能 |

### 5.2 文字・タイポグラフィ
- AppBarタイトル: `19sp` / `FontWeight.w700` / `letterSpacing: 0.8` / `onLeather`
- フォーム見出しリボン: `16sp` / `FontWeight.w700` / `letterSpacing: 0.6` / `inkPrimary`
- 入力欄ラベル: `14sp` / `FontWeight.w600` / `inkSecondary`（フォーカス時は `leatherPrimary`、エラー時は `crimsonError`）
- 入力テキスト: `16sp` / `FontWeight.w500` / `inkPrimary`
- ヒントテキスト: `14sp` / `FontWeight.w400` / `inkSecondary`
- エラーテキスト: `13sp` / `FontWeight.w600` / `crimsonError`
- ボタンラベル: `15sp` / `FontWeight.w700` / `letterSpacing: 0.6`

### 5.3 余白・角丸・タップ領域・キーボード操作
- 画面外側余白: `horizontal: 16dp, vertical: 20dp`
- フォームカード内側余白: `20dp`、外枠 `1.2dp` (`borderDefault`)、角丸 `12dp`
- 見出しリボン: 背景 `agedPaperSurface`、枠線 `antiqueGold` (`1.0dp`)、左側に控えめな本アイコン（`Icons.menu_book_outlined`）
- 入力フィールド間隔: `20dp`、ボタン群との間隔: `28dp`
- 入力欄・ドロップダウン: 角丸 `8dp`、`contentPadding: horizontal 14dp / vertical 16dp`（高さ 52dp 以上）
- ボタン（「登録する」「キャンセル」）: 角丸 `8dp`、`minimumSize: Size(0, 48)`（高さ 48dp 以上を保証）
- キーボード表示時: `SingleChildScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag)` により、キーボード表示中でも全入力欄・エラーメッセージ・保存ボタンへスクロールして操作可能とする。

### 5.4 コンポーネント表示状態
| 部品 | 通常状態 | フォーカス / 操作状態 | エラー / 無効状態 |
| --- | --- | --- | --- |
| タイトル・プラットフォーム入力欄 | 背景 `paperSurface`、枠線 `borderDefault` (`1.2dp`) | 枠線 `leatherPrimary` (`2.0dp`) | エラー時: 枠線 `crimsonError` (`1.8dp` / フォーカス時 `2.2dp`)、直下に「タイトルを入力してください」を `crimsonError` で表示 |
| プレイ状態ドロップダウン | 背景 `paperSurface`、枠線 `borderDefault` (`1.2dp`)、メニュー背景 `paperSurface` | 枠線 `leatherPrimary` (`2.0dp`) | 保存中は変更不可 |
| 保存ボタン（「登録する」） | 背景 `leatherPrimary`、文字 `onLeather`、高さ 48dp+ | 押下時リップル強調 | 保存中（無効）: 背景 `disabledSurface`、インジケータ表示、二重送信防止 |
| キャンセルボタン | 背景 `paperSurface`、枠線 `leatherPrimary` (`1.2dp`)、文字 `leatherPrimary`、高さ 48dp+ | 押下時リップル強調 | 保存中（無効）: 操作不可 |
| 通知（SnackBar） | 成功時: `leatherPrimary` 背景 + `onLeather` 文字 | — | 失敗時: `crimsonError` 背景 + `onLeather` 文字、フォーム入力内容を保持 |

### 5.5 画像素材の扱い
- 画像素材の新規生成は対象外とする。将来的に羊皮紙テクスチャや装飾画像を導入する場合は、コントラストを損なわない透過度・解像度仕様を別途定義してレビューする。

## 6. 変更履歴
| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-11-29 | TMGR-40 | 初版作成（モジュール構成・ドメイン・バリデーション・画面遷移） |
| 2026-11-30 | TMGR-79 | 古書調共通テーマ（`AntiqueBookTheme`）の配色・文字・余白・入力欄/ボタン/エラー状態仕様を追加 |
