import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/domain/game.dart';

void main() {
  sqfliteFfiInit();
  group('LocalGameRepository Tests', () {
    LocalGameRepository open([String path = inMemoryDatabasePath]) {
      final repository = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: path,
      );
      addTearDown(repository.close);
      return repository;
    }

    test('UT-05: 登録前（0件）の getGames() は空リストを返す', () async {
      final repository = open();
      final games = await repository.getGames();
      expect(games, isEmpty);
    });

    test('UT-04: ゲームを保存し、getGames() で同じ内容を取得できる（再表示確認）', () async {
      final repository = open();
      final now = DateTime.now();
      final game = Game(
        id: 'game-101',
        title: 'エルデンリング',
        platform: 'PS5',
        playStatus: PlayStatus.playing,
        createdAt: now,
        updatedAt: now,
      );

      await repository.saveGame(game);
      final games = await repository.getGames();

      expect(games.length, 1);
      expect(games.first.id, 'game-101');
      expect(games.first.title, 'エルデンリング');
      expect(games.first.platform, 'PS5');
      expect(games.first.playStatus, PlayStatus.playing);

      final fetched = await repository.getGameById('game-101');
      expect(fetched, isNotNull);
      expect(fetched!.title, 'エルデンリング');
    });

    test('UT-06: 新規ゲームを追加しても既存ゲームが失われない', () async {
      final repository = open();
      final game1 = Game.create(id: '1', title: 'ゲーム1');
      final game2 = Game.create(id: '2', title: 'ゲーム2');

      await repository.saveGame(game1);
      var games = await repository.getGames();
      expect(games.length, 1);

      await repository.saveGame(game2);
      games = await repository.getGames();
      expect(games.length, 2);
      expect(games.map((g) => g.id), containsAll(['1', '2']));
    });

    test('ファイル永続化の検証: 再インスタンス化後もデータが復元される', () async {
      final tempDir = Directory.systemTemp.createTempSync('repo_test_');
      addTearDown(() => tempDir.delete(recursive: true));
      final path = '${tempDir.path}/test_games.db';

      final repo1 = open(path);
      final game = Game.create(id: 'persist-1', title: '永続化テストゲーム');
      await repo1.saveGame(game);
      await repo1.close();

      // 新しいインスタンスで同じファイルを読み込み
      final repo2 = open(path);
      final loaded = await repo2.getGames();

      expect(loaded.length, 1);
      expect(loaded.first.id, 'persist-1');
      expect(loaded.first.title, '永続化テストゲーム');
    });

    test('制約違反で保存が失敗しても、再オープン後に確定済みデータを保持する', () async {
      final tempDir = Directory.systemTemp.createTempSync('repo_test_');
      addTearDown(() => tempDir.delete(recursive: true));
      final path = '${tempDir.path}/games.db';
      final repository = open(path);
      await repository.saveGame(Game.create(id: '1', title: '確定データ'));
      await expectLater(
        repository.saveGame(Game.create(id: '1', title: '上書き不可')),
        throwsA(isA<DatabaseException>()),
      );
      await repository.close();
      final restored = await open(path).getGames();
      expect(restored.single.title, '確定データ');
    });

    test(
      'UT-08: updateGame でプラットフォームを変更・空欄クリアでき、再オープン後も保持され他レコードは維持される',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('repo_update_');
        addTearDown(() => tempDir.delete(recursive: true));
        final path = '${tempDir.path}/games.db';

        final createdAt = DateTime(2026, 11, 29, 10, 0);
        final repo1 = open(path);
        final target = Game.create(
          id: 'game-target',
          title: '対象ゲーム',
          platform: 'Nintendo Switch',
          playStatus: PlayStatus.playing,
          createdAt: createdAt,
          updatedAt: createdAt,
        );
        final other = Game.create(
          id: 'game-other',
          title: '別ゲーム',
          platform: 'PS5',
          createdAt: DateTime(2026, 11, 29, 11, 0),
        );
        await repo1.saveGame(target);
        await repo1.saveGame(other);

        final updated = target.copyWithUpdate(
          title: target.title,
          platform: 'Steam',
          playStatus: target.playStatus,
          updatedAt: DateTime(2026, 11, 30, 10, 0),
        );
        await repo1.updateGame(updated);
        await repo1.close();

        final repo2 = open(path);
        final reloadedTarget = await repo2.getGameById('game-target');
        final reloadedOther = await repo2.getGameById('game-other');
        expect(reloadedTarget, isNotNull);
        expect(reloadedTarget!.platform, 'Steam');
        expect(reloadedTarget.createdAt, createdAt);
        expect(reloadedOther?.platform, 'PS5');

        final cleared = reloadedTarget.copyWithUpdate(
          title: reloadedTarget.title,
          platform: '',
        );
        await repo2.updateGame(cleared);
        await repo2.close();

        final repo3 = open(path);
        final reloadedCleared = await repo3.getGameById('game-target');
        expect(reloadedCleared?.platform, isNull);
        expect((await repo3.getGames()).length, 2);
      },
    );

    test('UT-09: 存在しないIDの updateGame は例外をスローし既存データを変更しない', () async {
      final repository = open();
      final existing = Game.create(
        id: 'existing-1',
        title: '既存ゲーム',
        platform: 'Switch',
      );
      await repository.saveGame(existing);

      final missing = Game.create(
        id: 'missing-id',
        title: '存在しないゲーム',
        platform: 'PC',
      );
      await expectLater(repository.updateGame(missing), throwsStateError);

      final games = await repository.getGames();
      expect(games.length, 1);
      expect(games.single.id, 'existing-1');
      expect(games.single.platform, 'Switch');
    });

    test(
      'UT-11: 5つのプレイ状態すべてをSQLite更新・再オープン復元でき、既存タイトル・プラットフォーム・他ゲームが保持される',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('repo_status_');
        addTearDown(() => tempDir.delete(recursive: true));
        final path = '${tempDir.path}/games.db';

        final createdAt = DateTime(2026, 12, 1, 0, 0);
        var current = Game.create(
          id: 'status-target',
          title: '状態遷移対象ゲーム',
          platform: 'Nintendo Switch',
          playStatus: PlayStatus.notStarted,
          createdAt: createdAt,
          updatedAt: createdAt,
        );
        final other = Game.create(
          id: 'status-other',
          title: '保持される別ゲーム',
          platform: 'PS5',
          playStatus: PlayStatus.completed,
        );

        final initRepo = open(path);
        await initRepo.saveGame(current);
        await initRepo.saveGame(other);
        await initRepo.close();

        for (final nextStatus in [
          PlayStatus.playing,
          PlayStatus.paused,
          PlayStatus.completed,
          PlayStatus.abandoned,
          PlayStatus.notStarted,
        ]) {
          final repoWrite = open(path);
          current = current.copyWithUpdate(
            title: current.title,
            platform: current.platform,
            playStatus: nextStatus,
          );
          await repoWrite.updateGame(current);
          await repoWrite.close();

          final repoRead = open(path);
          final restored = await repoRead.getGameById('status-target');
          final restoredOther = await repoRead.getGameById('status-other');
          expect(restored, isNotNull);
          expect(restored!.playStatus, nextStatus);
          expect(restored.title, '状態遷移対象ゲーム');
          expect(restored.platform, 'Nintendo Switch');
          expect(restored.createdAt, createdAt);
          expect(restoredOther!.playStatus, PlayStatus.completed);
          expect(restoredOther.title, '保持される別ゲーム');
          await repoRead.close();
        }
      },
    );

    test(
      'UT-14: deleteGame で指定IDのゲームを物理削除でき、再オープン後も削除済みで他ゲームが保持され、未存在IDは例外となる',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('repo_delete_');
        addTearDown(() => tempDir.delete(recursive: true));
        final path = '${tempDir.path}/games.db';

        final target = Game.create(
          id: 'del-target',
          title: '削除対象ゲーム',
          platform: 'PS5',
          playStatus: PlayStatus.playing,
        );
        final other = Game.create(
          id: 'del-other',
          title: '保持される別ゲーム',
          platform: 'Nintendo Switch',
          playStatus: PlayStatus.paused,
        );

        final repo1 = open(path);
        await repo1.saveGame(target);
        await repo1.saveGame(other);

        // 未存在IDの削除は StateError となり他レコードに影響しない
        await expectLater(
          repo1.deleteGame('non-existent-id'),
          throwsA(isA<StateError>()),
        );
        expect((await repo1.getGames()).length, 2);

        // 対象IDのみ物理削除される
        await repo1.deleteGame('del-target');
        await repo1.close();

        // 再オープン後も削除済みであり他ゲームは保持されている
        final repo2 = open(path);
        final remaining = await repo2.getGames();
        expect(remaining.length, 1);
        expect(remaining.single.id, 'del-other');
        expect(remaining.single.title, '保持される別ゲーム');
        expect(await repo2.getGameById('del-target'), isNull);
      },
    );
  });
}
