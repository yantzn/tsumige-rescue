import 'dart:convert';

/// プレイ状態
enum PlayStatus {
  notStarted('未プレイ'),
  playing('プレイ中'),
  paused('中断中'),
  completed('クリア済み'),
  abandoned('終了／断念');

  const PlayStatus(this.displayName);
  final String displayName;

  static PlayStatus fromString(String value) {
    if (value == '終了・断念') {
      return PlayStatus.abandoned;
    }
    for (final status in PlayStatus.values) {
      if (status.name == value || status.displayName == value) {
        return status;
      }
    }
    return PlayStatus.notStarted;
  }
}

/// ゲームエンティティ (TBL-01 games)
class Game {
  const Game({
    required this.id,
    required this.title,
    this.platform,
    required this.playStatus,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String? platform;
  final PlayStatus playStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// バリデーション付きファクトリ
  factory Game.create({
    required String id,
    required String title,
    String? platform,
    PlayStatus playStatus = PlayStatus.notStarted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('タイトルを入力してください');
    }
    final now = createdAt ?? DateTime.now();
    return Game(
      id: id,
      title: trimmedTitle,
      platform: platform?.trim().isEmpty == true ? null : platform?.trim(),
      playStatus: playStatus,
      createdAt: now,
      updatedAt: updatedAt ?? now,
    );
  }

  /// 既存ゲームのIDと作成日時を保持したまま更新する
  Game copyWithUpdate({
    required String title,
    String? platform,
    PlayStatus? playStatus,
    DateTime? updatedAt,
  }) {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('タイトルを入力してください');
    }
    return Game(
      id: id,
      title: trimmedTitle,
      platform: platform?.trim().isEmpty == true ? null : platform?.trim(),
      playStatus: playStatus ?? this.playStatus,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  /// タイトル検索クエリに部分一致するか判定する（前後空白トリム・英字大小文字非区別）
  bool matchesTitleQuery(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return true;
    }
    return title.toLowerCase().contains(normalized);
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'platform': platform,
      'play_status': playStatus.name,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory Game.fromMap(Map<String, dynamic> map) {
    return Game(
      id: map['id'] as String,
      title: map['title'] as String,
      platform: map['platform'] as String?,
      playStatus: PlayStatus.fromString(map['play_status'] as String),
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
    );
  }

  String toJson() => json.encode(toMap());

  factory Game.fromJson(String source) =>
      Game.fromMap(json.decode(source) as Map<String, dynamic>);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Game &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          platform == other.platform &&
          playStatus == other.playStatus &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode =>
      id.hashCode ^
      title.hashCode ^
      platform.hashCode ^
      playStatus.hashCode ^
      createdAt.hashCode ^
      updatedAt.hashCode;
}
