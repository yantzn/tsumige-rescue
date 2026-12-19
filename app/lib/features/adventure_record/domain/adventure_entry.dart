import 'media_asset.dart';

/// ゲームに紐付く冒険記録エンティティ（TBL-02: adventure_entries）
class AdventureEntry {
  AdventureEntry({
    required this.id,
    required this.gameId,
    required this.playedOn,
    this.comment,
    this.nextTimeMemo,
    List<MediaAsset> mediaAssets = const [],
    required this.createdAt,
    required this.updatedAt,
  }) : mediaAssets = List<MediaAsset>.unmodifiable(mediaAssets);

  final String id;
  final String gameId;
  final DateTime playedOn;
  final String? comment;
  final String? nextTimeMemo;
  final List<MediaAsset> mediaAssets;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 新規作成ファクトリ（必須項目検証・日付正規化・任意項目正規化を実施）
  factory AdventureEntry.create({
    required String id,
    required String gameId,
    required DateTime playedOn,
    String? comment,
    String? nextTimeMemo,
    List<MediaAsset> mediaAssets = const [],
    DateTime? now,
  }) {
    final trimmedId = id.trim();
    if (trimmedId.isEmpty) {
      throw ArgumentError('冒険記録IDは必須です');
    }
    final trimmedGameId = gameId.trim();
    if (trimmedGameId.isEmpty) {
      throw ArgumentError('対象ゲームIDは必須です');
    }
    final rawTimestamp = now ?? DateTime.now();
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      rawTimestamp.millisecondsSinceEpoch,
    );
    return AdventureEntry(
      id: trimmedId,
      gameId: trimmedGameId,
      playedOn: normalizeDate(playedOn),
      comment: _normalizeOptionalMultiline(comment),
      nextTimeMemo: _normalizeOptionalMultiline(nextTimeMemo),
      mediaAssets: mediaAssets,
      createdAt: timestamp,
      updatedAt: timestamp,
    );
  }

  /// 画像参照一覧を差し替えたコピーを返す
  AdventureEntry copyWith({List<MediaAsset>? mediaAssets}) {
    return AdventureEntry(
      id: id,
      gameId: gameId,
      playedOn: playedOn,
      comment: comment,
      nextTimeMemo: nextTimeMemo,
      mediaAssets: mediaAssets ?? this.mediaAssets,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// 冒険日のみを修正したコピーを返す（他の項目・添付画像・作成日時は保持し、updatedAt のみ更新）
  AdventureEntry updatePlayedOn(DateTime newPlayedOn, {DateTime? now}) {
    final rawTimestamp = now ?? DateTime.now();
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      rawTimestamp.millisecondsSinceEpoch,
    );
    return AdventureEntry(
      id: id,
      gameId: gameId,
      playedOn: normalizeDate(newPlayedOn),
      comment: comment,
      nextTimeMemo: nextTimeMemo,
      mediaAssets: mediaAssets,
      createdAt: createdAt,
      updatedAt: timestamp,
    );
  }

  /// 編集内容で更新したコピーを返す（id・gameId・createdAt は不変、任意項目は改行保持正規化・空欄クリア）
  AdventureEntry copyWithUpdate({
    required DateTime playedOn,
    String? comment,
    String? nextTimeMemo,
    required List<MediaAsset> mediaAssets,
    DateTime? now,
  }) {
    final rawTimestamp = now ?? DateTime.now();
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      rawTimestamp.millisecondsSinceEpoch,
    );
    return AdventureEntry(
      id: id,
      gameId: gameId,
      playedOn: normalizeDate(playedOn),
      comment: _normalizeOptionalMultiline(comment),
      nextTimeMemo: _normalizeOptionalMultiline(nextTimeMemo),
      mediaAssets: mediaAssets,
      createdAt: createdAt,
      updatedAt: timestamp,
    );
  }

  /// 時刻を切り落としたローカル日付へ正規化する
  static DateTime normalizeDate(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  /// ISO-8601 日付文字列（YYYY-MM-DD）へ変換する
  static String formatIsoDate(DateTime date) {
    final normalized = normalizeDate(date);
    final y = normalized.year.toString().padLeft(4, '0');
    final m = normalized.month.toString().padLeft(2, '0');
    final d = normalized.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// 表示用日付文字列（YYYY/MM/DD）へ変換する
  String get formattedPlayedOn {
    final y = playedOn.year.toString().padLeft(4, '0');
    final m = playedOn.month.toString().padLeft(2, '0');
    final d = playedOn.day.toString().padLeft(2, '0');
    return '$y/$m/$d';
  }

  /// 有効な感想・出来事が登録されているか判定する（未入力・空白のみは false）
  bool get hasComment => comment != null && comment!.trim().isNotEmpty;

  /// 有効な次回プレイメモが登録されているか判定する（未入力・空白のみは false）
  bool get hasNextTimeMemo =>
      nextTimeMemo != null && nextTimeMemo!.trim().isNotEmpty;

  /// 添付画像が1枚以上登録されているか判定する
  bool get hasMedia => mediaAssets.isNotEmpty;

  /// 画像・感想・次回メモがいずれも未設定（日付のみの記録）か判定する
  bool get isDateOnly => !hasComment && !hasNextTimeMemo && !hasMedia;

  /// ISO-8601 日付文字列（YYYY-MM-DD）からローカル日付へ復元する
  static DateTime parseIsoDate(String value) {
    final trimmed = value.trim();
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    if (match == null) {
      throw FormatException('冒険日の形式が不正です: $value');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      throw FormatException('存在しない日付です: $value');
    }
    return parsed;
  }

  /// 空白・改行のみなら null、本文があれば改行コードを \n に統一し内容と改行を保持して返す
  static String? _normalizeOptionalMultiline(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    return value.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'game_id': gameId,
      'played_on': formatIsoDate(playedOn),
      'comment': comment,
      'next_time_memo': nextTimeMemo,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory AdventureEntry.fromMap(
    Map<String, dynamic> map, {
    List<MediaAsset> mediaAssets = const [],
  }) {
    return AdventureEntry(
      id: map['id'] as String,
      gameId: map['game_id'] as String,
      playedOn: parseIsoDate(map['played_on'] as String),
      comment: map['comment'] as String?,
      nextTimeMemo: map['next_time_memo'] as String?,
      mediaAssets: mediaAssets,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AdventureEntry &&
        other.id == id &&
        other.gameId == gameId &&
        other.playedOn == playedOn &&
        other.comment == comment &&
        other.nextTimeMemo == nextTimeMemo &&
        _listEquals(other.mediaAssets, mediaAssets) &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    gameId,
    playedOn,
    comment,
    nextTimeMemo,
    Object.hashAll(mediaAssets),
    createdAt,
    updatedAt,
  );

  static bool _listEquals(List<MediaAsset> a, List<MediaAsset> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
