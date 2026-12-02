import 'adventure_entry.dart';

/// 冒険記録の永続化抽象インターフェース
abstract class AdventureEntryRepository {
  /// 指定ゲームに紐付く冒険記録を冒険日降順・作成日時降順で取得する
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId);

  /// 対象ゲームに紐付く冒険記録を新規保存する
  Future<void> saveEntry(AdventureEntry entry);

  /// 指定した冒険記録の冒険日と更新日時のみを安全に部分更新する
  Future<void> updateEntryDate({
    required String entryId,
    required DateTime playedOn,
    required DateTime updatedAt,
  });

  /// 指定ゲームに紐付く冒険記録の件数を取得する
  Future<int> countEntriesByGameId(String gameId);

  /// 指定ゲームに紐付く冒険記録を削除する
  Future<void> deleteEntriesByGameId(String gameId);
}
