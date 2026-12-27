import 'package:app/features/adventure_album/domain/game_album_summary.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GameAlbumSummary Domain Tests (FR-A01)', () {
    final baseGame = Game.create(
      id: 'game-1',
      title: '遺跡のエコーズ',
      platform: 'Nintendo Switch',
      playStatus: PlayStatus.playing,
      createdAt: DateTime(2026, 12, 1, 10, 0),
    );

    test('UT-A01: 0件・記録あり・日付正規化・代表写真・負件数拒否を検証する', () {
      // 記録0件
      final emptySummary = GameAlbumSummary(game: baseGame, entryCount: 0);
      expect(emptySummary.hasEntries, isFalse);
      expect(emptySummary.hasCoverMedia, isFalse);
      expect(emptySummary.latestPlayedOn, isNull);
      expect(emptySummary.formattedLatestPlayedOn, 'まだ記録なし');

      // 記録あり（時刻付き日付が切り落とされ YYYY/MM/DD 表示になること）
      final cover = MediaAsset.create(
        id: 'media-1',
        entryId: 'entry-1',
        originalPath: 'media/original/media-1.png',
        mimeType: 'image/png',
        fileSizeBytes: 128,
        sortOrder: 0,
        now: DateTime(2026, 12, 10, 12, 0),
      );
      final populated = GameAlbumSummary(
        game: baseGame,
        entryCount: 3,
        latestPlayedOn: DateTime(2026, 12, 15, 23, 45, 30),
        coverMediaAsset: cover,
      );
      expect(populated.hasEntries, isTrue);
      expect(populated.hasCoverMedia, isTrue);
      expect(populated.latestPlayedOn, DateTime(2026, 12, 15));
      expect(populated.formattedLatestPlayedOn, '2026/12/15');

      // 等価性
      final samePopulated = GameAlbumSummary(
        game: baseGame,
        entryCount: 3,
        latestPlayedOn: DateTime(2026, 12, 15, 8, 0),
        coverMediaAsset: cover,
      );
      expect(populated, equals(samePopulated));
      expect(populated.hashCode, equals(samePopulated.hashCode));

      // 境界異常: entryCount < 0 は ArgumentError
      expect(
        () => GameAlbumSummary(game: baseGame, entryCount: -1),
        throwsArgumentError,
      );
    });
  });
}
