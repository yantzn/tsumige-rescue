import 'dart:io';

import 'package:app/app/database/app_database.dart';
import 'package:app/features/adventure_record/data/local_adventure_entry_repository.dart';
import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/adventure_image_picker.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:app/features/adventure_record/presentation/adventure_record_controller.dart';
import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('LocalAdventureEntryRepository SQLite Tests (UT-M03〜UT-M06, UT-M08)', () {
    late Directory tempDir;
    late String dbPath;
    late AppDatabase appDatabase;
    late LocalGameRepository gameRepo;
    late LocalAdventureEntryRepository entryRepo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tmgr88_repo_test_');
      dbPath = '${tempDir.path}/games.db';
      appDatabase = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      gameRepo = LocalGameRepository(database: appDatabase);
      entryRepo = LocalAdventureEntryRepository(database: appDatabase);
    });

    tearDown(() async {
      await appDatabase.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('UT-M03: ゲーム別保存・別ゲーム非混入・再オープン後の永続化復元', () async {
      final gameA = Game.create(id: 'game-a', title: '遺跡のエコーズ');
      final gameB = Game.create(id: 'game-b', title: '星屑のクロニクル');
      await gameRepo.saveGame(gameA);
      await gameRepo.saveGame(gameB);

      final entryFull = AdventureEntry.create(
        id: 'entry-a1',
        gameId: gameA.id,
        playedOn: DateTime(2026, 12, 1),
        comment: '石橋を発見\n景色が最高だった',
        nextTimeMemo: '次は東の遺跡を探索',
        now: DateTime.fromMillisecondsSinceEpoch(1796100001000),
      );
      final entryMinimal = AdventureEntry.create(
        id: 'entry-a2',
        gameId: gameA.id,
        playedOn: DateTime(2026, 11, 30),
        now: DateTime.fromMillisecondsSinceEpoch(1796100002000),
      );
      await entryRepo.saveEntry(entryFull);
      await entryRepo.saveEntry(entryMinimal);

      final entriesA = await entryRepo.getEntriesByGameId(gameA.id);
      final entriesB = await entryRepo.getEntriesByGameId(gameB.id);
      expect(entriesA.length, 2);
      expect(entriesA.every((e) => e.gameId == gameA.id), isTrue);
      expect(entriesB, isEmpty);

      // DB再オープン後も復元されること
      await appDatabase.close();
      final reopenedDb = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      final reopenedEntryRepo = LocalAdventureEntryRepository(
        database: reopenedDb,
      );
      final restoredA = await reopenedEntryRepo.getEntriesByGameId(gameA.id);
      expect(restoredA, [entryFull, entryMinimal]);
      expect(await reopenedEntryRepo.getEntriesByGameId(gameB.id), isEmpty);
      await reopenedDb.close();
    });

    test(
      'UT-M04: 同一ゲームの複数日付・同日複数件が played_on DESC, created_at DESC で並ぶ',
      () async {
        final game = Game.create(id: 'game-1', title: 'テストゲーム');
        await gameRepo.saveGame(game);

        final e1 = AdventureEntry.create(
          id: 'e1',
          gameId: game.id,
          playedOn: DateTime(2026, 11, 20),
          comment: '古い日',
          now: DateTime.fromMillisecondsSinceEpoch(1796000001000),
        );
        final e2 = AdventureEntry.create(
          id: 'e2',
          gameId: game.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '同日1件目',
          now: DateTime.fromMillisecondsSinceEpoch(1796000002000),
        );
        final e3 = AdventureEntry.create(
          id: 'e3',
          gameId: game.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '同日2件目（新しい）',
          now: DateTime.fromMillisecondsSinceEpoch(1796000003000),
        );
        await entryRepo.saveEntry(e1);
        await entryRepo.saveEntry(e2);
        await entryRepo.saveEntry(e3);

        final result = await entryRepo.getEntriesByGameId(game.id);
        expect(result.map((e) => e.id).toList(), ['e3', 'e2', 'e1']);
      },
    );

    test(
      'UT-M05: 存在しないゲームIDへの保存は StateError となり孤立レコードを作らず既存データを保護する',
      () async {
        final game = Game.create(id: 'game-existing', title: '既存ゲーム');
        await gameRepo.saveGame(game);
        final existingEntry = AdventureEntry.create(
          id: 'entry-existing',
          gameId: game.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '既存記録',
        );
        await entryRepo.saveEntry(existingEntry);

        final orphanEntry = AdventureEntry.create(
          id: 'entry-orphan',
          gameId: 'non-existent-game',
          playedOn: DateTime(2026, 12, 1),
          comment: '孤立記録',
        );

        await expectLater(
          () => entryRepo.saveEntry(orphanEntry),
          throwsA(isA<StateError>()),
        );

        expect(
          await entryRepo.getEntriesByGameId('non-existent-game'),
          isEmpty,
        );
        expect(await entryRepo.getEntriesByGameId(game.id), [existingEntry]);
      },
    );

    test('UT-M06: GameRelatedRecordGateway の件数集計と対象ゲーム分のみの段階的削除', () async {
      final gameA = Game.create(id: 'game-a', title: 'ゲームA');
      final gameB = Game.create(id: 'game-b', title: 'ゲームB');
      await gameRepo.saveGame(gameA);
      await gameRepo.saveGame(gameB);

      await entryRepo.saveEntry(
        AdventureEntry.create(
          id: 'a1',
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 1),
        ),
      );
      await entryRepo.saveEntry(
        AdventureEntry.create(
          id: 'a2',
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 1),
        ),
      );
      final entryB = AdventureEntry.create(
        id: 'b1',
        gameId: gameB.id,
        playedOn: DateTime(2026, 12, 1),
      );
      await entryRepo.saveEntry(entryB);

      expect(await entryRepo.countRelatedRecords(gameA.id), 2);
      expect(await entryRepo.countRelatedRecords(gameB.id), 1);

      await entryRepo.deleteRelatedRecords(gameA.id);

      expect(await entryRepo.countRelatedRecords(gameA.id), 0);
      expect(await entryRepo.getEntriesByGameId(gameA.id), isEmpty);
      expect(await entryRepo.getEntriesByGameId(gameB.id), [entryB]);
    });

    test('UT-M08: DB v1（gamesのみ）から v2 へのマイグレーション時に既存ゲームが保持される', () async {
      final migrationDir = await Directory.systemTemp.createTemp(
        'tmgr88_migration_',
      );
      final migrationDbPath = '${migrationDir.path}/games_v1.db';
      try {
        // v1 スキーマのDBを直接作成して既存ゲームを登録
        final v1Db = await databaseFactoryFfi.openDatabase(
          migrationDbPath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (db, _) async {
              await db.execute('''
                CREATE TABLE games (
                  id TEXT PRIMARY KEY NOT NULL,
                  title TEXT NOT NULL CHECK (length(trim(title)) > 0),
                  platform TEXT,
                  play_status TEXT NOT NULL,
                  created_at INTEGER NOT NULL,
                  updated_at INTEGER NOT NULL
                )
              ''');
              await db.execute(
                'CREATE INDEX idx_games_created_at ON games(created_at DESC)',
              );
            },
          ),
        );
        final legacyGame = Game.create(
          id: 'legacy-game-1',
          title: 'v1既存ゲーム',
          platform: 'Nintendo Switch',
          playStatus: PlayStatus.playing,
        );
        await v1Db.insert('games', legacyGame.toMap());
        await v1Db.close();

        // v2 AppDatabase で開いて移行を確認
        final v2Db = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: migrationDbPath,
        );
        final v2GameRepo = LocalGameRepository(database: v2Db);
        final v2EntryRepo = LocalAdventureEntryRepository(database: v2Db);

        final games = await v2GameRepo.getGames();
        expect(games.length, 1);
        expect(games.first.id, legacyGame.id);
        expect(games.first.title, 'v1既存ゲーム');
        expect(games.first.platform, 'Nintendo Switch');

        // 移行後のDBへ冒険記録を追加・取得できること
        final newEntry = AdventureEntry.create(
          id: 'migrated-entry-1',
          gameId: legacyGame.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '移行後の初記録',
        );
        await v2EntryRepo.saveEntry(newEntry);
        expect(await v2EntryRepo.getEntriesByGameId(legacyGame.id), [newEntry]);

        await v2Db.close();
      } finally {
        if (await migrationDir.exists()) {
          await migrationDir.delete(recursive: true);
        }
      }
    });

    test(
      'UT-M17: FR-M04 日付部分更新で時系列順が更新され、感想・次回メモ・作成日時・他記録が保持され、未存在IDはStateErrorになる',
      () async {
        final gameA = Game.create(id: 'game-a', title: 'ゲームA');
        final gameB = Game.create(id: 'game-b', title: 'ゲームB');
        await gameRepo.saveGame(gameA);
        await gameRepo.saveGame(gameB);

        final t1 = DateTime.fromMillisecondsSinceEpoch(1796100001000);
        final t2 = DateTime.fromMillisecondsSinceEpoch(1796100002000);
        final t3 = DateTime.fromMillisecondsSinceEpoch(1796100003000);

        final eOld = AdventureEntry.create(
          id: 'entry-old',
          gameId: gameA.id,
          playedOn: DateTime(2026, 11, 10),
          comment: '1行目\n2行目',
          nextTimeMemo: '次回メモ',
          now: t1,
        );
        final eNew = AdventureEntry.create(
          id: 'entry-new',
          gameId: gameA.id,
          playedOn: DateTime(2026, 11, 20),
          comment: '新しい記録',
          now: t2,
        );
        final eOtherGame = AdventureEntry.create(
          id: 'entry-other',
          gameId: gameB.id,
          playedOn: DateTime(2026, 11, 15),
          comment: '別ゲーム記録',
          now: t3,
        );

        await entryRepo.saveEntry(eOld);
        await entryRepo.saveEntry(eNew);
        await entryRepo.saveEntry(eOtherGame);

        // 初期順: eNew(11/20) -> eOld(11/10)
        final before = await entryRepo.getEntriesByGameId(gameA.id);
        expect(before.map((e) => e.id).toList(), ['entry-new', 'entry-old']);

        // eOld の日付を 2026-11-25 へ修正
        final updatedAt = DateTime.fromMillisecondsSinceEpoch(1796200000000);
        await entryRepo.updateEntryDate(
          entryId: eOld.id,
          playedOn: DateTime(2026, 11, 25, 18, 30),
          updatedAt: updatedAt,
        );

        final after = await entryRepo.getEntriesByGameId(gameA.id);
        expect(after.map((e) => e.id).toList(), ['entry-old', 'entry-new']);
        final updatedOld = after.first;
        expect(updatedOld.playedOn, DateTime(2026, 11, 25));
        expect(updatedOld.comment, '1行目\n2行目');
        expect(updatedOld.nextTimeMemo, '次回メモ');
        expect(updatedOld.createdAt, t1);
        expect(updatedOld.updatedAt, updatedAt);

        // 他記録・別ゲーム記録に影響がないこと
        expect(after.last, eNew);
        expect(await entryRepo.getEntriesByGameId(gameB.id), [eOtherGame]);

        // 空ID・未存在IDの異常系
        await expectLater(
          entryRepo.updateEntryDate(
            entryId: '   ',
            playedOn: DateTime(2026, 11, 26),
            updatedAt: updatedAt,
          ),
          throwsArgumentError,
        );
        await expectLater(
          entryRepo.updateEntryDate(
            entryId: 'missing-entry-id',
            playedOn: DateTime(2026, 11, 26),
            updatedAt: updatedAt,
          ),
          throwsStateError,
        );
      },
    );

    test(
      'UT-M19: 基本再開カード向け直近次回メモ参照（最新メモ・未入力スキップ・全角空白DB防御・0件null・別ゲーム非混入・日付修正追従）',
      () async {
        final gameA = Game.create(id: 'game-memo-a', title: 'メモありゲーム');
        final gameB = Game.create(id: 'game-memo-b', title: '別ゲーム');
        final gameEmpty = Game.create(id: 'game-memo-empty', title: '未登録ゲーム');
        await gameRepo.saveGame(gameA);
        await gameRepo.saveGame(gameB);
        await gameRepo.saveGame(gameEmpty);

        // 1. 記録0件のゲームは null（架空の予定を返さない）
        expect(
          await entryRepo.getLatestEntryWithNextTimeMemo(gameEmpty.id),
          isNull,
        );

        // 2. メモ未入力の記録しかないゲームも null
        final noMemoOnly = AdventureEntry.create(
          id: 'e-empty-only',
          gameId: gameEmpty.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '感想のみ',
          nextTimeMemo: null,
        );
        await entryRepo.saveEntry(noMemoOnly);
        expect(
          await entryRepo.getLatestEntryWithNextTimeMemo(gameEmpty.id),
          isNull,
        );

        // 3. ゲームA: 古い記録（メモあり）、中間記録（メモあり）、最新記録（メモ未入力）
        final olderMemo = AdventureEntry.create(
          id: 'e-a-1',
          gameId: gameA.id,
          playedOn: DateTime(2026, 11, 10),
          nextTimeMemo: '古いメモ: 東の洞窟を探索',
          now: DateTime(2026, 11, 10, 12, 0),
        );
        final midMemo = AdventureEntry.create(
          id: 'e-a-2',
          gameId: gameA.id,
          playedOn: DateTime(2026, 11, 15),
          nextTimeMemo: '直近メモ:\nボス前の装備確認',
          now: DateTime(2026, 11, 15, 12, 0),
        );
        final latestNoMemo = AdventureEntry.create(
          id: 'e-a-3',
          gameId: gameA.id,
          playedOn: DateTime(2026, 11, 20),
          comment: '今日は散歩だけ',
          nextTimeMemo: null,
          now: DateTime(2026, 11, 20, 12, 0),
        );
        final otherGameMemo = AdventureEntry.create(
          id: 'e-b-1',
          gameId: gameB.id,
          playedOn: DateTime(2026, 12, 2),
          nextTimeMemo: 'ゲームBのメモ（ゲームAに混入しない）',
          now: DateTime(2026, 12, 2, 12, 0),
        );
        await entryRepo.saveEntry(olderMemo);
        await entryRepo.saveEntry(midMemo);
        await entryRepo.saveEntry(latestNoMemo);
        await entryRepo.saveEntry(otherGameMemo);

        // 最新記録はメモ未入力だが、直近の有効メモ（midMemo）を参照できる
        final latestA = await entryRepo.getLatestEntryWithNextTimeMemo(
          gameA.id,
        );
        expect(latestA, isNotNull);
        expect(latestA!.id, midMemo.id);
        expect(latestA.nextTimeMemo, '直近メモ:\nボス前の装備確認');

        // 4. DR-TMGR-97-01 回帰: DBへ全角スペース・改行のみの文字列が直接混入しても次点の有効メモを取得
        final db = await appDatabase.open();
        await db.insert('adventure_entries', {
          'id': 'e-a-whitespace-raw',
          'game_id': gameA.id,
          'played_on': '2026-11-25',
          'comment': null,
          'next_time_memo': '\u3000\n\u3000',
          'created_at': DateTime(2026, 11, 25, 12, 0).millisecondsSinceEpoch,
          'updated_at': DateTime(2026, 11, 25, 12, 0).millisecondsSinceEpoch,
        });
        final latestAfterRawWhitespace = await entryRepo
            .getLatestEntryWithNextTimeMemo(gameA.id);
        expect(latestAfterRawWhitespace, isNotNull);
        expect(latestAfterRawWhitespace!.id, midMemo.id);

        // 5. 日付修正で olderMemo を最新日付へ変更すると、直近次回メモが olderMemo に追従する
        await entryRepo.updateEntryDate(
          entryId: olderMemo.id,
          playedOn: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 2, 10, 0),
        );
        final latestAfterDateUpdate = await entryRepo
            .getLatestEntryWithNextTimeMemo(gameA.id);
        expect(latestAfterDateUpdate, isNotNull);
        expect(latestAfterDateUpdate!.id, olderMemo.id);
        expect(latestAfterDateUpdate.nextTimeMemo, '古いメモ: 東の洞窟を探索');

        // 6. 別ゲームには混入しない
        final latestB = await entryRepo.getLatestEntryWithNextTimeMemo(
          gameB.id,
        );
        expect(latestB?.id, otherGameMemo.id);
        expect(
          await entryRepo.getLatestEntryWithNextTimeMemo(gameEmpty.id),
          isNull,
        );
      },
    );

    test('UT-M21: SQLite 編集更新・単一記録削除・未存在ID・他記録保護・次回メモ参照追従', () async {
      final gameA = Game.create(id: 'game-edit-a', title: '編集削除対象ゲーム');
      final gameB = Game.create(id: 'game-edit-b', title: '保護対象ゲームB');
      await gameRepo.saveGame(gameA);
      await gameRepo.saveGame(gameB);

      final asset1 = MediaAsset.create(
        id: 'm-edit-1',
        entryId: 'e-edit-a1',
        originalPath: 'media/original/m-edit-1.png',
        mimeType: 'image/png',
        fileSizeBytes: 100,
        sortOrder: 0,
      );
      final asset2 = MediaAsset.create(
        id: 'm-edit-2',
        entryId: 'e-edit-a1',
        originalPath: 'media/original/m-edit-2.jpg',
        mimeType: 'image/jpeg',
        fileSizeBytes: 200,
        sortOrder: 1,
      );
      final entryA1 = AdventureEntry.create(
        id: 'e-edit-a1',
        gameId: gameA.id,
        playedOn: DateTime(2026, 12, 1),
        comment: '初期感想',
        nextTimeMemo: '初期次回メモ',
        mediaAssets: [asset1, asset2],
        now: DateTime(2026, 12, 1, 10, 0),
      );
      final entryA2 = AdventureEntry.create(
        id: 'e-edit-a2',
        gameId: gameA.id,
        playedOn: DateTime(2026, 11, 20),
        comment: '別記録A2',
        nextTimeMemo: '過去記録の次回メモ',
        now: DateTime(2026, 11, 20, 10, 0),
      );
      final entryB1 = AdventureEntry.create(
        id: 'e-edit-b1',
        gameId: gameB.id,
        playedOn: DateTime(2026, 12, 2),
        comment: '別ゲームBの記録',
        nextTimeMemo: '別ゲームBの次回メモ',
        now: DateTime(2026, 12, 2, 10, 0),
      );
      await entryRepo.saveEntry(entryA1);
      await entryRepo.saveEntry(entryA2);
      await entryRepo.saveEntry(entryB1);

      // 1. 編集更新: asset1 を外し、asset2 を sortOrder=0 に再採番し asset3 を追加
      final asset3 = MediaAsset.create(
        id: 'm-edit-3',
        entryId: entryA1.id,
        originalPath: 'media/original/m-edit-3.webp',
        mimeType: 'image/webp',
        fileSizeBytes: 300,
        sortOrder: 1,
      );
      final updatedA1 = entryA1.copyWithUpdate(
        playedOn: DateTime(2026, 12, 5),
        comment: '編集後の感想\n2行目',
        nextTimeMemo: '編集後の次回メモ',
        mediaAssets: [asset2.copyWith(sortOrder: 0), asset3],
        now: DateTime(2026, 12, 8, 12, 0),
      );
      await entryRepo.updateEntry(updatedA1);

      final afterEdit = await entryRepo.getEntriesByGameId(gameA.id);
      expect(afterEdit.length, 2);
      expect(afterEdit.first.id, entryA1.id);
      expect(afterEdit.first.playedOn, DateTime(2026, 12, 5));
      expect(afterEdit.first.comment, '編集後の感想\n2行目');
      expect(afterEdit.first.nextTimeMemo, '編集後の次回メモ');
      expect(afterEdit.first.mediaAssets.map((m) => m.id).toList(), [
        'm-edit-2',
        'm-edit-3',
      ]);
      expect(afterEdit.first.mediaAssets.map((m) => m.sortOrder).toList(), [
        0,
        1,
      ]);

      // 基本再開カード参照IF（CR-M05-01 含め mediaAssets 順序も検証）
      final latestMemo = await entryRepo.getLatestEntryWithNextTimeMemo(
        gameA.id,
      );
      expect(latestMemo?.id, entryA1.id);
      expect(latestMemo?.nextTimeMemo, '編集後の次回メモ');
      expect(latestMemo?.mediaAssets.map((m) => m.id).toList(), [
        'm-edit-2',
        'm-edit-3',
      ]);

      // 2. 次回メモを空欄クリアして更新すると、過去記録 entryA2 のメモへ追従する
      final clearedMemoA1 = updatedA1.copyWithUpdate(
        playedOn: DateTime(2026, 12, 5),
        comment: 'メモをクリアした感想',
        nextTimeMemo: null,
        mediaAssets: updatedA1.mediaAssets,
        now: DateTime(2026, 12, 8, 12, 5),
      );
      await entryRepo.updateEntry(clearedMemoA1);
      final afterClear = await entryRepo.getLatestEntryWithNextTimeMemo(
        gameA.id,
      );
      expect(afterClear?.id, entryA2.id);
      expect(afterClear?.nextTimeMemo, '過去記録の次回メモ');

      // 3. 未存在IDおよびクロスゲーム（別gameId）への updateEntry / deleteEntry は StateError（SEC-M06-02）
      final missingEntry = AdventureEntry.create(
        id: 'missing-id',
        gameId: gameA.id,
        playedOn: DateTime(2026, 12, 8),
      );
      await expectLater(entryRepo.updateEntry(missingEntry), throwsStateError);
      await expectLater(
        entryRepo.deleteEntry(gameId: gameA.id, entryId: 'missing-id'),
        throwsStateError,
      );
      final crossGameTamper = AdventureEntry(
        id: entryA1.id,
        gameId: gameB.id,
        playedOn: DateTime(2026, 12, 8),
        comment: '不正書き換え',
        mediaAssets: const [],
        createdAt: entryA1.createdAt,
        updatedAt: DateTime(2026, 12, 8, 12, 10),
      );
      await expectLater(
        entryRepo.updateEntry(crossGameTamper),
        throwsStateError,
      );
      await expectLater(
        entryRepo.deleteEntry(gameId: gameB.id, entryId: entryA1.id),
        throwsStateError,
      );
      final intactA1 = (await entryRepo.getEntriesByGameId(
        gameA.id,
      )).firstWhere((e) => e.id == entryA1.id);
      expect(intactA1.comment, 'メモをクリアした感想');
      expect(intactA1.mediaAssets.length, 2);

      // 4. 単一記録削除: entryA2 のみ削除すると entryA1 と gameB の記録は維持され、次回メモは null
      await entryRepo.deleteEntry(gameId: gameA.id, entryId: entryA2.id);
      final afterDeleteA2 = await entryRepo.getEntriesByGameId(gameA.id);
      expect(afterDeleteA2.map((e) => e.id).toList(), [entryA1.id]);
      expect(await entryRepo.getLatestEntryWithNextTimeMemo(gameA.id), isNull);
      expect(await entryRepo.getEntriesByGameId(gameB.id), [entryB1]);
    });

    test(
      'UT-M24: FR-M07 SQLite 任意項目全省略 NULL 永続化・編集全クリア管理コピー削除・再開カード参照維持・必須制約',
      () async {
        const pngBytes = <int>[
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

        final storageDir = Directory(p.join(tempDir.path, 'app_storage'))
          ..createSync();
        final sourceDir = Directory(p.join(tempDir.path, 'external_src'))
          ..createSync();
        final srcFile1 = File(p.join(sourceDir.path, 'src1.png'))
          ..writeAsBytesSync(pngBytes, flush: true);
        final srcFile2 = File(p.join(sourceDir.path, 'src2.png'))
          ..writeAsBytesSync(pngBytes, flush: true);

        final storage = LocalMediaStorageService(
          rootDirectoryProvider: () async => storageDir,
        );
        final managedRepo = LocalAdventureEntryRepository(
          database: appDatabase,
          mediaStorageService: storage,
        );
        final controller = AdventureRecordController(
          repository: managedRepo,
          mediaStorageService: storage,
        );

        final gameA = Game.create(id: 'game-m24-a', title: '任意省略対象ゲーム');
        final gameB = Game.create(id: 'game-m24-b', title: '別ゲーム保護対象');
        final gameDateOnly = Game.create(
          id: 'game-m24-dateonly',
          title: '日付のみ専用ゲーム',
        );
        await gameRepo.saveGame(gameA);
        await gameRepo.saveGame(gameB);
        await gameRepo.saveGame(gameDateOnly);

        // 過去メモ・写真付き記録（保護対象）
        final pastWithMemo = (await controller.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '過去の感想',
          nextTimeMemo: '過去の次回メモ',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: srcFile1.path,
              displayName: 'src1.png',
            ),
          ],
        ))!;
        final protectedCopyAbs = (await storage.resolveManagedFilePath(
          pastWithMemo.mediaAssets.first.originalPath,
        ))!;

        // 編集全クリア対象の写真・感想・次回メモ付き記録
        final clearTarget = (await controller.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 10),
          comment: '消去対象の感想',
          nextTimeMemo: '消去対象の次回メモ',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: srcFile2.path,
              displayName: 'src2.png',
            ),
          ],
        ))!;
        final removedCopyAbs = (await storage.resolveManagedFilePath(
          clearTarget.mediaAssets.first.originalPath,
        ))!;

        // 別ゲーム記録
        final entryB = (await controller.createEntry(
          gameId: gameB.id,
          playedOn: DateTime(2026, 12, 12),
          comment: '別ゲーム感想',
          nextTimeMemo: '別ゲームメモ',
        ))!;

        // 1. 同一ゲーム同日に「全未入力」と「空白・改行のみ」の日付のみ記録を2件作成
        final dateOnly1 = (await controller.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 19),
        ))!;
        final dateOnly2 = (await controller.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 19),
          comment: ' \u3000\r\n ',
          nextTimeMemo: '\t\n',
        ))!;

        expect(dateOnly1.isDateOnly, isTrue);
        expect(dateOnly2.isDateOnly, isTrue);

        // SQLite 生行で NULL・media_assets 0 件を確認
        final rawDb = await appDatabase.open();
        for (final id in [dateOnly1.id, dateOnly2.id]) {
          final rows = await rawDb.query(
            'adventure_entries',
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.length, 1);
          expect(rows.first['comment'], isNull);
          expect(rows.first['next_time_memo'], isNull);
          final mediaRows = await rawDb.query(
            'media_assets',
            where: 'entry_id = ?',
            whereArgs: [id],
          );
          expect(mediaRows, isEmpty);
        }

        // 2. 既存記録を編集全クリア → DB コミット後に当該旧コピーのみ削除、他コピー・元画像保護
        final cleared = await controller.updateEntry(
          originalEntry: clearTarget,
          playedOn: DateTime(2026, 12, 10),
          comment: '  ',
          nextTimeMemo: '',
          keptExistingAssets: const [],
        );
        expect(cleared, isNotNull);
        expect(cleared!.isDateOnly, isTrue);
        expect(File(removedCopyAbs).existsSync(), isFalse);
        expect(File(protectedCopyAbs).existsSync(), isTrue);
        expect(srcFile1.existsSync(), isTrue);
        expect(srcFile2.existsSync(), isTrue);
        expect(srcFile2.readAsBytesSync(), pngBytes);

        // 3. 基本再開カード参照IF: 最新日付に日付のみ記録があっても過去の直近有効メモを維持
        final latestMemoA = await managedRepo.getLatestEntryWithNextTimeMemo(
          gameA.id,
        );
        expect(latestMemoA?.id, pastWithMemo.id);
        expect(latestMemoA?.nextTimeMemo, '過去の次回メモ');
        expect(
          controller.latestNextTimeMemoEntryForGame(gameA.id)?.id,
          pastWithMemo.id,
        );

        // 日付のみ記録だけのゲームでは null（架空の予定を補完しない）
        final dateOnlySolo = (await controller.createEntry(
          gameId: gameDateOnly.id,
          playedOn: DateTime(2026, 12, 19),
        ))!;
        expect(dateOnlySolo.isDateOnly, isTrue);
        expect(
          await managedRepo.getLatestEntryWithNextTimeMemo(gameDateOnly.id),
          isNull,
        );
        expect(
          controller.latestNextTimeMemoEntryForGame(gameDateOnly.id),
          isNull,
        );

        // 4. 必須項目制約: 空 gameId / 削除済み・未存在 gameId は拒否され既存データ無傷
        final emptyGameResult = await controller.createEntry(
          gameId: '   ',
          playedOn: DateTime(2026, 12, 19),
        );
        expect(emptyGameResult, isNull);
        expect(controller.saveErrorMessage, '対象のゲームが指定されていません');

        final missingGameResult = await controller.createEntry(
          gameId: 'non-existent-game',
          playedOn: DateTime(2026, 12, 19),
        );
        expect(missingGameResult, isNull);
        expect(controller.saveErrorMessage, '対象のゲームが見つからないため保存できませんでした');

        // 5. DB 再オープン後も件数・順序・NULL・別ゲーム非混入が完全復元される
        await appDatabase.close();
        final reopenedDb = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        final reopenedRepo = LocalAdventureEntryRepository(
          database: reopenedDb,
          mediaStorageService: storage,
        );
        try {
          final restoredA = await reopenedRepo.getEntriesByGameId(gameA.id);
          expect(restoredA.length, 4);
          expect(
            restoredA.where((e) => e.isDateOnly).map((e) => e.id).toSet(),
            {dateOnly1.id, dateOnly2.id, clearTarget.id},
          );
          final restoredB = await reopenedRepo.getEntriesByGameId(gameB.id);
          expect(restoredB.map((e) => e.id).toList(), [entryB.id]);
        } finally {
          await reopenedDb.close();
        }
      },
    );
  });
}
