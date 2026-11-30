import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/game_library/domain/game.dart';

void main() {
  group('Game Domain Model Tests', () {
    test('UT-01: title が空文字または空白のみの場合は ArgumentError をスローする', () {
      expect(() => Game.create(id: '1', title: ''), throwsArgumentError);
      expect(() => Game.create(id: '2', title: '   '), throwsArgumentError);
    });

    test('UT-02: 有効な title が与えられた場合、前後の空白がトリムされて正常に生成される', () {
      final game = Game.create(
        id: 'game-1',
        title: '  ゼルダの伝説 ティアーズ オブ ザ キングダム  ',
        platform: ' Nintendo Switch ',
      );

      expect(game.id, 'game-1');
      expect(game.title, 'ゼルダの伝説 ティアーズ オブ ザ キングダム');
      expect(game.platform, 'Nintendo Switch');
    });

    test('UT-03: playStatus の指定がない場合、初期値は notStarted (未プレイ) となる', () {
      final game = Game.create(id: 'game-2', title: 'スーパーマリオオデッセイ');

      expect(game.playStatus, PlayStatus.notStarted);
      expect(game.playStatus.displayName, '未プレイ');
    });
  });
}
