/// 端末から選択された保存前の画像候補
class SelectedImageCandidate {
  const SelectedImageCandidate({
    required this.sourcePath,
    required this.displayName,
  });

  final String sourcePath;
  final String displayName;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SelectedImageCandidate &&
        other.sourcePath == sourcePath &&
        other.displayName == displayName;
  }

  @override
  int get hashCode => Object.hash(sourcePath, displayName);
}

/// 端末画像選択の結果ステータス
enum AdventureImagePickStatus { selected, cancelled, accessDenied, readFailed }

/// 端末画像選択の実行結果
class AdventureImagePickResult {
  const AdventureImagePickResult._({
    required this.status,
    this.candidates = const [],
    this.message,
  });

  factory AdventureImagePickResult.selected(
    List<SelectedImageCandidate> candidates, {
    String? warningMessage,
  }) {
    return AdventureImagePickResult._(
      status: AdventureImagePickStatus.selected,
      candidates: List<SelectedImageCandidate>.unmodifiable(candidates),
      message: warningMessage,
    );
  }

  factory AdventureImagePickResult.cancelled() {
    return const AdventureImagePickResult._(
      status: AdventureImagePickStatus.cancelled,
    );
  }

  factory AdventureImagePickResult.accessDenied([String? message]) {
    return AdventureImagePickResult._(
      status: AdventureImagePickStatus.accessDenied,
      message: message ?? '写真へのアクセスが許可されていません。端末の設定から許可してください。',
    );
  }

  factory AdventureImagePickResult.readFailed([String? message]) {
    return AdventureImagePickResult._(
      status: AdventureImagePickStatus.readFailed,
      message: message ?? '画像の読み込みに失敗しました。別の画像でお試しください。',
    );
  }

  final AdventureImagePickStatus status;
  final List<SelectedImageCandidate> candidates;
  final String? message;
}

/// 端末画像の選択を抽象化するインターフェース（Domain層はFlutter/Pluginに依存しない）
abstract class AdventureImagePicker {
  Future<AdventureImagePickResult> pickImages();
}

/// 画像検証・管理コピー操作の失敗種別
enum MediaStorageErrorCode {
  unsupportedFormat,
  fileTooLarge,
  emptyFile,
  invalidPath,
  readFailed,
  writeFailed,
}

/// 画像検証・管理コピー操作の例外
class MediaStorageException implements Exception {
  const MediaStorageException(this.code, this.userMessage);

  final MediaStorageErrorCode code;
  final String userMessage;

  @override
  String toString() => 'MediaStorageException($code): $userMessage';
}
