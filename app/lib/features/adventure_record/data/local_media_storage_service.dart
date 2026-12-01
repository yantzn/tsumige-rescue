import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/adventure_image_picker.dart';
import '../domain/media_asset.dart';
import '../domain/media_storage_service.dart';

/// アプリ専用永続領域へ画像を安全にコピー・検証・解決・削除する実装（FILE-02）。
/// 端末の元画像は読み取り専用で扱い、変更・移動・削除は一切行わない。
class LocalMediaStorageService implements MediaStorageService {
  LocalMediaStorageService({
    Future<Directory> Function()? rootDirectoryProvider,
  }) : _rootDirectoryProvider =
           rootDirectoryProvider ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _rootDirectoryProvider;

  static final RegExp _safeMediaIdPattern = RegExp(r'^[A-Za-z0-9_-]+$');

  Future<Directory> _resolveRootDirectory() async {
    final dir = await _rootDirectoryProvider();
    return Directory(p.normalize(dir.absolute.path));
  }

  Future<Directory> _resolveOriginalDirectory() async {
    final root = await _resolveRootDirectory();
    return Directory(p.normalize(p.join(root.path, 'media', 'original')));
  }

  @override
  Future<void> validateCandidateFile(String sourcePath) async {
    await _inspectSourceFile(sourcePath);
  }

  @override
  Future<MediaAsset> importImage({
    required String mediaId,
    required String entryId,
    required String sourcePath,
    required int sortOrder,
    DateTime? now,
  }) async {
    final trimmedMediaId = mediaId.trim();
    if (trimmedMediaId.isEmpty ||
        !_safeMediaIdPattern.hasMatch(trimmedMediaId)) {
      throw const MediaStorageException(
        MediaStorageErrorCode.invalidPath,
        '画像の識別子が不正なため保存できませんでした。',
      );
    }

    final inspection = await _inspectSourceFile(sourcePath);
    final ext = MediaAsset.allowedMimeTypesToExtension[inspection.mimeType]!;
    final relativePath = 'media/original/$trimmedMediaId.$ext';
    if (!MediaAsset.isValidManagedRelativePath(relativePath)) {
      throw const MediaStorageException(
        MediaStorageErrorCode.invalidPath,
        '画像の保存先パスが不正なため保存できませんでした。',
      );
    }

    final originalDir = await _resolveOriginalDirectory();
    final destinationPath = p.normalize(
      p.join(originalDir.path, '$trimmedMediaId.$ext'),
    );
    if (!p.isWithin(originalDir.path, destinationPath)) {
      throw const MediaStorageException(
        MediaStorageErrorCode.invalidPath,
        '画像の保存先が管理領域外のため保存できませんでした。',
      );
    }

    final destinationFile = File(destinationPath);
    var destinationCreated = false;
    RandomAccessFile? reader;
    RandomAccessFile? writer;
    try {
      await originalDir.create(recursive: true);
      final destType = await FileSystemEntity.type(
        destinationPath,
        followLinks: false,
      );
      if (destType == FileSystemEntityType.link ||
          destType == FileSystemEntityType.directory) {
        throw const MediaStorageException(
          MediaStorageErrorCode.writeFailed,
          '画像の保存先が不正なため保存できませんでした。',
        );
      }

      final sourceFile = File(sourcePath);
      reader = await sourceFile.open(mode: FileMode.read);
      writer = await destinationFile.open(mode: FileMode.writeOnly);
      destinationCreated = true;

      var copiedBytes = 0;
      var checkedHeader = false;
      const chunkSize = 64 * 1024;
      while (true) {
        final chunk = await reader.read(chunkSize);
        if (chunk.isEmpty) {
          break;
        }
        if (!checkedHeader) {
          final detectedMime = detectMimeTypeFromMagicBytes(chunk);
          if (detectedMime != inspection.mimeType) {
            throw const MediaStorageException(
              MediaStorageErrorCode.unsupportedFormat,
              '対応していない画像形式です（JPEG・PNG・WebPを選択してください）。',
            );
          }
          checkedHeader = true;
        }
        copiedBytes += chunk.length;
        if (copiedBytes > MediaAsset.maxFileSizeBytes) {
          throw const MediaStorageException(
            MediaStorageErrorCode.fileTooLarge,
            '画像サイズが大きすぎるため追加できません（上限20MB）。',
          );
        }
        await writer.writeFrom(chunk);
      }
      await writer.flush();

      if (copiedBytes <= 0) {
        throw const MediaStorageException(
          MediaStorageErrorCode.emptyFile,
          '画像ファイルが空のため読み込めませんでした。',
        );
      }

      return MediaAsset.create(
        id: trimmedMediaId,
        entryId: entryId,
        originalPath: relativePath,
        mimeType: inspection.mimeType,
        fileSizeBytes: copiedBytes,
        sortOrder: sortOrder,
        now: now,
      );
    } on MediaStorageException {
      await _closeQuietly(reader);
      await _closeQuietly(writer);
      reader = null;
      writer = null;
      if (destinationCreated) {
        await _safeDeleteFile(destinationFile);
      }
      rethrow;
    } catch (_) {
      await _closeQuietly(reader);
      await _closeQuietly(writer);
      reader = null;
      writer = null;
      if (destinationCreated) {
        await _safeDeleteFile(destinationFile);
      }
      throw const MediaStorageException(
        MediaStorageErrorCode.writeFailed,
        '画像の保存に失敗しました。端末の空き容量を確認して再度お試しください。',
      );
    } finally {
      await _closeQuietly(reader);
      await _closeQuietly(writer);
    }
  }

