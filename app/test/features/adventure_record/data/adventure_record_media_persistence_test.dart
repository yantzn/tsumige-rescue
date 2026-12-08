import 'dart:io';

import 'package:app/app/database/app_database.dart';
import 'package:app/features/adventure_record/data/local_adventure_entry_repository.dart';
import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/adventure_entry_repository.dart';
import 'package:app/features/adventure_record/domain/adventure_image_picker.dart';
import 'package:app/features/adventure_record/presentation/adventure_record_controller.dart';
import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const List<int> _pngBytes = [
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

class _FailingSaveAdventureRepository implements AdventureEntryRepository {
  @override
  Future<int> countEntriesByGameId(String gameId) async => 0;

  @override
  Future<void> deleteEntriesByGameId(String gameId) async {}

  @override
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) async =>
      const [];

  @override
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId) async =>
      null;

  @override
  Future<void> saveEntry(AdventureEntry entry) async {
    throw Exception('db write failure');
  }

  @override
  Future<void> updateEntry(AdventureEntry entry) async {
    throw Exception('db write failure');
  }

  @override
  Future<void> deleteEntry({
    required String gameId,
    required String entryId,
  }) async {
    throw Exception('db delete failure');
  }

  @override
  Future<void> updateEntryDate({
    required String entryId,
    required DateTime playedOn,
    required DateTime updatedAt,
  }) async {
    throw Exception('db write failure');
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late Directory appDocsDir;
  late Directory sourceDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tmgr94_persistence_');
    appDocsDir = Directory(p.join(tempDir.path, 'app_docs'));
    sourceDir = Directory(p.join(tempDir.path, 'gallery'));
    await appDocsDir.create(recursive: true);
    await sourceDir.create(recursive: true);
    dbPath = p.join(tempDir.path, 'games.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Media Persistence, Rollback & Migration Tests (UT-M12〜UT-M14)', () {
    test('UT-M12: 複数枚画像のsortOrder永続化・別ゲーム非混入・段階的削除', () async {
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final database = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      final gameRepo = LocalGameRepository(database: database);
      final entryRepo = LocalAdventureEntryRepository(
        database: database,
        mediaStorageService: storage,
      );

      final gameA = Game.create(id: 'game-a', title: 'ゲームA');
      final gameB = Game.create(id: 'game-b', title: 'ゲームB');
      await gameRepo.saveGame(gameA);
      await gameRepo.saveGame(gameB);

      final src1 = File(p.join(sourceDir.path, 'a1.png'))
        ..writeAsBytesSync(_pngBytes);
      final src2 = File(p.join(sourceDir.path, 'a2.png'))
        ..writeAsBytesSync(_pngBytes);
      final srcB = File(p.join(sourceDir.path, 'b1.png'))
        ..writeAsBytesSync(_pngBytes);

      final assetA1 = await storage.importImage(
        mediaId: 'm-a1',
        entryId: 'entry-a',
        sourcePath: src1.path,
        sortOrder: 0,
      );
      final assetA2 = await storage.importImage(
        mediaId: 'm-a2',
        entryId: 'entry-a',
        sourcePath: src2.path,
        sortOrder: 1,
      );
      final assetB1 = await storage.importImage(
        mediaId: 'm-b1',
        entryId: 'entry-b',
        sourcePath: srcB.path,
        sortOrder: 0,
      );

      await entryRepo.saveEntry(
        AdventureEntry.create(
          id: 'entry-a',
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 1),
          comment: 'Aの記録',
          mediaAssets: [assetA1, assetA2],
        ),
      );
      await entryRepo.saveEntry(
        AdventureEntry.create(
          id: 'entry-b',
          gameId: gameB.id,
          playedOn: DateTime(2026, 12, 1),
          comment: 'Bの記録',
          mediaAssets: [assetB1],
        ),
      );

      final loadedA = await entryRepo.getEntriesByGameId(gameA.id);
      expect(loadedA.length, 1);
      expect(loadedA.first.mediaAssets.map((e) => e.id).toList(), [
        'm-a1',
        'm-a2',
      ]);

      final loadedB = await entryRepo.getEntriesByGameId(gameB.id);
      expect(loadedB.length, 1);
      expect(loadedB.first.mediaAssets.map((e) => e.id).toList(), ['m-b1']);

      // ゲームAの段階的削除でAの記録・管理コピーのみ削除され、Bと元画像は残る
      await entryRepo.deleteEntriesByGameId(gameA.id);
      expect(await entryRepo.getEntriesByGameId(gameA.id), isEmpty);
      expect(
        await storage.resolveManagedFilePath(assetA1.originalPath),
        isNull,
      );
      expect(
        await storage.resolveManagedFilePath(assetA2.originalPath),
        isNull,
      );
      expect(
        await storage.resolveManagedFilePath(assetB1.originalPath),
        isNotNull,
      );
      expect(src1.existsSync(), isTrue);
      expect(src2.existsSync(), isTrue);

      await database.close();
    });

    test('UT-M13: 2枚目コピー失敗・DB保存失敗時に今回コピー分のみ補償削除し既存と元画像を保護', () async {
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final existingSrc = File(p.join(sourceDir.path, 'existing.png'))
        ..writeAsBytesSync(_pngBytes);
      final existingManaged = await storage.importImage(
        mediaId: 'existing-media',
        entryId: 'existing-entry',
        sourcePath: existingSrc.path,
        sortOrder: 0,
      );

      final validSrc = File(p.join(sourceDir.path, 'new1.png'))
        ..writeAsBytesSync(_pngBytes);
      final invalidSrc = File(p.join(sourceDir.path, 'broken.jpg'))
        ..writeAsStringSync('invalid bytes');

      // ケース1: 2枚目コピー失敗時の補償削除
      final failingRepo = _FailingSaveAdventureRepository();
      final ctrl = AdventureRecordController(
        repository: failingRepo,
        mediaStorageService: storage,
      );

      final failedCopy = await ctrl.createEntry(
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 1),
        selectedImages: [
          SelectedImageCandidate(
            sourcePath: validSrc.path,
            displayName: 'new1.png',
          ),
          SelectedImageCandidate(
            sourcePath: invalidSrc.path,
            displayName: 'broken.jpg',
          ),
        ],
      );
      expect(failedCopy, isNull);
      expect(ctrl.saveErrorMessage, contains('対応していない画像形式'));

      final originalDir = Directory(
        p.join(appDocsDir.path, 'media', 'original'),
      );
      final filesAfterCopyFailure = originalDir
          .listSync()
          .whereType<File>()
          .map((f) => p.basename(f.path))
          .toList();
      expect(filesAfterCopyFailure, ['existing-media.png']);
      expect(validSrc.existsSync(), isTrue);

      // ケース2: DB保存失敗時の補償削除
      final failedDb = await ctrl.createEntry(
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 1),
        selectedImages: [
          SelectedImageCandidate(
            sourcePath: validSrc.path,
            displayName: 'new1.png',
          ),
        ],
      );
      expect(failedDb, isNull);
      expect(ctrl.saveErrorMessage, '冒険記録の保存に失敗しました');

      final filesAfterDbFailure = originalDir
          .listSync()
          .whereType<File>()
          .map((f) => p.basename(f.path))
          .toList();
      expect(filesAfterDbFailure, ['existing-media.png']);
      expect(
        await storage.resolveManagedFilePath(existingManaged.originalPath),
        isNotNull,
      );
      expect(validSrc.existsSync(), isTrue);
    });

    test(
      'UT-M14: DB v2→v3 マイグレーションで既存ゲーム・既存冒険記録を保持しmedia_assetsを追加できる',
      () async {
        // v2 スキーマの実ファイルDBを構築して既存データを投入
        final v2Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 2,
            onCreate: (db, _) async {
              await db.execute('''
              CREATE TABLE games (
                id TEXT PRIMARY KEY NOT NULL,
                title TEXT NOT NULL,
                platform TEXT,
                play_status TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              )
            ''');
              await db.execute('''
              CREATE TABLE adventure_entries (
                id TEXT PRIMARY KEY NOT NULL,
                game_id TEXT NOT NULL,
                played_on TEXT NOT NULL,
                comment TEXT,
                next_time_memo TEXT,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              )
            ''');
            },
          ),
        );
        final nowMs = DateTime(2026, 12, 1).millisecondsSinceEpoch;
        await v2Db.insert('games', {
          'id': 'legacy-game',
          'title': '既存RPG',
          'platform': 'Switch',
          'play_status': 'playing',
          'created_at': nowMs,
          'updated_at': nowMs,
        });
        await v2Db.insert('adventure_entries', {
          'id': 'legacy-entry',
          'game_id': 'legacy-game',
          'played_on': '2026-11-30',
          'comment': '移行前の記録',
          'next_time_memo': '次は森へ',
          'created_at': nowMs,
          'updated_at': nowMs,
        });
        await v2Db.close();

        // AppDatabase (v3) で再オープン
        final storage = LocalMediaStorageService(
          rootDirectoryProvider: () async => appDocsDir,
        );
        final database = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        final gameRepo = LocalGameRepository(database: database);
        final entryRepo = LocalAdventureEntryRepository(
          database: database,
          mediaStorageService: storage,
        );

        final games = await gameRepo.getGames();
        expect(games.map((g) => g.title), ['既存RPG']);
        final legacyEntries = await entryRepo.getEntriesByGameId('legacy-game');
        expect(legacyEntries.length, 1);
        expect(legacyEntries.first.comment, '移行前の記録');
        expect(legacyEntries.first.mediaAssets, isEmpty);

        // v3 の media_assets 付き冒険記録を新規保存できる
        final src = File(p.join(sourceDir.path, 'after_v3.png'))
          ..writeAsBytesSync(_pngBytes);
        final asset = await storage.importImage(
          mediaId: 'v3-media-1',
          entryId: 'v3-entry-1',
          sourcePath: src.path,
          sortOrder: 0,
        );
        await entryRepo.saveEntry(
          AdventureEntry.create(
            id: 'v3-entry-1',
            gameId: 'legacy-game',
            playedOn: DateTime(2026, 12, 1),
            comment: '画像付きの記録',
            mediaAssets: [asset],
          ),
        );

        final allEntries = await entryRepo.getEntriesByGameId('legacy-game');
        expect(allEntries.length, 2);
        expect(allEntries.first.mediaAssets.length, 1);
        expect(allEntries.first.mediaAssets.first.id, 'v3-media-1');

        await database.close();
      },
    );
  });
}
