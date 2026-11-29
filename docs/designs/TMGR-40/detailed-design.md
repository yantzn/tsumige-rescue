# TMGR-40 詳細設計書: ゲーム手動登録機能

## 1. モジュール・ディレクトリ構成
Flutterアプリ（`app/`）のFeature-first構造に従い、`features/game_library` 配下に配置する。
<!-- trace: FR-G01: detailed-design -->

```
app/lib/
├── main.dart
└── features/
    └── game_library/
        ├── domain/
        │   ├── game.dart               # ゲームEntityおよびPlayStatus Enum
        │   └── game_repository.dart    # GameRepositoryインターフェース
        ├── data/
        │   ├── sqlite_game_repository.dart # SQLiteによるリポジトリ実装
        │   └── local_game_database.dart    # SQLiteヘルパー/DB管理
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
