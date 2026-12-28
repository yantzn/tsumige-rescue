import 'dart:io';

import 'package:app/app/database/app_database.dart';
import 'package:app/features/adventure_album/data/local_adventure_album_repository.dart';
import 'package:app/features/adventure_record/data/local_adventure_entry_repository.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('LocalAdventureAlbumRepository Tests (FR-A01)', () {
    late Directory tempDir;
    late String dbPath;
    late AppDatabase appDatabase;
    late LocalGameRepository gameRepository;
    late LocalAdventureEntryRepository entryRepository;
    late LocalAdventureAlbumRepository albumRepository;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tmgr103_album_repo_');
      dbPath = '${tempDir.path}/games.db';
      appDatabase = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      gameRepository = LocalGameRepository(database: appDatabase);
      entryRepository = LocalAdventureEntryRepository(database: appDatabase);
      albumRepository = LocalAdventureAlbumRepository(database: appDatabase);
    });

    tearDown(() async {
      await appDatabase.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('UT-A02: ゲーム別取得で別ゲーム非混入・ソート順・空/不正ID・読み取り専用保全を検証する', () async {
      final gameA = Game.create(
        id: 'game-a',
        title: 'ゲームA',
        platform: 'Switch',
        playStatus: PlayStatus.playing,
        createdAt: DateTime(2026, 12, 1, 10, 0),
      );
      final gameB = Game.create(
        id: 'game-b',
        title: 'ゲームB',
        platform: 'PS5',
        playStatus: PlayStatus.paused,
        createdAt: DateTime(2026, 12, 2, 10, 0),
      );
      final gameC = Game.create(
        id: 'game-c',
        title: '記録なしゲームC',
        playStatus: PlayStatus.notStarted,
        createdAt: DateTime(2026, 12, 3, 10, 0),
      );
      await gameRepository.saveGame(gameA);
      await gameRepository.saveGame(gameB);
      await gameRepository.saveGame(gameC);

      final entryA1 = AdventureEntry.create(
        id: 'entry-a-1',
        gameId: gameA.id,
        playedOn: DateTime(2026, 12, 10),
        comment: '1件目の感想\n2行目',
        mediaAssets: [
          MediaAsset.create(
            id: 'media-a-2',
            entryId: 'entry-a-1',
            originalPath: 'media/original/media-a-2.png',
            mimeType: 'image/png',
            fileSizeBytes: 200,
            sortOrder: 1,
            now: DateTime(2026, 12, 10, 12, 0),
          ),
          MediaAsset.create(
            id: 'media-a-1',
            entryId: 'entry-a-1',
            originalPath: 'media/original/media-a-1.png',
            mimeType: 'image/png',
            fileSizeBytes: 150,
            sortOrder: 0,
            now: DateTime(2026, 12, 10, 11, 0),
          ),
        ],
        now: DateTime(2026, 12, 10, 12, 0),
      );
      final entryA2 = AdventureEntry.create(
        id: 'entry-a-2',
        gameId: gameA.id,
        playedOn: DateTime(2026, 12, 10),
        comment: '同日の新しい記録',
        now: DateTime(2026, 12, 10, 15, 0),
      );
      final entryB1 = AdventureEntry.create(
        id: 'entry-b-1',
        gameId: gameB.id,
        playedOn: DateTime(2026, 12, 12),
        comment: '別ゲームBの記録',
        mediaAssets: [
          MediaAsset.create(
            id: 'media-b-1',
            entryId: 'entry-b-1',
            originalPath: 'media/original/media-b-1.jpg',
            mimeType: 'image/jpeg',
            fileSizeBytes: 300,
            sortOrder: 0,
            now: DateTime(2026, 12, 12, 12, 0),
          ),
        ],
        now: DateTime(2026, 12, 12, 12, 0),
      );
      await entryRepository.saveEntry(entryA1);
      await entryRepository.saveEntry(entryA2);
      await entryRepository.saveEntry(entryB1);

      // ゲームAの記録のみ取得・同日作成日時降順・画像 sort_order 昇順
      final entriesA = await albumRepository.getAlbumEntriesByGameId(
        '  game-a  ',
      );
      expect(entriesA.map((e) => e.id).toList(), ['entry-a-2', 'entry-a-1']);
      expect(entriesA.every((e) => e.gameId == gameA.id), isTrue);
      expect(entriesA[1].mediaAssets.map((m) => m.id).toList(), [
        'media-a-1',
        'media-a-2',
      ]);

      // 記録0件のゲームC
      final entriesC = await albumRepository.getAlbumEntriesByGameId(gameC.id);
      expect(entriesC, isEmpty);

      // 空・空白IDは ArgumentError
      await expectLater(
        () => albumRepository.getAlbumEntriesByGameId(''),
        throwsArgumentError,
      );
      await expectLater(
        () => albumRepository.getAlbumEntriesByGameId('   \t '),
        throwsArgumentError,
      );

      // SQL メタ文字を含む存在しないIDは安全に空リスト（別ゲームを返さない）
      final injected = await albumRepository.getAlbumEntriesByGameId(
        "' OR '1'='1",
      );
      expect(injected, isEmpty);

      // 読み取り専用保全: 全テーブル件数・内容に変化がないこと
      final allGames = await gameRepository.getGames();
      expect(allGames.length, 3);
      expect((await entryRepository.getEntriesByGameId(gameA.id)).length, 2);
      expect((await entryRepository.getEntriesByGameId(gameB.id)).length, 1);
      expect((await entryRepository.getEntriesByGameId(gameC.id)), isEmpty);
    });

    test('UT-A03: SC-18 一括集計で0件ゲーム包含・最新日・代表写真選定・別ゲーム非混入を検証する', () async {
      // 登録ゲーム0件時は空リスト
      expect(await albumRepository.getGameAlbumSummaries(), isEmpty);

      final gameA = Game.create(
        id: 'game-a',
        title: 'ゲームA（最新写真なし・過去写真あり）',
        createdAt: DateTime(2026, 12, 1, 10, 0),
      );
      final gameB = Game.create(
        id: 'game-b',
        title: 'ゲームB（記録0件）',
        createdAt: DateTime(2026, 12, 2, 10, 0),
      );
      final gameC = Game.create(
        id: 'game-c',
        title: 'ゲームC（最新写真あり）',
        createdAt: DateTime(2026, 12, 3, 10, 0),
      );
      await gameRepository.saveGame(gameA);
      await gameRepository.saveGame(gameB);
      await gameRepository.saveGame(gameC);

      // ゲームA: 過去日に写真2枚、最新日は写真なし
      await entryRepository.saveEntry(
        AdventureEntry.create(
          id: 'a-old',
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 5),
          comment: '写真付き記録',
          mediaAssets: [
            MediaAsset.create(
              id: 'a-img-1',
              entryId: 'a-old',
              originalPath: 'media/original/a-img-1.png',
              mimeType: 'image/png',
              fileSizeBytes: 120,
              sortOrder: 0,
              now: DateTime(2026, 12, 5, 10, 0),
            ),
            MediaAsset.create(
              id: 'a-img-2',
              entryId: 'a-old',
              originalPath: 'media/original/a-img-2.png',
              mimeType: 'image/png',
              fileSizeBytes: 130,
              sortOrder: 1,
              now: DateTime(2026, 12, 5, 10, 1),
            ),
          ],
          now: DateTime(2026, 12, 5, 10, 0),
        ),
      );
      await entryRepository.saveEntry(
        AdventureEntry.create(
          id: 'a-new',
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 15),
          comment: '日付が新しいテキストのみ記録',
          now: DateTime(2026, 12, 15, 10, 0),
        ),
      );

      // ゲームC: 最新日に写真1枚
      await entryRepository.saveEntry(
        AdventureEntry.create(
          id: 'c-new',
          gameId: gameC.id,
          playedOn: DateTime(2026, 12, 18),
          mediaAssets: [
            MediaAsset.create(
              id: 'c-img-1',
              entryId: 'c-new',
              originalPath: 'media/original/c-img-1.jpg',
              mimeType: 'image/jpeg',
              fileSizeBytes: 256,
              sortOrder: 0,
              now: DateTime(2026, 12, 18, 10, 0),
            ),
          ],
          now: DateTime(2026, 12, 18, 10, 0),
        ),
      );

      final summaries = await albumRepository.getGameAlbumSummaries();
      // created_at DESC 順: C → B → A
      expect(summaries.map((s) => s.game.id).toList(), [
        'game-c',
        'game-b',
        'game-a',
      ]);

      final sumC = summaries[0];
      expect(sumC.entryCount, 1);
      expect(sumC.latestPlayedOn, DateTime(2026, 12, 18));
      expect(sumC.coverMediaAsset?.id, 'c-img-1');

      final sumB = summaries[1];
      expect(sumB.entryCount, 0);
      expect(sumB.latestPlayedOn, isNull);
      expect(sumB.formattedLatestPlayedOn, 'まだ記録なし');
      expect(sumB.coverMediaAsset, isNull);

      final sumA = summaries[2];
      expect(sumA.entryCount, 2);
      expect(sumA.latestPlayedOn, DateTime(2026, 12, 15));
      expect(sumA.coverMediaAsset?.id, 'a-img-1');
    });

    test('UT-A04: getGameById の存在確認・未存在null・空白ID拒否を検証する', () async {
      final gameA = Game.create(
        id: 'game-a',
        title: '存在ゲーム',
        createdAt: DateTime(2026, 12, 1, 10, 0),
      );
      await gameRepository.saveGame(gameA);

      final found = await albumRepository.getGameById(' game-a ');
      expect(found, isNotNull);
      expect(found!.title, '存在ゲーム');

      final missing = await albumRepository.getGameById('deleted-game-id');
      expect(missing, isNull);

      await expectLater(
        () => albumRepository.getGameById(''),
        throwsArgumentError,
      );
      await expectLater(
        () => albumRepository.getGameById('   '),
        throwsArgumentError,
      );
    });
  });
}
