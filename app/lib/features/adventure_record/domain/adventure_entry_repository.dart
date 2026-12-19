import 'adventure_entry.dart';

/// 冒険記録の永続化抽象インターフェース
abstract class AdventureEntryRepository {
  /// 指定ゲームに紐付く冒険記録を冒険日降順・作成日時降順で取得する
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId);

  /// 基本再開カード参照用: 指定ゲームで有効な次回プレイメモを持つ直近の冒険記録を取得する。
  /// 未登録（記録0件または全記録でメモ未入力）の場合は null を返し、架空の予定を補完しない。
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId);

  /// 対象ゲームに紐付く冒険記録を新規保存する
  Future<void> saveEntry(AdventureEntry entry);

  /// 既存の冒険記録（日付・感想・次回メモ・添付画像参照・更新日時）を更新する
  Future<void> updateEntry(AdventureEntry entry);

  /// 指定した冒険記録の冒険日と更新日時のみを安全に部分更新する
  Future<void> updateEntryDate({
    required String entryId,
    required DateTime playedOn,
    required DateTime updatedAt,
  });

  /// 指定した単一の冒険記録と紐付く画像参照・管理コピー画像を削除する
  Future<void> deleteEntry({required String gameId, required String entryId});

  /// 指定ゲームに紐付く冒険記録の件数を取得する
  Future<int> countEntriesByGameId(String gameId);

  /// 指定ゲームに紐付く冒険記録を削除する
  Future<void> deleteEntriesByGameId(String gameId);
}
