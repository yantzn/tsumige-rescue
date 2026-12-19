import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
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

    test('UT-M15: FR-M03 感想・出来事の改行コード統一、連続空行・インデント・絵文字保持、空白のみ正規化', () {
      // CRLF / CR 混在・連続空行・インデント・絵文字・長文の保持
      const rawComment = '1行目: ボス戦に勝利！🎉\r\n\r\n  - 宝箱を2つ発見\r4行目: 次は北の塔へ';
      const expectedComment = '1行目: ボス戦に勝利！🎉\n\n  - 宝箱を2つ発見\n4行目: 次は北の塔へ';
      final longParagraph = List.filled(40, '冒険の記憶を詳しく残すテスト文章。').join('\n');

      final multilineEntry = AdventureEntry.create(
        id: 'entry-m15-1',
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 1),
        comment: rawComment,
        nextTimeMemo: '準備A\r\n準備B\r準備C',
      );
      expect(multilineEntry.comment, expectedComment);
      expect(multilineEntry.nextTimeMemo, '準備A\n準備B\n準備C');

      final longEntry = AdventureEntry.create(
        id: 'entry-m15-2',
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 1),
        comment: longParagraph,
      );
      expect(longEntry.comment, longParagraph);

      // 空文字・半角スペース・全角スペース・タブ・改行のみは null へ正規化
      for (final blank in ['', '   ', '　　', '\t\r\n\n  ']) {
        final blankEntry = AdventureEntry.create(
          id: 'entry-m15-blank',
          gameId: 'game-1',
          playedOn: DateTime(2026, 12, 1),
          comment: blank,
        );
        expect(blankEntry.comment, isNull);
      }

      // 既存レコード復元（fromMap）は保存済み文字列を改変しない
      final legacyMap = {
        'id': 'entry-legacy',
        'game_id': 'game-1',
        'played_on': '2026-11-30',
        'comment': '既存1行目\r\n既存2行目',
        'next_time_memo': null,
        'created_at': 1796100000000,
        'updated_at': 1796100000000,
      };
      final restoredLegacy = AdventureEntry.fromMap(legacyMap);
      expect(restoredLegacy.comment, '既存1行目\r\n既存2行目');
    });

    test('UT-M16: FR-M04 日付書式・実在日（うるう年）検証と updatePlayedOn の他項目不変・ミリ秒丸め', () {
      // 有効書式・実在日（うるう年含む）
      expect(AdventureEntry.parseIsoDate('2024-02-29'), DateTime(2024, 2, 29));
      expect(AdventureEntry.parseIsoDate('2026-12-31'), DateTime(2026, 12, 31));
      // 無効書式・非実在日
      expect(
        () => AdventureEntry.parseIsoDate('2025-02-29'),
        throwsFormatException,
      );
      expect(
        () => AdventureEntry.parseIsoDate('2026-04-31'),
        throwsFormatException,
      );
      expect(
        () => AdventureEntry.parseIsoDate('2026-1-5'),
        throwsFormatException,
      );

      final createdAt = DateTime.fromMillisecondsSinceEpoch(1796100000000);
      final original = AdventureEntry.create(
        id: 'entry-m16',
        gameId: 'game-1',
        playedOn: DateTime(2026, 11, 20),
        comment: '感想1行目\n感想2行目',
        nextTimeMemo: '次回メモ',
        now: createdAt,
      );

      // マイクロ秒を含む時刻を渡してもミリ秒精度へ切り捨てられ、toMap/fromMap と完全一致する
      final updateNow = DateTime.fromMicrosecondsSinceEpoch(1796200000123456);
      final updated = original.updatePlayedOn(
        DateTime(2026, 12, 2, 23, 59, 59),
        now: updateNow,
      );

      expect(updated.id, original.id);
      expect(updated.gameId, original.gameId);
      expect(updated.playedOn, DateTime(2026, 12, 2));
      expect(updated.formattedPlayedOn, '2026/12/02');
      expect(updated.comment, original.comment);
      expect(updated.nextTimeMemo, original.nextTimeMemo);
      expect(updated.mediaAssets, original.mediaAssets);
      expect(updated.createdAt, original.createdAt);
      expect(
        updated.updatedAt,
        DateTime.fromMillisecondsSinceEpoch(updateNow.millisecondsSinceEpoch),
      );
      expect(AdventureEntry.fromMap(updated.toMap()), updated);
    });

    test('UT-M18: 次回メモの改行コード統一・空白正規化・hasNextTimeMemo判定とfromMap非改変', () {
      const multilineMemo =
          '  1行目: 北の塔の鍵を取りに行く\r\n\r\n2行目: 回復アイテム補充\r  ・ポーションx5';
      const expectedMemo = '  1行目: 北の塔の鍵を取りに行く\n\n2行目: 回復アイテム補充\n  ・ポーションx5';

      final withMemo = AdventureEntry.create(
        id: 'e-memo-1',
        gameId: 'g-1',
        playedOn: DateTime(2026, 12, 2),
        nextTimeMemo: multilineMemo,
      );
      expect(withMemo.nextTimeMemo, expectedMemo);
      expect(withMemo.hasNextTimeMemo, isTrue);

      for (final blank in [null, '', '   ', '\t\r\n  ', '\u3000\n\u3000']) {
        final withoutMemo = AdventureEntry.create(
          id: 'e-memo-blank',
          gameId: 'g-1',
          playedOn: DateTime(2026, 12, 2),
          nextTimeMemo: blank,
        );
        expect(withoutMemo.nextTimeMemo, isNull);
        expect(withoutMemo.hasNextTimeMemo, isFalse);
      }

      // DB直接読込（fromMap）で万一空白のみの文字列が来ても既存文字列を改変せず hasNextTimeMemo は false
      final rawBlankMap = {
        'id': 'e-raw-blank',
        'game_id': 'g-1',
        'played_on': '2026-12-02',
        'comment': null,
        'next_time_memo': '\u3000\n ',
        'created_at': DateTime(2026, 12, 2, 10, 0).millisecondsSinceEpoch,
        'updated_at': DateTime(2026, 12, 2, 10, 0).millisecondsSinceEpoch,
      };
      final restored = AdventureEntry.fromMap(rawBlankMap);
      expect(restored.nextTimeMemo, '\u3000\n ');
      expect(restored.hasNextTimeMemo, isFalse);
    });

    test(
      'UT-M20: copyWithUpdate の不変項目保持・任意項目更新/空欄クリアと MediaAsset.copyWith',
      () {
        final createdAt = DateTime(2026, 12, 1, 10, 0);
        final updatedAt = DateTime(2026, 12, 8, 15, 30);
        final asset1 = MediaAsset.create(
          id: 'm-1',
          entryId: 'e-edit-1',
          originalPath: 'media/original/m-1.png',
          mimeType: 'image/png',
          fileSizeBytes: 128,
          sortOrder: 0,
          now: createdAt,
        );
        final asset2 = MediaAsset.create(
          id: 'm-2',
          entryId: 'e-edit-1',
          originalPath: 'media/original/m-2.jpg',
          mimeType: 'image/jpeg',
          fileSizeBytes: 256,
          sortOrder: 1,
          now: createdAt,
        );

        final reordered = asset2.copyWith(sortOrder: 0);
        expect(reordered.id, asset2.id);
        expect(reordered.sortOrder, 0);
        expect(() => asset2.copyWith(sortOrder: -1), throwsArgumentError);

        final original = AdventureEntry.create(
          id: 'e-edit-1',
          gameId: 'g-1',
          playedOn: DateTime(2026, 12, 1),
          comment: '元の感想',
          nextTimeMemo: '元の次回メモ',
          mediaAssets: [asset1, asset2],
          now: createdAt,
        );

        final edited = original.copyWithUpdate(
          playedOn: DateTime(2026, 12, 5, 22, 15),
          comment: '更新後の感想\r\n2行目',
          nextTimeMemo: '   \n\u3000',
          mediaAssets: [reordered],
          now: updatedAt,
        );

        expect(edited.id, original.id);
        expect(edited.gameId, original.gameId);
        expect(edited.createdAt, original.createdAt);
        expect(edited.playedOn, DateTime(2026, 12, 5));
        expect(edited.comment, '更新後の感想\n2行目');
        expect(edited.nextTimeMemo, isNull);
        expect(edited.hasNextTimeMemo, isFalse);
        expect(edited.mediaAssets, [reordered]);
        expect(
          edited.updatedAt,
          DateTime.fromMillisecondsSinceEpoch(updatedAt.millisecondsSinceEpoch),
        );
      },
    );

    test(
      'UT-M20: copyWithUpdate の不変項目保持・任意項目更新/空欄クリアと MediaAsset.copyWith',
      () {
        final createdAt = DateTime(2026, 12, 1, 10, 0);
        final updatedAt = DateTime(2026, 12, 8, 15, 30);
        final asset1 = MediaAsset.create(
          id: 'm-1',
          entryId: 'e-edit-1',
          originalPath: 'media/original/m-1.png',
          mimeType: 'image/png',
          fileSizeBytes: 128,
          sortOrder: 0,
          now: createdAt,
        );
        final asset2 = MediaAsset.create(
          id: 'm-2',
          entryId: 'e-edit-1',
          originalPath: 'media/original/m-2.jpg',
          mimeType: 'image/jpeg',
          fileSizeBytes: 256,
          sortOrder: 1,
          now: createdAt,
        );

        final reordered = asset2.copyWith(sortOrder: 0);
        expect(reordered.id, asset2.id);
        expect(reordered.sortOrder, 0);
        expect(() => asset2.copyWith(sortOrder: -1), throwsArgumentError);

        final original = AdventureEntry.create(
          id: 'e-edit-1',
          gameId: 'g-1',
          playedOn: DateTime(2026, 12, 1),
          comment: '元の感想',
          nextTimeMemo: '元の次回メモ',
          mediaAssets: [asset1, asset2],
          now: createdAt,
        );

        final edited = original.copyWithUpdate(
          playedOn: DateTime(2026, 12, 5, 22, 15),
          comment: '更新後の感想\r\n2行目',
          nextTimeMemo: '   \n\u3000',
          mediaAssets: [reordered],
          now: updatedAt,
        );

        expect(edited.id, original.id);
        expect(edited.gameId, original.gameId);
        expect(edited.createdAt, original.createdAt);
        expect(edited.playedOn, DateTime(2026, 12, 5));
        expect(edited.comment, '更新後の感想\n2行目');
        expect(edited.nextTimeMemo, isNull);
        expect(edited.hasNextTimeMemo, isFalse);
        expect(edited.mediaAssets, [reordered]);
        expect(
          edited.updatedAt,
          DateTime.fromMillisecondsSinceEpoch(updatedAt.millisecondsSinceEpoch),
        );
      },
    );

    test('UT-M23: FR-M07 任意項目有無・日付のみ判定（全8パターン）・空白正規化・fromMap防御・必須項目拒否維持', () {
      final createdAt = DateTime(2026, 12, 19, 9, 0);
      final asset = MediaAsset.create(
        id: 'm-m23-1',
        entryId: 'e-m23',
        originalPath: 'media/original/m-m23-1.png',
        mimeType: 'image/png',
        fileSizeBytes: 64,
        sortOrder: 0,
        now: createdAt,
      );

      // 全8パターン（写真・感想・次回メモの有無組み合わせ）を検証
      for (final withMedia in [false, true]) {
        for (final withComment in [false, true]) {
          for (final withMemo in [false, true]) {
            final entry = AdventureEntry.create(
              id: 'e-m23',
              gameId: 'g-m23',
              playedOn: DateTime(2026, 12, 19),
              comment: withComment ? '森の遺跡を探索した' : null,
              nextTimeMemo: withMemo ? '次は西の扉を開ける' : null,
              mediaAssets: withMedia ? [asset] : const [],
              now: createdAt,
            );
            expect(entry.hasMedia, withMedia);
            expect(entry.hasComment, withComment);
            expect(entry.hasNextTimeMemo, withMemo);
            expect(entry.isDateOnly, !withMedia && !withComment && !withMemo);
          }
        }
      }

      // 空白・全角スペース・タブ・改行のみの入力は create / copyWithUpdate 双方で null 正規化・isDateOnly=true
      for (final blank in ['', '   ', '　　', '\t\r\n\n ']) {
        final created = AdventureEntry.create(
          id: 'e-m23-blank',
          gameId: 'g-m23',
          playedOn: DateTime(2026, 12, 19),
          comment: blank,
          nextTimeMemo: blank,
          now: createdAt,
        );
        expect(created.comment, isNull);
        expect(created.nextTimeMemo, isNull);
        expect(created.hasComment, isFalse);
        expect(created.hasNextTimeMemo, isFalse);
        expect(created.hasMedia, isFalse);
        expect(created.isDateOnly, isTrue);
        expect(AdventureEntry.fromMap(created.toMap()), created);
      }

      // 既存の画像・感想・次回メモ付き記録を copyWithUpdate で全クリアすると isDateOnly=true
      final full = AdventureEntry.create(
        id: 'e-m23',
        gameId: 'g-m23',
        playedOn: DateTime(2026, 12, 10),
        comment: '初回感想',
        nextTimeMemo: '初回メモ',
        mediaAssets: [asset],
        now: createdAt,
      );
      expect(full.isDateOnly, isFalse);

      final cleared = full.copyWithUpdate(
        playedOn: DateTime(2026, 12, 19),
        comment: ' \u3000\n ',
        nextTimeMemo: '',
        mediaAssets: const [],
        now: DateTime(2026, 12, 19, 12, 0),
      );
      expect(cleared.id, full.id);
      expect(cleared.gameId, full.gameId);
      expect(cleared.createdAt, full.createdAt);
      expect(cleared.comment, isNull);
      expect(cleared.nextTimeMemo, isNull);
      expect(cleared.mediaAssets, isEmpty);
      expect(cleared.hasComment, isFalse);
      expect(cleared.hasNextTimeMemo, isFalse);
      expect(cleared.hasMedia, isFalse);
      expect(cleared.isDateOnly, isTrue);

      // 万一 DB に空白のみの文字列が残っていたレコードを fromMap しても安全に未設定・isDateOnly=true と判定
      final legacyBlank = AdventureEntry.fromMap({
        'id': 'e-m23-legacy',
        'game_id': 'g-m23',
        'played_on': '2026-12-19',
        'comment': ' \u3000\r\n ',
        'next_time_memo': '\t\n',
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': createdAt.millisecondsSinceEpoch,
      });
      expect(legacyBlank.hasComment, isFalse);
      expect(legacyBlank.hasNextTimeMemo, isFalse);
      expect(legacyBlank.hasMedia, isFalse);
      expect(legacyBlank.isDateOnly, isTrue);

      // 必須項目（id・gameId）の空・空白のみは引き続き ArgumentError で拒否
      expect(
        () => AdventureEntry.create(
          id: '',
          gameId: 'g-m23',
          playedOn: DateTime(2026, 12, 19),
        ),
        throwsArgumentError,
      );
      expect(
        () => AdventureEntry.create(
          id: 'e-m23-nogame',
          gameId: ' \u3000 ',
          playedOn: DateTime(2026, 12, 19),
        ),
        throwsArgumentError,
      );
    });
  });
}
