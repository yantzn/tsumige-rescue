import 'game.dart';

/// ゲームリポジトリのインターフェース
abstract class GameRepository {
  /// 全ゲームを取得（作成日時の降順）
  Future<List<Game>> getGames();

  /// IDでゲームを1件取得
  Future<Game?> getGameById(String id);

  /// ゲームを保存（新規作成）
  Future<void> saveGame(Game game);

  /// 既存ゲームを更新
  Future<void> updateGame(Game game);

  /// 指定IDのゲームを削除
  Future<void> deleteGame(String id);
}
