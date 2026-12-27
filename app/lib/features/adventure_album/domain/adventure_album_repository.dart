import '../../adventure_record/domain/adventure_entry.dart';
import '../../game_library/domain/game.dart';
import 'game_album_summary.dart';

/// ゲーム別冒険アルバム（SC-07・SC-18）向けの読み取り専用リポジトリ抽象インターフェース
abstract class AdventureAlbumRepository {
  /// SC-18 用: 登録済み全ゲームのアルバム集計一覧（件数・最終記録日・代表写真）を取得する。
  /// 記録が0件のゲームも含めて返す。
  Future<List<GameAlbumSummary>> getGameAlbumSummaries();

  /// SC-07 用: 指定IDのゲーム基本情報を取得する。削除済み／未存在の場合は null を返す。
  Future<Game?> getGameById(String gameId);

  /// SC-07 用: 指定ゲームに紐付く冒険記録一覧のみを時系列降順で取得する（別ゲーム非混入）。
  Future<List<AdventureEntry>> getAlbumEntriesByGameId(String gameId);
}
