import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/domain/game.dart';

void main() {
  group('LocalGameRepository Tests', () {
    test('UT-05: 登録前（0件）の getGames() は空リストを返す', () async {
      final repository = LocalGameRepository();
      final games = await repository.getGames();
      expect(games, isEmpty);
    });

    test('UT-04: ゲームを保存し、getGames() で同じ内容を取得できる（再表示確認）', () async {
      final repository = LocalGameRepository();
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
      final repository = LocalGameRepository();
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
      final file = File('${tempDir.path}/test_games.json');

      try {
        final repo1 = LocalGameRepository(storageFile: file);
        final game = Game.create(id: 'persist-1', title: '永続化テストゲーム');
        await repo1.saveGame(game);

        // 新しいインスタンスで同じファイルを読み込み
        final repo2 = LocalGameRepository(storageFile: file);
        final loaded = await repo2.getGames();

        expect(loaded.length, 1);
        expect(loaded.first.id, 'persist-1');
        expect(loaded.first.title, '永続化テストゲーム');
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}
