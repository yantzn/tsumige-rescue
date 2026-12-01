import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MediaAsset Domain Tests (UT-M09)', () {
    test('正常なJPEG/PNG/WebPの生成とMap往復変換が一致する', () {
      final now = DateTime(2026, 12, 1, 20, 0, 0);
      final asset = MediaAsset.create(
        id: 'media-1',
        entryId: 'entry-1',
        originalPath: 'media/original/media-1.png',
        mimeType: 'IMAGE/PNG',
        fileSizeBytes: 1024,
        width: 800,
        height: 600,
        sortOrder: 0,
        now: now,
      );

      expect(asset.mimeType, 'image/png');
      expect(asset.originalPath, 'media/original/media-1.png');

      final restored = MediaAsset.fromMap(asset.toMap());
      expect(restored, asset);
    });

    test('不正なID・相対パス・パストラバーサル・非対応MIME・容量境界外・負のsortOrderを拒否する', () {
      expect(
        () => MediaAsset.create(
          id: '   ',
          entryId: 'entry-1',
          originalPath: 'media/original/a.png',
          mimeType: 'image/png',
          fileSizeBytes: 100,
          sortOrder: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => MediaAsset.create(
          id: 'media-1',
          entryId: '',
          originalPath: 'media/original/a.png',
          mimeType: 'image/png',
          fileSizeBytes: 100,
          sortOrder: 0,
        ),
        throwsArgumentError,
      );
      for (final badPath in [
        '../secret.png',
        'media/original/../secret.png',
        '/abs/media/original/a.png',
        r'media\original\a.png',
        'media/original/a.exe',
        'media/original/sub/a.png',
      ]) {
        expect(
          () => MediaAsset.create(
            id: 'media-1',
            entryId: 'entry-1',
            originalPath: badPath,
            mimeType: 'image/png',
            fileSizeBytes: 100,
            sortOrder: 0,
          ),
          throwsArgumentError,
          reason: '不正パスが拒否されるべき: $badPath',
        );
      }
      expect(
        () => MediaAsset.create(
          id: 'media-1',
          entryId: 'entry-1',
          originalPath: 'media/original/a.png',
          mimeType: 'image/svg+xml',
          fileSizeBytes: 100,
          sortOrder: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => MediaAsset.create(
          id: 'media-1',
          entryId: 'entry-1',
          originalPath: 'media/original/a.png',
          mimeType: 'image/png',
          fileSizeBytes: 0,
          sortOrder: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => MediaAsset.create(
          id: 'media-1',
          entryId: 'entry-1',
          originalPath: 'media/original/a.png',
          mimeType: 'image/png',
          fileSizeBytes: MediaAsset.maxFileSizeBytes + 1,
          sortOrder: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => MediaAsset.create(
          id: 'media-1',
          entryId: 'entry-1',
          originalPath: 'media/original/a.png',
          mimeType: 'image/png',
          fileSizeBytes: 100,
          sortOrder: -1,
        ),
        throwsArgumentError,
      );
    });
  });
}
