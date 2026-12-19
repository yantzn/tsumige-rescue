/// 冒険記録に紐付く画像参照エンティティ（TBL-03: media_assets）
class MediaAsset {
  const MediaAsset({
    required this.id,
    required this.entryId,
    required this.originalPath,
    this.thumbnailPath,
    required this.mimeType,
    required this.fileSizeBytes,
    this.width,
    this.height,
    required this.sortOrder,
    required this.createdAt,
  });

  /// 単一画像の許容最大サイズ（20MB）
  static const int maxFileSizeBytes = 20 * 1024 * 1024;

  /// 許可する画像MIMEタイプと拡張子の対応
  static const Map<String, String> allowedMimeTypesToExtension = {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
  };

  /// アプリ管理領域内の安全な相対パス形式（パストラバーサル・絶対パスを禁止）
  static final RegExp managedRelativePathPattern = RegExp(
    r'^media/original/[A-Za-z0-9_-]+\.(jpg|png|webp)$',
  );

  final String id;
  final String entryId;
  final String originalPath;
  final String? thumbnailPath;
  final String mimeType;
  final int fileSizeBytes;
  final int? width;
  final int? height;
  final int sortOrder;
  final DateTime createdAt;

  /// 新規作成ファクトリ（必須項目・相対パス・MIME・容量・表示順を厳密検証）
  factory MediaAsset.create({
    required String id,
    required String entryId,
    required String originalPath,
    String? thumbnailPath,
    required String mimeType,
    required int fileSizeBytes,
    int? width,
    int? height,
    required int sortOrder,
    DateTime? now,
  }) {
    final trimmedId = id.trim();
    if (trimmedId.isEmpty) {
      throw ArgumentError('画像IDは必須です');
    }
    final trimmedEntryId = entryId.trim();
    if (trimmedEntryId.isEmpty) {
      throw ArgumentError('冒険記録IDは必須です');
    }
    final trimmedPath = originalPath.trim();
    if (!isValidManagedRelativePath(trimmedPath)) {
      throw ArgumentError('画像の保存パス形式が不正です: $originalPath');
    }
    String? normalizedThumbnail;
    if (thumbnailPath != null && thumbnailPath.trim().isNotEmpty) {
      final candidate = thumbnailPath.trim();
      if (!_isValidThumbnailRelativePath(candidate)) {
        throw ArgumentError('サムネイルの保存パス形式が不正です: $thumbnailPath');
      }
      normalizedThumbnail = candidate;
    }
    final normalizedMime = mimeType.trim().toLowerCase();
    if (!allowedMimeTypesToExtension.containsKey(normalizedMime)) {
      throw ArgumentError('非対応の画像形式です: $mimeType');
    }
    if (fileSizeBytes <= 0 || fileSizeBytes > maxFileSizeBytes) {
      throw ArgumentError('画像ファイルサイズが許容範囲外です: $fileSizeBytes');
    }
    if (width != null && width <= 0) {
      throw ArgumentError('画像横幅は正の整数である必要があります');
    }
    if (height != null && height <= 0) {
      throw ArgumentError('画像縦幅は正の整数である必要があります');
    }
    if (sortOrder < 0) {
      throw ArgumentError('表示順は0以上である必要があります');
    }
    final rawTimestamp = now ?? DateTime.now();
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      rawTimestamp.millisecondsSinceEpoch,
    );
    return MediaAsset(
      id: trimmedId,
      entryId: trimmedEntryId,
      originalPath: trimmedPath,
      thumbnailPath: normalizedThumbnail,
      mimeType: normalizedMime,
      fileSizeBytes: fileSizeBytes,
      width: width,
      height: height,
      sortOrder: sortOrder,
      createdAt: timestamp,
    );
  }

  /// 表示順（sortOrder）を再採番したコピーを返す（他の項目は不変）
  MediaAsset copyWith({int? sortOrder}) {
    final nextSortOrder = sortOrder ?? this.sortOrder;
    if (nextSortOrder < 0) {
      throw ArgumentError('表示順は0以上である必要があります');
    }
    return MediaAsset(
      id: id,
      entryId: entryId,
      originalPath: originalPath,
      thumbnailPath: thumbnailPath,
      mimeType: mimeType,
      fileSizeBytes: fileSizeBytes,
      width: width,
      height: height,
      sortOrder: nextSortOrder,
      createdAt: createdAt,
    );
  }

  /// アプリ管理領域の原本相対パスとして安全か判定する
  static bool isValidManagedRelativePath(String path) {
    if (path.contains('..') || path.contains('\\')) {
      return false;
    }
    return managedRelativePathPattern.hasMatch(path);
  }

  static bool _isValidThumbnailRelativePath(String path) {
    if (path.contains('..') || path.contains('\\')) {
      return false;
    }
    return RegExp(
      r'^media/thumbnails/[A-Za-z0-9_-]+\.(jpg|png|webp)$',
    ).hasMatch(path);
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'entry_id': entryId,
      'original_path': originalPath,
      'thumbnail_path': thumbnailPath,
      'mime_type': mimeType,
      'file_size_bytes': fileSizeBytes,
      'width': width,
      'height': height,
      'sort_order': sortOrder,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory MediaAsset.fromMap(Map<String, dynamic> map) {
    return MediaAsset(
      id: map['id'] as String,
      entryId: map['entry_id'] as String,
      originalPath: map['original_path'] as String,
      thumbnailPath: map['thumbnail_path'] as String?,
      mimeType: map['mime_type'] as String,
      fileSizeBytes: map['file_size_bytes'] as int,
      width: map['width'] as int?,
      height: map['height'] as int?,
      sortOrder: map['sort_order'] as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MediaAsset &&
        other.id == id &&
        other.entryId == entryId &&
        other.originalPath == originalPath &&
        other.thumbnailPath == thumbnailPath &&
        other.mimeType == mimeType &&
        other.fileSizeBytes == fileSizeBytes &&
        other.width == width &&
        other.height == height &&
        other.sortOrder == sortOrder &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    entryId,
    originalPath,
    thumbnailPath,
    mimeType,
    fileSizeBytes,
    width,
    height,
    sortOrder,
    createdAt,
  );
}
