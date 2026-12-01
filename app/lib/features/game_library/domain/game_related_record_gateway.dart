/// ゲームに紐付く関連記録（冒険記録・画像等）の参照・段階的削除の抽象境界
abstract class GameRelatedRecordGateway {
  /// 対象ゲームに紐付く関連記録の件数を取得する
  Future<int> countRelatedRecords(String gameId);

  /// 対象ゲームに紐付く関連記録を段階的に削除する（ON DELETE CASCADE 不使用）
  Future<void> deleteRelatedRecords(String gameId);
}

/// 関連記録テーブル未実装段階の既定実装（件数0・削除無処理）
class NoopGameRelatedRecordGateway implements GameRelatedRecordGateway {
  const NoopGameRelatedRecordGateway();

  @override
  Future<int> countRelatedRecords(String gameId) async => 0;

  @override
  Future<void> deleteRelatedRecords(String gameId) async {}
}
