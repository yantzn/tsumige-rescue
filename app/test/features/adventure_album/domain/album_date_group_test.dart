import 'package:app/features/adventure_album/domain/album_date_group.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AlbumDateGroup & AlbumTimelineOrder Unit Tests (FR-A02)', () {
    test(
      'UT-A07: 空リスト・バリデーション・暦日グルーピング・同日複数記録無欠落・同一時刻タイブレーク・境界日付・入力不変性を検証する',
      () {
        // 1. 空リストは空を返す
        expect(AlbumDateGroup.groupByDate(const []), isEmpty);
        expect(
          AlbumDateGroup.groupByDate(
            const [],
            order: AlbumTimelineOrder.oldestFirst,
          ),
          isEmpty,
        );

        // 2. ラベル定義
        expect(AlbumTimelineOrder.newestFirst.label, '新しい順');
        expect(AlbumTimelineOrder.oldestFirst.label, '古い順');

        // 3. コンストラクタバリデーション（空リスト・異日付混入を ArgumentError で拒否）
        expect(
          () => AlbumDateGroup(
            playedOn: DateTime(2026, 11, 22),
            entries: const [],
          ),
          throwsArgumentError,
        );
        final day22Entry = AdventureEntry.create(
          id: 'e-day22',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 22, 18, 30),
          comment: '22日の記録',
          now: DateTime(2026, 11, 22, 18, 30),
        );
        final day21Entry = AdventureEntry.create(
          id: 'e-day21',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 21, 9, 0),
          comment: '21日の記録',
          now: DateTime(2026, 11, 21, 9, 0),
        );
        expect(
          () => AlbumDateGroup(
            playedOn: DateTime(2026, 11, 22),
            entries: [day22Entry, day21Entry],
          ),
          throwsArgumentError,
        );

        // 4. 複数日付（うるう日・年跨ぎ含む）＋同日複数記録（異なる時刻・同一時刻タイブレーク・写真/感想/日付のみ混在）
        final media = MediaAsset.create(
          id: 'm-1',
          entryId: 'e-same-c',
          originalPath: 'media/original/m-1.png',
          mimeType: 'image/png',
          fileSizeBytes: 120,
          sortOrder: 0,
        );
        final sameTimestamp = DateTime.utc(2026, 11, 22, 10, 0, 0);
        final leapDayEntry = AdventureEntry.create(
          id: 'e-leap',
          gameId: 'g1',
          playedOn: DateTime(2024, 2, 29, 23, 59),
          comment: 'うるう日の冒険',
          now: DateTime.utc(2024, 2, 29, 12, 0),
        );
        final yearEndEntry = AdventureEntry.create(
          id: 'e-yearend',
          gameId: 'g1',
          playedOn: DateTime(2025, 12, 31, 22, 15),
          comment: '大晦日の冒険',
          now: DateTime.utc(2025, 12, 31, 13, 0),
        );
        final newYearEntry = AdventureEntry.create(
          id: 'e-newyear',
          gameId: 'g1',
          playedOn: DateTime(2026, 1, 1, 0, 5),
          comment: '元日の冒険',
          now: DateTime.utc(2026, 1, 1, 0, 5),
        );
        // 同一日付 2026/11/22 に3件（e-same-a と e-same-b は同一作成時刻で id タイブレーク、e-same-c はより新しい時刻＋写真付き）
        final sameDayB = AdventureEntry.create(
          id: 'e-same-b',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 22, 1, 0),
          // 日付のみ記録
          now: sameTimestamp,
        );
        final sameDayA = AdventureEntry.create(
          id: 'e-same-a',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 22, 12, 0),
          comment: '同日・同一時刻A',
          nextTimeMemo: '次は西の遺跡へ',
          now: sameTimestamp,
        );
        final sameDayC = AdventureEntry.create(
          id: 'e-same-c',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 22, 23, 45),
          comment: '同日・最新の記録C',
          mediaAssets: [media],
          now: DateTime.utc(2026, 11, 22, 15, 30, 0),
        );

        // シャッフル済み入力（元リストは破壊変更されないこと）
        final input = <AdventureEntry>[
          yearEndEntry,
          sameDayB,
          leapDayEntry,
          sameDayC,
          newYearEntry,
          sameDayA,
        ];
        final originalOrderIds = input.map((e) => e.id).toList();

        // 5. 既定 newestFirst（日付降順・同日内 createdAt(UTC) DESC, id ASC）
        final newestGroups = AlbumDateGroup.groupByDate(input);
        expect(input.map((e) => e.id).toList(), originalOrderIds);
        expect(newestGroups.map((g) => g.dateKey).toList(), [
          '2026-11-22',
          '2026-01-01',
          '2025-12-31',
          '2024-02-29',
        ]);
        expect(newestGroups.map((g) => g.formattedDate).toList(), [
          '2026/11/22',
          '2026/01/01',
          '2025/12/31',
          '2024/02/29',
        ]);

        final topGroup = newestGroups.first;
        expect(topGroup.entryCount, 3);
        expect(topGroup.hasMultipleEntries, isTrue);
        expect(topGroup.entries.map((e) => e.id).toList(), [
          'e-same-c', // 最新作成時刻
          'e-same-a', // 同一時刻タイブレーク: id ASC
          'e-same-b',
        ]);
        expect(newestGroups[1].hasMultipleEntries, isFalse);
        expect(newestGroups[1].entryCount, 1);

        // 無欠落不変条件
        final newestTotal = newestGroups.fold<int>(
          0,
          (sum, g) => sum + g.entryCount,
        );
        expect(newestTotal, input.length);

        // 6. oldestFirst（日付昇順・同日内 createdAt(UTC) ASC, id ASC）
        final oldestGroups = AlbumDateGroup.groupByDate(
          input,
          order: AlbumTimelineOrder.oldestFirst,
        );
        expect(oldestGroups.map((g) => g.dateKey).toList(), [
          '2024-02-29',
          '2025-12-31',
          '2026-01-01',
          '2026-11-22',
        ]);
        final lastGroup = oldestGroups.last;
        expect(lastGroup.entryCount, 3);
        expect(lastGroup.entries.map((e) => e.id).toList(), [
          'e-same-a', // 同一時刻タイブレーク: id ASC
          'e-same-b',
          'e-same-c', // 最新作成時刻が末尾
        ]);
        final oldestTotal = oldestGroups.fold<int>(
          0,
          (sum, g) => sum + g.entryCount,
        );
        expect(oldestTotal, input.length);

        // 7. 値の等価性と不変リスト防御
        final newestGroupsAgain = AlbumDateGroup.groupByDate(input);
        expect(newestGroupsAgain.first, equals(newestGroups.first));
        expect(newestGroupsAgain.first.hashCode, newestGroups.first.hashCode);
        expect(
          () => newestGroups.first.entries.add(leapDayEntry),
          throwsUnsupportedError,
        );
      },
    );
  });
}
