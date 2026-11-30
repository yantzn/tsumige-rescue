import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/app/theme/antique_book_theme.dart';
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

  @override
  Future<void> updateGame(Game game) async {
    if (!_games.containsKey(game.id)) {
      throw StateError('更新対象が存在しません: ${game.id}');
    }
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
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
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
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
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

    testWidgets('WT-06: SC-04基準の古書調テーマ・構成・タップ領域・エラー表示スタイルが手動登録画面に適用される', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameFormScreen(controller: controller),
        ),
      );

      final context = tester.element(find.byType(GameFormScreen));
      final theme = Theme.of(context);
      expect(
        theme.scaffoldBackgroundColor,
        AntiqueBookColors.parchmentBackground,
      );
      expect(theme.appBarTheme.backgroundColor, AntiqueBookColors.paperSurface);
      expect(theme.colorScheme.primary, AntiqueBookColors.leatherPrimary);
      expect(theme.colorScheme.error, AntiqueBookColors.crimsonError);

      // SC-04 準拠のヘッダー・導入見出し・案内文・リボン・表紙枠・外部ラベル
      expect(find.text('SC-04'), findsOneWidget);
      expect(find.text('新しいゲームを登録'), findsOneWidget);
      expect(find.text('あなたのゲーム棚に、一冊を加えよう。'), findsOneWidget);
      expect(find.text('ゲームの登録'), findsOneWidget);
      expect(find.text('タイトル（必須）'), findsOneWidget);
      expect(find.text('プラットフォーム'), findsOneWidget);
      expect(find.text('プレイ状態'), findsOneWidget);

      final coverFrame = find.byKey(const Key('game_form_cover_placeholder'));
      expect(coverFrame, findsOneWidget);
      expect(tester.getSize(coverFrame), const Size(204, 204));

      final backButtonFinder = find.byKey(const Key('game_form_back_button'));
      expect(backButtonFinder, findsOneWidget);
      expect(find.byTooltip('戻る'), findsOneWidget);
      expect(tester.getSize(backButtonFinder).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(backButtonFinder).height, greaterThanOrEqualTo(48));

      final saveButtonFinder = find.byKey(const Key('game_form_save_button'));
      final cancelButtonFinder = find.byKey(
        const Key('game_form_cancel_button'),
      );
      final titleInputFinder = find.byKey(const Key('game_title_input'));

      expect(tester.getSize(saveButtonFinder).height, greaterThanOrEqualTo(48));
      expect(
        tester.getSize(cancelButtonFinder).height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.getSize(titleInputFinder).height, greaterThanOrEqualTo(52));

      final resolvedSaveBg = theme.elevatedButtonTheme.style?.backgroundColor
          ?.resolve(<WidgetState>{});
      expect(resolvedSaveBg, AntiqueBookColors.leatherPrimary);

      await tester.ensureVisible(saveButtonFinder);
      await tester.tap(saveButtonFinder);
      await tester.pumpAndSettle();

      final errorText = tester.widget<Text>(find.text('タイトルを入力してください'));
      expect(errorText.style?.color, AntiqueBookColors.crimsonError);
    });

    testWidgets('WT-07: SC-05 詳細画面からプラットフォームを編集し、更新後に詳細画面へ即時反映される', (
      tester,
    ) async {
      final game = Game.create(
        id: 'edit-game-1',
        title: 'ホロウナイト',
        platform: 'Nintendo Switch',
        playStatus: PlayStatus.playing,
      );
      await repository.saveGame(game);
      await controller.loadGames();

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameDetailScreen(game: game, controller: controller),
        ),
      );

      expect(find.text('Nintendo Switch'), findsOneWidget);
      final editButton = find.byKey(const Key('game_detail_edit_button'));
      expect(editButton, findsOneWidget);
      expect(tester.getSize(editButton).height, greaterThanOrEqualTo(48));

      await tester.tap(editButton);
      await tester.pumpAndSettle();

      expect(find.text('ゲーム編集'), findsOneWidget);
      expect(find.text('ゲームの編集'), findsOneWidget);
      expect(find.text('更新する'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'Steam Deck',
      );
      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('Steam Deck'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsNothing);
      expect(controller.games.single.platform, 'Steam Deck');
    });

    testWidgets('WT-08: 編集画面でキャンセルすると元のプラットフォームが保持され、タイトル空欄では更新が確定しない', (
      tester,
    ) async {
      final game = Game.create(
        id: 'edit-game-2',
        title: 'ペルソナ5 ザ・ロイヤル',
        platform: 'PS5',
        playStatus: PlayStatus.notStarted,
      );
      await repository.saveGame(game);
      await controller.loadGames();

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameDetailScreen(game: game, controller: controller),
        ),
      );

      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();

      // タイトル空欄で更新試行 -> エラー表示、遷移しない
      await tester.enterText(find.byKey(const Key('game_title_input')), '   ');
      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('タイトルを入力してください'), findsOneWidget);
      expect(find.text('ゲーム編集'), findsOneWidget);
      expect(controller.games.single.title, 'ペルソナ5 ザ・ロイヤル');

      // プラットフォームを変更してキャンセル -> 変更破棄
      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        'ペルソナ5 ザ・ロイヤル',
      );
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'Xbox Series X',
      );
      final cancelButton = find.byKey(const Key('game_form_cancel_button'));
      await tester.ensureVisible(cancelButton);
      await tester.pumpAndSettle();
      await tester.tap(cancelButton);
      await tester.pumpAndSettle();

      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('PS5'), findsOneWidget);
      expect(find.text('Xbox Series X'), findsNothing);
      expect(controller.games.single.platform, 'PS5');
    });

    testWidgets('WT-09: SC-04 で5つのプレイ状態すべてが選択でき、SC-03 と SC-05 に状態バッジとして反映される', (
      tester,
    ) async {
      await controller.loadGames();

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameShelfScreen(controller: controller),
        ),
      );

      await tester.tap(find.byKey(const Key('add_game_fab')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        '5状態確認ゲーム',
      );

      final dropdown = find.byKey(const Key('game_play_status_select'));
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();

      for (final label in ['未プレイ', 'プレイ中', '中断中', 'クリア済み', '終了／断念']) {
        expect(find.text(label), findsWidgets);
      }

      await tester.tap(find.text('終了／断念').last);
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      // SC-05 詳細画面に「終了／断念」が表示される
      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('終了／断念'), findsOneWidget);

      // SC-03 ゲーム棚に戻っても「終了／断念」が表示される
      await tester.tap(find.byKey(const Key('game_detail_back_button')));
      await tester.pumpAndSettle();
      expect(find.text('ゲーム棚'), findsOneWidget);
      expect(find.text('終了／断念'), findsOneWidget);
    });
  });
}
