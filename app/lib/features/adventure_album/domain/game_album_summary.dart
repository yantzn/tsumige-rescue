import '../../adventure_record/domain/adventure_entry.dart';
import '../../adventure_record/domain/media_asset.dart';
import '../../game_library/domain/game.dart';

/// SC-18 ゲーム別アルバム一覧の1ゲーム分集計エンティティ（FR-A01）
class GameAlbumSummary {
  GameAlbumSummary({
    required this.game,
    required this.entryCount,
    DateTime? latestPlayedOn,
    this.coverMediaAsset,
  }) : latestPlayedOn = latestPlayedOn == null
           ? null
           : AdventureEntry.normalizeDate(latestPlayedOn) {
    if (entryCount < 0) {
      throw ArgumentError('冒険記録件数は0以上である必要があります: $entryCount');
    }
  }

  final Game game;
  final int entryCount;
  final DateTime? latestPlayedOn;
  final MediaAsset? coverMediaAsset;

  /// 冒険記録が1件以上登録されているか
  bool get hasEntries => entryCount > 0;

  /// 代表写真が設定されているか
  bool get hasCoverMedia => coverMediaAsset != null;

  /// 表示用の最終冒険日（未記録時は「まだ記録なし」）
  String get formattedLatestPlayedOn {
    final date = latestPlayedOn;
    if (date == null) {
      return 'まだ記録なし';
    }
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y/$m/$d';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GameAlbumSummary &&
        other.game == game &&
        other.entryCount == entryCount &&
        other.latestPlayedOn == latestPlayedOn &&
        other.coverMediaAsset == coverMediaAsset;
  }

  @override
  int get hashCode =>
      Object.hash(game, entryCount, latestPlayedOn, coverMediaAsset);
}
