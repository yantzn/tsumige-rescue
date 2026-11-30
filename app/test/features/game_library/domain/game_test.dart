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

    test(
      'UT-07: copyWithUpdate は id と createdAt を保持してプラットフォームを更新・トリム・空欄クリアできる',
      () {
        final createdAt = DateTime(2026, 11, 29, 9, 0);
        final original = Game.create(
          id: 'game-3',
          title: 'クロノ・トリガー',
          platform: 'SFC',
          playStatus: PlayStatus.playing,
          createdAt: createdAt,
          updatedAt: createdAt,
        );

        final updatedAt = DateTime(2026, 11, 30, 12, 0);
        final updated = original.copyWithUpdate(
          title: ' クロノ・トリガー ',
          platform: '  Steam  ',
          playStatus: PlayStatus.completed,
          updatedAt: updatedAt,
        );

        expect(updated.id, original.id);
        expect(updated.createdAt, createdAt);
        expect(updated.updatedAt, updatedAt);
        expect(updated.title, 'クロノ・トリガー');
        expect(updated.platform, 'Steam');
        expect(updated.playStatus, PlayStatus.completed);

        final cleared = updated.copyWithUpdate(
          title: 'クロノ・トリガー',
          platform: '   ',
        );
        expect(cleared.platform, isNull);

        expect(
          () => original.copyWithUpdate(title: '   ', platform: 'PS5'),
          throwsArgumentError,
        );
      },
    );

    test('UT-10: PlayStatus の5状態表示名・fromString（旧表記互換および未知値フォールバック）が正しい', () {
      expect(PlayStatus.values.map((s) => s.displayName).toList(), [
        '未プレイ',
        'プレイ中',
        '中断中',
        'クリア済み',
        '終了／断念',
      ]);
      for (final status in PlayStatus.values) {
        expect(PlayStatus.fromString(status.name), status);
        expect(PlayStatus.fromString(status.displayName), status);
      }
      // 旧表記の後方互換
      expect(PlayStatus.fromString('終了・断念'), PlayStatus.abandoned);
      // 未知値のフォールバック
      expect(PlayStatus.fromString('unknown_status'), PlayStatus.notStarted);
    });

    test(
      'UT-10: PlayStatus の5状態表示名・fromString（旧表記互換および未知値フォールバック）が正しい',
      () {
        expect(PlayStatus.values.map((s) => s.displayName).toList(), [
          '未プレイ',
          'プレイ中',
          '中断中',
          'クリア済み',
          '終了／断念',
        ]);
        for (final status in PlayStatus.values) {
          expect(PlayStatus.fromString(status.name), status);
          expect(PlayStatus.fromString(status.displayName), status);
        }
        // 旧表記の後方互換
        expect(PlayStatus.fromString('終了・断念'), PlayStatus.abandoned);
        // 未知値のフォールバック
        expect(PlayStatus.fromString('unknown_status'), PlayStatus.notStarted);
      },
    );
  });
}
