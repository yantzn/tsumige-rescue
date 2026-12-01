import 'dart:io';

import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
import 'package:app/features/adventure_record/domain/adventure_image_picker.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const List<int> _validPngBytes = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

const List<int> _validJpegBytes = [
  0xFF,
  0xD8,
  0xFF,
  0xE0,
  0x00,
  0x10,
  0x4A,
  0x46,
  0x49,
  0x46,
  0x00,
  0x01,
  0xFF,
  0xD9,
];

const List<int> _validWebpBytes = [
  0x52,
  0x49,
  0x46,
  0x46,
  0x14,
  0x00,
  0x00,
  0x00,
  0x57,
  0x45,
  0x42,
  0x50,
  0x56,
  0x50,
  0x38,
  0x20,
];

void main() {
  late Directory tempRoot;
  late Directory appDocsDir;
  late Directory sourceDir;
  late LocalMediaStorageService service;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('tmgr94_media_storage_');
    appDocsDir = Directory(p.join(tempRoot.path, 'app_docs'));
    sourceDir = Directory(p.join(tempRoot.path, 'device_gallery'));
    await appDocsDir.create(recursive: true);
    await sourceDir.create(recursive: true);
    service = LocalMediaStorageService(
      rootDirectoryProvider: () async => appDocsDir,
    );
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  group('LocalMediaStorageService Normal Tests (UT-M10)', () {
    test('JPEG・PNG・WebPを管理領域へコピーし、元ファイルを改変・削除せず保持する', () async {
      final pngFile = File(p.join(sourceDir.path, 'shot1.png'))
        ..writeAsBytesSync(_validPngBytes);
      final jpgFile = File(p.join(sourceDir.path, 'shot2.jpg'))
        ..writeAsBytesSync(_validJpegBytes);
      final webpFile = File(p.join(sourceDir.path, 'shot3.webp'))
        ..writeAsBytesSync(_validWebpBytes);

      final pngAsset = await service.importImage(
        mediaId: 'media-png-1',
        entryId: 'entry-1',
        sourcePath: pngFile.path,
        sortOrder: 0,
      );
      final jpgAsset = await service.importImage(
        mediaId: 'media-jpg-2',
        entryId: 'entry-1',
        sourcePath: jpgFile.path,
        sortOrder: 1,
      );
      final webpAsset = await service.importImage(
        mediaId: 'media-webp-3',
        entryId: 'entry-1',
        sourcePath: webpFile.path,
        sortOrder: 2,
      );

      expect(pngAsset.originalPath, 'media/original/media-png-1.png');
      expect(pngAsset.mimeType, 'image/png');
      expect(pngAsset.fileSizeBytes, _validPngBytes.length);

      expect(jpgAsset.originalPath, 'media/original/media-jpg-2.jpg');
      expect(jpgAsset.mimeType, 'image/jpeg');

      expect(webpAsset.originalPath, 'media/original/media-webp-3.webp');
      expect(webpAsset.mimeType, 'image/webp');

      final resolvedPng = await service.resolveManagedFilePath(
        pngAsset.originalPath,
      );
      expect(resolvedPng, isNotNull);
      expect(File(resolvedPng!).readAsBytesSync(), _validPngBytes);

      // 元ファイルが変更・削除されず保持されていること
      expect(pngFile.existsSync(), isTrue);
      expect(pngFile.readAsBytesSync(), _validPngBytes);
      expect(jpgFile.existsSync(), isTrue);
      expect(webpFile.existsSync(), isTrue);
    });
  });

  group('LocalMediaStorageService Error & Security Tests (UT-M11)', () {
    test('存在しないファイル・0バイト空ファイル・拡張子偽装・20MB超過を拒否する', () async {
      // 未存在ファイル
      await expectLater(
        () => service.importImage(
          mediaId: 'm1',
          entryId: 'e1',
          sourcePath: p.join(sourceDir.path, 'missing.png'),
          sortOrder: 0,
        ),
        throwsA(
          isA<MediaStorageException>().having(
            (e) => e.code,
            'code',
            MediaStorageErrorCode.readFailed,
          ),
        ),
      );

      // 0バイト空ファイル
      final emptyFile = File(p.join(sourceDir.path, 'empty.png'))
        ..writeAsBytesSync(const []);
      await expectLater(
        () => service.importImage(
          mediaId: 'm2',
          entryId: 'e1',
          sourcePath: emptyFile.path,
          sortOrder: 0,
        ),
        throwsA(
          isA<MediaStorageException>().having(
            (e) => e.code,
            'code',
            MediaStorageErrorCode.emptyFile,
          ),
        ),
      );

      // 拡張子偽装（.jpg だがテキスト）
      final spoofedFile = File(p.join(sourceDir.path, 'fake.jpg'))
        ..writeAsStringSync('not a jpeg image');
      await expectLater(
        () => service.importImage(
          mediaId: 'm3',
          entryId: 'e1',
          sourcePath: spoofedFile.path,
          sortOrder: 0,
        ),
        throwsA(
          isA<MediaStorageException>().having(
            (e) => e.code,
            'code',
            MediaStorageErrorCode.unsupportedFormat,
          ),
        ),
      );

      // 20MB超過ファイル（先頭はPNGマジックバイトでもサイズ超過で拒否）
      final oversizedFile = File(p.join(sourceDir.path, 'huge.png'));
      final raf = await oversizedFile.open(mode: FileMode.write);
      try {
        await raf.writeFrom(_validPngBytes);
        await raf.setPosition(MediaAsset.maxFileSizeBytes);
        await raf.writeByte(0x00); // 20MB + 1 byte
      } finally {
        await raf.close();
      }
      await expectLater(
        () => service.importImage(
          mediaId: 'm4',
          entryId: 'e1',
          sourcePath: oversizedFile.path,
          sortOrder: 0,
        ),
        throwsA(
          isA<MediaStorageException>().having(
            (e) => e.code,
            'code',
            MediaStorageErrorCode.fileTooLarge,
          ),
        ),
      );

      // 元ファイルが消えていないこと
      expect(spoofedFile.existsSync(), isTrue);
      expect(emptyFile.existsSync(), isTrue);
    });

    test('パストラバーサル指定の解決・削除を遮断し、管理領域外のファイルを保護する', () async {
      final outsideSecret = File(p.join(appDocsDir.path, 'secret.png'))
        ..writeAsBytesSync(_validPngBytes);
      final siblingDir = Directory(
        p.join(appDocsDir.path, 'media', 'original_sibling'),
      )..createSync(recursive: true);
      final siblingFile = File(p.join(siblingDir.path, 'keep.png'))
        ..writeAsBytesSync(_validPngBytes);

      expect(
        await service.resolveManagedFilePath('media/original/../../secret.png'),
        isNull,
      );
      expect(await service.resolveManagedFilePath(outsideSecret.path), isNull);

      await service.deleteManagedFiles([
        'media/original/../../secret.png',
        'media/original/../original_sibling/keep.png',
        outsideSecret.path,
        'media/original/nonexistent-file.png',
      ]);

      expect(outsideSecret.existsSync(), isTrue);
      expect(siblingFile.existsSync(), isTrue);
    });

    test('書き込み先オープン失敗時でもwriteFailedへ安全変換し元ファイルをロック・削除しない', () async {
      final pngFile = File(p.join(sourceDir.path, 'safe.png'))
        ..writeAsBytesSync(_validPngBytes);
      // 出力先パスと同名のディレクトリを配置して書き込みオープン失敗を再現
      final blockingDir = Directory(
        p.join(appDocsDir.path, 'media', 'original', 'blocked-id.png'),
      )..createSync(recursive: true);

      await expectLater(
        () => service.importImage(
          mediaId: 'blocked-id',
          entryId: 'e1',
          sourcePath: pngFile.path,
          sortOrder: 0,
        ),
        throwsA(
          isA<MediaStorageException>().having(
            (e) => e.code,
            'code',
            MediaStorageErrorCode.writeFailed,
          ),
        ),
      );

      expect(blockingDir.existsSync(), isTrue);
      expect(pngFile.existsSync(), isTrue);
      expect(pngFile.readAsBytesSync(), _validPngBytes);
    });
  });
}
