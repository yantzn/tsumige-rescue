import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/adventure_album/domain/album_entry_presentation.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';

MediaAsset _asset(String id, String entryId, int sortOrder) {
  return MediaAsset.create(
    id: id,
    entryId: entryId,
    originalPath: 'media/original/$id.png',
    mimeType: 'image/png',
    fileSizeBytes: 128,
    sortOrder: sortOrder,
    now: DateTime.utc(2026, 11, 22, 10, 0),
  );
}

AdventureEntry _rawEntry({
  required String id,
  String? comment,
  String? nextTimeMemo,
  List<MediaAsset> mediaAssets = const [],
}) {
  return AdventureEntry(
    id: id,
    gameId: 'game-a',
    playedOn: DateTime(2026, 11, 22),
    comment: comment,
    nextTimeMemo: nextTimeMemo,
    mediaAssets: mediaAssets,
    createdAt: DateTime.utc(2026, 11, 22, 10, 0),
    updatedAt: DateTime.utc(2026, 11, 22, 10, 0),
  );
}

void main() {
  group('AlbumEntryPresentation (FR-A03 / UT-A09)', () {
    test('全8組み合わせの(写真・感想・次回メモ)を期待する5レイアウトモードへ決定分類する', () {
      // 1. 写真あり・感想あり・次回メモあり -> photoAndComment
      final p1 = AlbumEntryPresentation.fromEntry(
        _rawEntry(
          id: 'e1',
          comment: '1行目\n2行目 🗺️ 𠮟',
          nextTimeMemo: '次は東の塔へ',
          mediaAssets: [_asset('m1', 'e1', 0)],
        ),
      );
      expect(p1.layoutMode, AlbumEntryLayoutMode.photoAndComment);
      expect(p1.hasMedia, isTrue);
      expect(p1.hasMultiplePhotos, isFalse);
      expect(p1.photoCount, 1);
      expect(p1.hasComment, isTrue);
      expect(p1.displayComment, '1行目\n2行目 🗺️ 𠮟');
      expect(p1.hasNextTimeMemo, isTrue);
      expect(p1.displayNextTimeMemo, '次は東の塔へ');
      expect(p1.isDateOnly, isFalse);
      expect(p1.formattedDate, '2026/11/22');

      // 2. 写真あり・感想あり・次回メモなし -> photoAndComment
      final p2 = AlbumEntryPresentation.fromEntry(
        _rawEntry(id: 'e2', comment: '良', mediaAssets: [_asset('m2', 'e2', 0)]),
      );
      expect(p2.layoutMode, AlbumEntryLayoutMode.photoAndComment);
      expect(p2.displayComment, '良');
      expect(p2.hasNextTimeMemo, isFalse);
      expect(p2.displayNextTimeMemo, isNull);
      expect(p2.isDateOnly, isFalse);

      // 3. 写真あり・感想なし・次回メモあり -> photoOnly
      final p3 = AlbumEntryPresentation.fromEntry(
        _rawEntry(
          id: 'e3',
          nextTimeMemo: '装備を整える',
          mediaAssets: [_asset('m3', 'e3', 0)],
        ),
      );
      expect(p3.layoutMode, AlbumEntryLayoutMode.photoOnly);
      expect(p3.hasMedia, isTrue);
      expect(p3.hasComment, isFalse);
      expect(p3.displayComment, isNull);
      expect(p3.hasNextTimeMemo, isTrue);
      expect(p3.displayNextTimeMemo, '装備を整える');
      expect(p3.isDateOnly, isFalse);

      // 4. 写真あり・感想なし・次回メモなし -> photoOnly
      final p4 = AlbumEntryPresentation.fromEntry(
        _rawEntry(id: 'e4', mediaAssets: [_asset('m4', 'e4', 0)]),
      );
      expect(p4.layoutMode, AlbumEntryLayoutMode.photoOnly);
      expect(p4.hasMedia, isTrue);
      expect(p4.hasComment, isFalse);
      expect(p4.hasNextTimeMemo, isFalse);
      expect(p4.isDateOnly, isFalse);

      // 5. 写真なし・感想あり・次回メモあり -> commentOnly
      final p5 = AlbumEntryPresentation.fromEntry(
        _rawEntry(id: 'e5', comment: 'ボス撃破！', nextTimeMemo: '街に戻る'),
      );
      expect(p5.layoutMode, AlbumEntryLayoutMode.commentOnly);
      expect(p5.hasMedia, isFalse);
      expect(p5.photoCount, 0);
      expect(p5.hasComment, isTrue);
      expect(p5.displayComment, 'ボス撃破！');
      expect(p5.hasNextTimeMemo, isTrue);
      expect(p5.isDateOnly, isFalse);

      // 6. 写真なし・感想あり・次回メモなし -> commentOnly
      final p6 = AlbumEntryPresentation.fromEntry(
        _rawEntry(id: 'e6', comment: '良'),
      );
      expect(p6.layoutMode, AlbumEntryLayoutMode.commentOnly);
      expect(p6.hasMedia, isFalse);
      expect(p6.hasComment, isTrue);
      expect(p6.displayComment, '良');
      expect(p6.hasNextTimeMemo, isFalse);
      expect(p6.isDateOnly, isFalse);

      // 7. 写真なし・感想なし・次回メモあり -> nextMemoOnly
      final p7 = AlbumEntryPresentation.fromEntry(
        _rawEntry(id: 'e7', nextTimeMemo: '鍵を3個集める'),
      );
      expect(p7.layoutMode, AlbumEntryLayoutMode.nextMemoOnly);
      expect(p7.hasMedia, isFalse);
      expect(p7.hasComment, isFalse);
      expect(p7.hasNextTimeMemo, isTrue);
      expect(p7.displayNextTimeMemo, '鍵を3個集める');
      expect(p7.isDateOnly, isFalse);

      // 8. 写真なし・感想なし・次回メモなし -> dateOnly
      final p8 = AlbumEntryPresentation.fromEntry(_rawEntry(id: 'e8'));
      expect(p8.layoutMode, AlbumEntryLayoutMode.dateOnly);
      expect(p8.hasMedia, isFalse);
      expect(p8.hasComment, isFalse);
      expect(p8.hasNextTimeMemo, isFalse);
      expect(p8.isDateOnly, isTrue);
    });

    test('空白・改行のみの感想と次回メモはnull扱いとし、未保存文章を捏造しない', () {
      final entry = _rawEntry(
        id: 'e-blank',
        comment: '   \n\t  ',
        nextTimeMemo: '\n   \r\n',
      );
      final presentation = AlbumEntryPresentation.fromEntry(entry);

      expect(presentation.layoutMode, AlbumEntryLayoutMode.dateOnly);
      expect(presentation.hasComment, isFalse);
      expect(presentation.displayComment, isNull);
      expect(presentation.hasNextTimeMemo, isFalse);
      expect(presentation.displayNextTimeMemo, isNull);
      expect(presentation.isDateOnly, isTrue);
    });

    test('未整列の複数画像をsortOrder ASC・id ASCで非破壊ソートし不変リストとして返す', () {
      final rawAssets = [
        _asset('m-c', 'e-multi', 2),
        _asset('m-b', 'e-multi', 1),
        _asset('m-a', 'e-multi', 1),
        _asset('m-0', 'e-multi', 0),
      ];
      final entry = _rawEntry(
        id: 'e-multi',
        comment: '複数枚テスト',
        mediaAssets: rawAssets,
      );

      final presentation = AlbumEntryPresentation.fromEntry(entry);

      expect(presentation.hasMedia, isTrue);
      expect(presentation.hasMultiplePhotos, isTrue);
      expect(presentation.photoCount, 4);
      expect(presentation.orderedMediaAssets.map((a) => a.id).toList(), [
        'm-0',
        'm-a',
        'm-b',
        'm-c',
      ]);
      // 元の入力順序は変更されていないこと
      expect(entry.mediaAssets.map((a) => a.id).toList(), [
        'm-c',
        'm-b',
        'm-a',
        'm-0',
      ]);
      // 不変リストであること
      expect(
        () => presentation.orderedMediaAssets.add(_asset('m-x', 'e-multi', 9)),
        throwsUnsupportedError,
      );
    });

    test('値等価性(== / hashCode)が正しく成立する', () {
      final entryA = _rawEntry(
        id: 'e-eq',
        comment: '同じ内容\n𠮟',
        nextTimeMemo: '次回メモ',
        mediaAssets: [_asset('m2', 'e-eq', 1), _asset('m1', 'e-eq', 0)],
      );
      final entryB = _rawEntry(
        id: 'e-eq',
        comment: '同じ内容\n𠮟',
        nextTimeMemo: '次回メモ',
        mediaAssets: [_asset('m2', 'e-eq', 1), _asset('m1', 'e-eq', 0)],
      );
      final entryDifferent = _rawEntry(
        id: 'e-eq',
        comment: '別の内容',
        nextTimeMemo: '次回メモ',
        mediaAssets: [_asset('m2', 'e-eq', 1), _asset('m1', 'e-eq', 0)],
      );

      final pA = AlbumEntryPresentation.fromEntry(entryA);
      final pB = AlbumEntryPresentation.fromEntry(entryB);
      final pDiff = AlbumEntryPresentation.fromEntry(entryDifferent);

      expect(pA, equals(pB));
      expect(pA.hashCode, equals(pB.hashCode));
      expect(pA, isNot(equals(pDiff)));
    });
  });
}
