import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AdventureEntry Domain Tests (UT-M01, UT-M02)', () {
    test('UT-M01: 必須項目検証・日付正規化・任意項目正規化（改行保持）', () {
      expect(
        () => AdventureEntry.create(
          id: '   ',
          gameId: 'game-1',
          playedOn: DateTime(2026, 12, 1),
        ),
        throwsArgumentError,
      );

      expect(
        () => AdventureEntry.create(
          id: 'entry-1',
          gameId: '   ',
          playedOn: DateTime(2026, 12, 1),
        ),
        throwsArgumentError,
      );

      final entryWithOptionalNull = AdventureEntry.create(
        id: 'entry-1',
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 1, 14, 30, 45),
        comment: '   \n  ',
        nextTimeMemo: '',
      );
      expect(entryWithOptionalNull.playedOn, DateTime(2026, 12, 1));
      expect(entryWithOptionalNull.formattedPlayedOn, '2026/12/01');
      expect(entryWithOptionalNull.comment, isNull);
      expect(entryWithOptionalNull.nextTimeMemo, isNull);

      const multilineComment = '森の奥で古い石橋を見つけた。\n光が差し込んで綺麗だった。';
      const multilineMemo = '次は北の塔へ向かう\n回復アイテムを補充する';
      final entryWithMultiline = AdventureEntry.create(
        id: 'entry-2',
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 1, 22, 10),
        comment: multilineComment,
        nextTimeMemo: multilineMemo,
      );
      expect(entryWithMultiline.comment, multilineComment);
      expect(entryWithMultiline.nextTimeMemo, multilineMemo);
    });

    test('UT-M02: toMap / fromMap 往復変換で全項目が一致する', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1796100000000);
      final original = AdventureEntry.create(
        id: 'entry-100',
        gameId: 'game-50',
        playedOn: DateTime(2026, 11, 23, 9, 15),
        comment: '1行目\n2行目',
        nextTimeMemo: '次回メモ1\n次回メモ2',
        now: now,
      );

      final map = original.toMap();
      expect(map['played_on'], '2026-11-23');
      final restored = AdventureEntry.fromMap(map);
      expect(restored, original);
    });

    test('不正な日付文字列のパースは FormatException になる', () {
      expect(
        () => AdventureEntry.parseIsoDate('2026/12/01'),
        throwsFormatException,
      );
      expect(
        () => AdventureEntry.parseIsoDate('2026-02-30'),
        throwsFormatException,
      );
    });
  });
}
