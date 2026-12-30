import '../../adventure_record/domain/adventure_entry.dart';
import '../../adventure_record/domain/media_asset.dart';

/// SC-07 冒険記録カードの表示レイアウトモード（FR-A03）。
/// 写真・感想・次回メモの有無組み合わせ（全 8 パターン）を破綻なく表示するための 5 区分。
enum AlbumEntryLayoutMode {
  /// 写真あり・感想あり（主軸の一体表示。次回メモの有無は独立）
  photoAndComment,

  /// 写真あり・感想なし（文章なしレイアウト。次回メモの有無は独立）
  photoOnly,

  /// 写真なし・感想あり（写真なしレイアウト。次回メモの有無は独立）
  commentOnly,

  /// 写真なし・感想なし・次回メモあり
  nextMemoOnly,

  /// 写真なし・感想なし・次回メモなし（日付のみレイアウト）
  dateOnly,
}

/// 1 件の [AdventureEntry] から SC-07 一体表示に必要な構成を決定的に導出する純粋 Dart モデル（FR-A03）。
/// Flutter・sqflite・dart:io に依存せず、未入力項目の捏造や元データの改変を行わない。
class AlbumEntryPresentation {
  const AlbumEntryPresentation._({
    required this.entry,
    required this.layoutMode,
    required this.orderedMediaAssets,
    required this.displayComment,
    required this.displayNextTimeMemo,
  });

  /// 元の冒険記録から一体表示モデルを生成する（入力リストは非破壊で順序保証コピー）
  factory AlbumEntryPresentation.fromEntry(AdventureEntry entry) {
    final sortedMedia = List<MediaAsset>.of(entry.mediaAssets)
      ..sort((a, b) {
        final orderCmp = a.sortOrder.compareTo(b.sortOrder);
        if (orderCmp != 0) {
          return orderCmp;
        }
        return a.id.compareTo(b.id);
      });

    final orderedMedia = List<MediaAsset>.unmodifiable(sortedMedia);
    final comment = entry.hasComment ? entry.comment : null;
    final nextMemo = entry.hasNextTimeMemo ? entry.nextTimeMemo : null;

    final AlbumEntryLayoutMode mode;
    if (orderedMedia.isNotEmpty && comment != null) {
      mode = AlbumEntryLayoutMode.photoAndComment;
    } else if (orderedMedia.isNotEmpty) {
      mode = AlbumEntryLayoutMode.photoOnly;
    } else if (comment != null) {
      mode = AlbumEntryLayoutMode.commentOnly;
    } else if (nextMemo != null) {
      mode = AlbumEntryLayoutMode.nextMemoOnly;
    } else {
      mode = AlbumEntryLayoutMode.dateOnly;
    }

    return AlbumEntryPresentation._(
      entry: entry,
      layoutMode: mode,
      orderedMediaAssets: orderedMedia,
      displayComment: comment,
      displayNextTimeMemo: nextMemo,
    );
  }

  /// 元の冒険記録エンティティ
  final AdventureEntry entry;

  /// 決定済みのレイアウトモード
  final AlbumEntryLayoutMode layoutMode;

  /// `sortOrder ASC, id ASC` で整列された不変の添付画像一覧
  final List<MediaAsset> orderedMediaAssets;

  /// 表示する感想本文（未入力・空白のみは null、改行・絵文字・サロゲートペアはそのまま保持）
  final String? displayComment;

  /// 表示する次回プレイメモ（未入力・空白のみは null）
  final String? displayNextTimeMemo;

  /// 添付画像枚数
  int get photoCount => orderedMediaAssets.length;

  /// 添付画像が 1 枚以上あるか
  bool get hasMedia => orderedMediaAssets.isNotEmpty;

  /// 添付画像が複数枚あるか
  bool get hasMultiplePhotos => orderedMediaAssets.length > 1;

  /// 表示すべき感想本文があるか
  bool get hasComment => displayComment != null;

  /// 表示すべき次回プレイメモがあるか
  bool get hasNextTimeMemo => displayNextTimeMemo != null;

  /// 写真・感想・次回メモのすべてが未設定の日付のみ記録か
  bool get isDateOnly => layoutMode == AlbumEntryLayoutMode.dateOnly;

  /// 表示用の冒険日文字列（YYYY/MM/DD）
  String get formattedDate => entry.formattedPlayedOn;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AlbumEntryPresentation &&
        other.entry == entry &&
        other.layoutMode == layoutMode &&
        other.displayComment == displayComment &&
        other.displayNextTimeMemo == displayNextTimeMemo &&
        _mediaEquals(other.orderedMediaAssets, orderedMediaAssets);
  }

  @override
  int get hashCode => Object.hash(
    entry,
    layoutMode,
    displayComment,
    displayNextTimeMemo,
    Object.hashAll(orderedMediaAssets),
  );

  static bool _mediaEquals(List<MediaAsset> a, List<MediaAsset> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
