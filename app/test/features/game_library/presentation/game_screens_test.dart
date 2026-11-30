import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:app/features/game_library/domain/game_repository.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/features/game_library/presentation/game_detail_screen.dart';
import 'package:app/features/game_library/presentation/game_form_screen.dart';
import 'package:app/features/game_library/presentation/game_shelf_screen.dart';

class _MemoryGameRepository implements GameRepository {
  final _games = <String, Game>{};

  @override
  Future<List<Game>> getGames() async =>
      _games.values.toList().reversed.toList();

  @override
  Future<Game?> getGameById(String id) async => _games[id];

  @override
  Future<void> saveGame(Game game) async {
    _games[game.id] = game;
  }
}

void main() {
  group('Game Library UI Widget Tests', () {
    late _MemoryGameRepository repository;
    late GameController controller;

    setUp(() {
      repository = _MemoryGameRepository();
      controller = GameController(repository: repository);
    });

    testWidgets('WT-01: 初期状態（ゲーム0件）で空状態メッセージが表示される', (tester) async {
      await controller.loadGames();

      await tester.pumpWidget(
        MaterialApp(home: GameShelfScreen(controller: controller)),
      );

      expect(find.byKey(const Key('empty_shelf_message')), findsOneWidget);
      expect(find.text('ゲームが登録されていません'), findsOneWidget);
    });

    testWidgets('WT-02: 追加ボタン（FAB）が表示され、タップで登録画面へ遷移する', (tester) async {
      await controller.loadGames();

      await tester.pumpWidget(
        MaterialApp(home: GameShelfScreen(controller: controller)),
      );

      final fab = find.byKey(const Key('add_game_fab'));
      expect(fab, findsOneWidget);

      await tester.tap(fab);
      await tester.pumpAndSettle();

      expect(find.text('ゲーム登録'), findsOneWidget);
      expect(find.byKey(const Key('game_title_input')), findsOneWidget);
    });

    testWidgets('WT-03: タイトル未入力で保存ボタンを押すとバリデーションエラーが表示され遷移しない', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: GameFormScreen(controller: controller)),
      );

      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('タイトルを入力してください'), findsOneWidget);
      expect(controller.games, isEmpty);
    });

    testWidgets('WT-04: タイトルを入力して保存ボタンを押すと登録が完了し詳細画面へ遷移する', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: GameFormScreen(controller: controller)),
      );

      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        'ドラゴンクエストXI',
      );
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'Nintendo Switch',
      );

      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      // 詳細画面に遷移していることを確認
      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('ドラゴンクエストXI'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsOneWidget);
      expect(find.text('未プレイ'), findsOneWidget);

      // リポジトリにも1件保存されていることを確認
      expect(controller.games.length, 1);
      expect(controller.games.first.title, 'ドラゴンクエストXI');
    });

    testWidgets('WT-05: SC-05 ゲーム詳細画面に対象ゲームの情報が正しく表示される', (tester) async {
      final game = Game(
        id: 'test-detail-game',
        title: 'ファイナルファンタジーVII リバース',
        platform: 'PS5',
        playStatus: PlayStatus.playing,
        createdAt: DateTime(2026, 11, 29, 10, 0),
        updatedAt: DateTime(2026, 11, 29, 10, 0),
      );

      await tester.pumpWidget(MaterialApp(home: GameDetailScreen(game: game)));

      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('ファイナルファンタジーVII リバース'), findsOneWidget);
      expect(find.text('PS5'), findsOneWidget);
      expect(find.text('プレイ中'), findsOneWidget);
      expect(find.text('2026/11/29 10:00'), findsOneWidget);
    });
  });
}
