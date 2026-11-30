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
  });
}
