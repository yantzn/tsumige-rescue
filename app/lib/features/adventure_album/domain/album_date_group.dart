import '../../adventure_record/domain/adventure_entry.dart';

/// SC-07 冒険アルバムの時系列表示順（FR-A02）
enum AlbumTimelineOrder {
  /// 新しい日付・新しい作成日時から表示（既定）
  newestFirst('新しい順'),

  /// 古い日付・古い作成日時から表示
  oldestFirst('古い順');

  const AlbumTimelineOrder(this.label);

  /// 画面表示用の日本語ラベル
  final String label;
}

/// 同一ゲームの冒険記録を暦日（playedOn の年月日）単位でまとめたドメインモデル（FR-A02）。
/// Flutter・SQLite・dart:io に依存しない純粋 Dart エンティティとして無欠落グルーピングと
/// 決定的安定ソートを保証する。
class AlbumDateGroup {
  AlbumDateGroup({
    required DateTime playedOn,
    required List<AdventureEntry> entries,
  }) : playedOn = AdventureEntry.normalizeDate(playedOn),
       entries = List<AdventureEntry>.unmodifiable(
         List<AdventureEntry>.of(entries),
       ) {
    if (this.entries.isEmpty) {
      throw ArgumentError('日付グループの冒険記録は1件以上である必要があります');
    }
    for (final entry in this.entries) {
      if (AdventureEntry.normalizeDate(entry.playedOn) != this.playedOn) {
        throw ArgumentError(
          '日付グループに異なる日付の冒険記録を含めることはできません: '
          'expected=${AdventureEntry.formatIsoDate(this.playedOn)}, '
          'actual=${AdventureEntry.formatIsoDate(entry.playedOn)}',
        );
      }
    }
  }

  /// 暦日に正規化された冒険日
  final DateTime playedOn;

  /// 当日に属する冒険記録（1件以上・不変リスト）
  final List<AdventureEntry> entries;

  /// 当日の冒険記録件数
  int get entryCount => entries.length;

  /// 同日に複数件の冒険記録が存在するか
  bool get hasMultipleEntries => entries.length > 1;

  /// ISO-8601 日付キー（YYYY-MM-DD）。Widget Key 等の安定識別子に使用する
  String get dateKey => AdventureEntry.formatIsoDate(playedOn);

  /// 表示用の日付見出し文字列（YYYY/MM/DD）
  String get formattedDate {
    final y = playedOn.year.toString().padLeft(4, '0');
    final m = playedOn.month.toString().padLeft(2, '0');
    final d = playedOn.day.toString().padLeft(2, '0');
    return '$y/$m/$d';
  }

  /// 冒険記録一覧を暦日単位の [AlbumDateGroup] へ無欠落でグループ化し、
  /// [order] に従った決定的安定ソート順で返す。
  ///
  /// - [AlbumTimelineOrder.newestFirst]:
  ///   `playedOn DESC, createdAt(UTC) DESC, id ASC`
  /// - [AlbumTimelineOrder.oldestFirst]:
  ///   `playedOn ASC, createdAt(UTC) ASC, id ASC`
  static List<AlbumDateGroup> groupByDate(
    List<AdventureEntry> entries, {
    AlbumTimelineOrder order = AlbumTimelineOrder.newestFirst,
  }) {
    if (entries.isEmpty) {
      return const [];
    }

    final sorted = List<AdventureEntry>.of(entries)
      ..sort((a, b) {
        final dateA = AdventureEntry.normalizeDate(a.playedOn);
        final dateB = AdventureEntry.normalizeDate(b.playedOn);
        final dateCmp = order == AlbumTimelineOrder.newestFirst
            ? dateB.compareTo(dateA)
            : dateA.compareTo(dateB);
        if (dateCmp != 0) {
          return dateCmp;
        }

        final createdA = a.createdAt.toUtc();
        final createdB = b.createdAt.toUtc();
        final createdCmp = order == AlbumTimelineOrder.newestFirst
            ? createdB.compareTo(createdA)
            : createdA.compareTo(createdB);
        if (createdCmp != 0) {
          return createdCmp;
        }

        return a.id.compareTo(b.id);
      });

    final groups = <AlbumDateGroup>[];
    DateTime? currentDate;
    var bucket = <AdventureEntry>[];

    for (final entry in sorted) {
      final entryDate = AdventureEntry.normalizeDate(entry.playedOn);
      if (currentDate != null && entryDate != currentDate) {
        groups.add(AlbumDateGroup(playedOn: currentDate, entries: bucket));
        bucket = <AdventureEntry>[];
      }
      currentDate = entryDate;
      bucket.add(entry);
    }

    if (currentDate != null && bucket.isNotEmpty) {
      groups.add(AlbumDateGroup(playedOn: currentDate, entries: bucket));
    }

    return List<AlbumDateGroup>.unmodifiable(groups);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AlbumDateGroup &&
        other.playedOn == playedOn &&
        _entriesEqual(other.entries, entries);
  }

  @override
  int get hashCode => Object.hash(playedOn, Object.hashAll(entries));

  static bool _entriesEqual(List<AdventureEntry> a, List<AdventureEntry> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