  @override
  Future<void> deleteManagedFiles(Iterable<String> relativePaths) async {
    final originalDir = await _resolveOriginalDirectory();
    if (!await originalDir.exists()) {
      return;
    }
    final resolvedOriginalDir = p.normalize(
      await originalDir.resolveSymbolicLinks(),
    );

    for (final rawPath in relativePaths) {
      final relativePath = rawPath.trim();
      if (!MediaAsset.isValidManagedRelativePath(relativePath)) {
        continue;
      }
      final fileName = relativePath.substring('media/original/'.length);
      final candidatePath = p.normalize(p.join(originalDir.path, fileName));
      if (!p.isWithin(originalDir.path, candidatePath)) {
        continue;
      }
      try {
        final entityType = await FileSystemEntity.type(
          candidatePath,
          followLinks: false,
        );
        if (entityType != FileSystemEntityType.file) {
          continue;
        }
        final resolvedCandidate = p.normalize(
          await File(candidatePath).resolveSymbolicLinks(),
        );
        if (!p.isWithin(resolvedOriginalDir, resolvedCandidate)) {
          continue;
        }
        await _safeDeleteFile(File(resolvedCandidate));
      } catch (_) {
        // 個別ファイルの欠損・削除失敗で他の補償削除を中断しない
      }
    }
  }

  @override
  Future<String?> resolveManagedFilePath(String relativePath) async {
    final trimmed = relativePath.trim();
    if (!MediaAsset.isValidManagedRelativePath(trimmed)) {
      return null;
    }
    final originalDir = await _resolveOriginalDirectory();
    if (!await originalDir.exists()) {
      return null;
    }
    final fileName = trimmed.substring('media/original/'.length);
    final candidatePath = p.normalize(p.join(originalDir.path, fileName));
    if (!p.isWithin(originalDir.path, candidatePath)) {
      return null;
    }
    try {
      final entityType = await FileSystemEntity.type(
        candidatePath,
        followLinks: false,
      );
      if (entityType != FileSystemEntityType.file) {
        return null;
      }
      final resolvedOriginalDir = p.normalize(
        await originalDir.resolveSymbolicLinks(),
      );
      final resolvedCandidate = p.normalize(
        await File(candidatePath).resolveSymbolicLinks(),
      );
      if (!p.isWithin(resolvedOriginalDir, resolvedCandidate)) {
        return null;
      }
      return resolvedCandidate;
    } catch (_) {
      return null;
    }
  }

  Future<_SourceImageInspection> _inspectSourceFile(String sourcePath) async {
    final trimmed = sourcePath.trim();
    if (trimmed.isEmpty) {
      throw const MediaStorageException(
        MediaStorageErrorCode.readFailed,
        '画像の読み込みに失敗しました。別の画像でお試しください。',
      );
    }
    final file = File(trimmed);
    int size;
    try {
      if (!await file.exists()) {
        throw const MediaStorageException(
          MediaStorageErrorCode.readFailed,
          '選択した画像が見つからないため読み込めませんでした。',
        );
      }
      size = await file.length();
    } on MediaStorageException {
      rethrow;
    } catch (_) {
      throw const MediaStorageException(
        MediaStorageErrorCode.readFailed,
        '画像の読み込みに失敗しました。別の画像でお試しください。',
      );
    }

    if (size <= 0) {
      throw const MediaStorageException(
        MediaStorageErrorCode.emptyFile,
        '画像ファイルが空のため読み込めませんでした。',
      );
    }
    if (size > MediaAsset.maxFileSizeBytes) {
      throw const MediaStorageException(
        MediaStorageErrorCode.fileTooLarge,
        '画像サイズが大きすぎるため追加できません（上限20MB）。',
      );
    }

    List<int> header;
    try {
      final raf = await file.open(mode: FileMode.read);
      try {
        header = await raf.read(16);
      } finally {
        await raf.close();
      }
    } catch (_) {
      throw const MediaStorageException(
        MediaStorageErrorCode.readFailed,
        '画像の読み込みに失敗しました。別の画像でお試しください。',
      );
    }

    final mimeType = detectMimeTypeFromMagicBytes(header);
    if (mimeType == null) {
      throw const MediaStorageException(
        MediaStorageErrorCode.unsupportedFormat,
        '対応していない画像形式です（JPEG・PNG・WebPを選択してください）。',
      );
    }
    return _SourceImageInspection(mimeType: mimeType, fileSizeBytes: size);
  }

  /// ファイル先頭のマジックバイトから許可画像形式（JPEG / PNG / WebP）を判定する
  static String? detectMimeTypeFromMagicBytes(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }

  Future<void> _closeQuietly(RandomAccessFile? file) async {
    if (file == null) return;
    try {
      await file.close();
    } catch (_) {
      // クローズ時の例外で他リソースの解放や元エラー通知を妨げない
    }
  }

  Future<void> _safeDeleteFile(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // 個別ファイルの欠損・削除失敗で他の補償削除を中断しない
    }
  }
}

class _SourceImageInspection {
  const _SourceImageInspection({
    required this.mimeType,
    required this.fileSizeBytes,
  });

  final String mimeType;
  final int fileSizeBytes;
}
