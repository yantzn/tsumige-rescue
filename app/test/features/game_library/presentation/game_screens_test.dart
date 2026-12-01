import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/app/theme/antique_book_theme.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:app/features/game_library/domain/game_related_record_gateway.dart';
import 'package:app/features/game_library/domain/game_repository.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/features/game_library/presentation/game_detail_screen.dart';
import 'package:app/features/game_library/presentation/game_form_screen.dart';
import 'package:app/features/game_library/presentation/game_shelf_screen.dart';

class _MemoryGameRepository implements GameRepository {
  final _games = <String, Game>{};
  bool failOnGetGames = false;
  bool failOnSaveOrUpdate = false;
  bool failOnDelete = false;
  final List<String> operationLog = [];

  @override
  Future<List<Game>> getGames() async {
    if (failOnGetGames) {
      throw Exception('DB読み込みエラー');
    }
    return _games.values.toList().reversed.toList();
  }

  @override
  Future<Game?> getGameById(String id) async => _games[id];

  @override
  Future<void> saveGame(Game game) async {
    if (failOnSaveOrUpdate) {
      throw Exception('DB保存エラー');
    }
    _games[game.id] = game;
  }

  @override
  Future<void> updateGame(Game game) async {
    if (failOnSaveOrUpdate) {
      throw Exception('DB更新エラー');
    }
    if (!_games.containsKey(game.id)) {
      throw StateError('更新対象が存在しません: ${game.id}');
    }
    _games[game.id] = game;
  }

  @override
  Future<void> deleteGame(String id) async {
    operationLog.add('deleteGame:$id');
    if (failOnDelete) {
      throw Exception('DB削除エラー');
    }
    if (!_games.containsKey(id)) {
      throw StateError('削除対象が存在しません: $id');
    }
    _games.remove(id);
  }
}

class _FakeRelatedRecordGateway implements GameRelatedRecordGateway {
  _FakeRelatedRecordGateway({
    Map<String, List<String>>? initialRecords,
    List<String>? sharedOperationLog,
  }) : _recordsByGameId = {
         if (initialRecords != null)
           for (final entry in initialRecords.entries)
             entry.key: List<String>.from(entry.value),
       },
       _operationLog = sharedOperationLog ?? [];

  final Map<String, List<String>> _recordsByGameId;
  final List<String> _operationLog;
  bool failOnCount = false;
  bool failOnDelete = false;

  List<String> recordsFor(String gameId) =>
      List<String>.unmodifiable(_recordsByGameId[gameId] ?? const []);

  @override
  Future<int> countRelatedRecords(String gameId) async {
    if (failOnCount) {
      throw Exception('関連記録件数取得エラー');
    }
    return _recordsByGameId[gameId]?.length ?? 0;
  }

  @override
  Future<void> deleteRelatedRecords(String gameId) async {
    _operationLog.add('deleteRelatedRecords:$gameId');
    if (failOnDelete) {
      throw Exception('関連記録削除エラー');
    }
    _recordsByGameId.remove(gameId);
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

    test(
      'UT-13: GameController のタイトル検索・解除は元データを改変せず、読み込み失敗時も既存一覧を保持する',
      () async {
        final g1 = Game.create(
          id: 'ctrl-1',
          title: '遺跡のエコーズ',
          platform: 'Switch',
          playStatus: PlayStatus.playing,
          createdAt: DateTime(2026, 12, 1, 10, 0),
        );
        final g2 = Game.create(
          id: 'ctrl-2',
          title: '潮の町と塔の物語',
          platform: 'PS5',
          playStatus: PlayStatus.notStarted,
          createdAt: DateTime(2026, 12, 1, 11, 0),
        );
        await repository.saveGame(g1);
        await repository.saveGame(g2);
        await controller.loadGames();

        expect(controller.games.map((g) => g.id).toList(), [
          'ctrl-2',
          'ctrl-1',
        ]);
        expect(controller.filteredGames.map((g) => g.id).toList(), [
          'ctrl-2',
          'ctrl-1',
        ]);
        expect(controller.isSearching, isFalse);

        // 絞り込み
        controller.updateSearchQuery('エコーズ');
        expect(controller.isSearching, isTrue);
        expect(controller.filteredGames.map((g) => g.id).toList(), ['ctrl-1']);
        // 元の games は件数・順序ともに変化しない
        expect(controller.games.map((g) => g.id).toList(), [
          'ctrl-2',
          'ctrl-1',
        ]);

        // 検索解除で全件・元順序に戻る
        controller.clearSearchQuery();
        expect(controller.isSearching, isFalse);
        expect(controller.filteredGames.map((g) => g.id).toList(), [
          'ctrl-2',
          'ctrl-1',
        ]);

        // 登録/更新エラーは loadErrorMessage へ波及しない
        repository.failOnSaveOrUpdate = true;
        final failedRegister = await controller.registerGame(title: '保存失敗テスト');
        expect(failedRegister, isNull);
        expect(controller.errorMessage, 'ゲームの保存に失敗しました');
        expect(controller.loadErrorMessage, isNull);
        repository.failOnSaveOrUpdate = false;

        // 再読み込み失敗時も既存データを保持し、loadErrorMessage が設定される
        repository.failOnGetGames = true;
        await controller.loadGames();
        expect(controller.loadErrorMessage, 'ゲーム一覧の取得に失敗しました');
        expect(controller.errorMessage, 'ゲーム一覧の取得に失敗しました');
        expect(controller.games.map((g) => g.id).toList(), [
          'ctrl-2',
          'ctrl-1',
        ]);
      },
    );

    testWidgets(
      'WT-10: SC-03 一覧表示・タイトル検索（一致/解除）・プレイ状態バッジ・詳細画面遷移が動作し、承認外チップは表示されない',
      (tester) async {
        await repository.saveGame(
          Game.create(
            id: 'shelf-1',
            title: '遺跡のエコーズ',
            platform: 'Nintendo Switch',
            playStatus: PlayStatus.playing,
          ),
        );
        await repository.saveGame(
          Game.create(
            id: 'shelf-2',
            title: '潮の町と塔の物語',
            platform: 'PS5',
            playStatus: PlayStatus.paused,
          ),
        );
        await controller.loadGames();

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameShelfScreen(controller: controller),
          ),
        );

        // 通常一覧とプレイ状態バッジ
        expect(find.text('ゲーム棚'), findsOneWidget);
        expect(find.text('遺跡のエコーズ'), findsOneWidget);
        expect(find.text('潮の町と塔の物語'), findsOneWidget);
        expect(find.text('プレイ中'), findsOneWidget);
        expect(find.text('中断中'), findsOneWidget);

        // 承認外の状態別絞り込みチップ（「すべて」等）は表示されない
        expect(find.text('すべて'), findsNothing);

        // タイトル検索で絞り込み
        await tester.enterText(
          find.byKey(const Key('game_search_input')),
          'エコーズ',
        );
        await tester.pumpAndSettle();

        expect(find.text('遺跡のエコーズ'), findsOneWidget);
        expect(find.text('潮の町と塔の物語'), findsNothing);
        expect(find.text('プレイ中'), findsOneWidget);
        expect(
          find.byKey(const Key('game_search_clear_button')),
          findsOneWidget,
        );

        // 絞り込み状態から詳細画面（SC-05）へ遷移して戻れる
        await tester.tap(find.text('遺跡のエコーズ'));
        await tester.pumpAndSettle();
        expect(find.text('ゲーム詳細'), findsOneWidget);
        expect(find.text('遺跡のエコーズ'), findsOneWidget);
        expect(find.text('プレイ中'), findsOneWidget);

        await tester.tap(find.byKey(const Key('game_detail_back_button')));
        await tester.pumpAndSettle();

        // クリアボタンで検索解除すると全件一覧に戻る
        await tester.tap(find.byKey(const Key('game_search_clear_button')));
        await tester.pumpAndSettle();

        expect(find.text('遺跡のエコーズ'), findsOneWidget);
        expect(find.text('潮の町と塔の物語'), findsOneWidget);
      },
    );

    testWidgets('WT-11: 検索結果0件時に登録0件と異なる空状態と解除操作が表示され、解除で全件一覧に戻る', (
      tester,
    ) async {
      await repository.saveGame(
        Game.create(
          id: 'shelf-3',
          title: '夜の図書塔',
          platform: 'Steam',
          playStatus: PlayStatus.completed,
        ),
      );
      await controller.loadGames();

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameShelfScreen(controller: controller),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('game_search_input')),
        '存在しないタイトル',
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('empty_search_result_message')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('empty_shelf_message')), findsNothing);
      expect(find.text('「存在しないタイトル」に一致するゲームが見つかりません'), findsOneWidget);

      // 「検索を解除」ボタンで全件一覧へ戻る
      await tester.tap(find.byKey(const Key('empty_search_clear_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('empty_search_result_message')),
        findsNothing,
      );
      expect(find.text('夜の図書塔'), findsOneWidget);
      expect(controller.searchQuery, isEmpty);
    });

    testWidgets('WT-12: 読み込みエラー時に原因と再試行操作が表示され、再試行で一覧へ復旧できる', (tester) async {
      repository.failOnGetGames = true;
      await controller.loadGames();

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameShelfScreen(controller: controller),
        ),
      );

      expect(find.byKey(const Key('shelf_error_state')), findsOneWidget);
      expect(find.text('ゲーム一覧の取得に失敗しました'), findsOneWidget);
      expect(find.byKey(const Key('shelf_retry_button')), findsOneWidget);

      // 障害解消後に再試行すると一覧表示へ復旧する
      repository.failOnGetGames = false;
      await repository.saveGame(
        Game.create(
          id: 'retry-1',
          title: '風の草原のレシピ',
          platform: 'Nintendo Switch',
          playStatus: PlayStatus.notStarted,
        ),
      );

      await tester.tap(find.byKey(const Key('shelf_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shelf_error_state')), findsNothing);
      expect(find.text('風の草原のレシピ'), findsOneWidget);

      // 既存データ保持中かつ検索結果0件の状態で再読み込み失敗してもエラーバナーと再試行ボタンが表示される
      await tester.enterText(
        find.byKey(const Key('game_search_input')),
        '一致しない語',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('empty_search_result_message')),
        findsOneWidget,
      );

      repository.failOnGetGames = true;
      await controller.loadGames();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shelf_error_banner')), findsOneWidget);
      expect(
        find.byKey(const Key('empty_search_result_message')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('shelf_retry_button')), findsOneWidget);

      // バナーの再試行でエラーが解消し既存データが維持される
      repository.failOnGetGames = false;
      await tester.tap(find.byKey(const Key('shelf_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shelf_error_banner')), findsNothing);
      expect(controller.games.length, 1);

      // 検索解除後、登録・更新失敗エラーが SC-03 の読み込みエラーバナーへ漏れないこと
      await tester.tap(find.byKey(const Key('empty_search_clear_button')));
      await tester.pumpAndSettle();
      repository.failOnSaveOrUpdate = true;
      await controller.registerGame(title: '失敗テスト');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shelf_error_banner')), findsNothing);
      expect(find.byKey(const Key('shelf_error_state')), findsNothing);
      expect(find.text('風の草原のレシピ'), findsOneWidget);
    });

    test('UT-15: GameController の関連記録件数取得と段階的削除の順序・失敗時保護を検証する', () async {
      final gateway = _FakeRelatedRecordGateway(
        initialRecords: {
          'g-1': ['冒険記録1', '冒険記録2'],
          'g-2': ['別ゲーム記録1'],
        },
        sharedOperationLog: repository.operationLog,
      );
      final deleteController = GameController(
        repository: repository,
        relatedRecordGateway: gateway,
      );

      final game1 = Game.create(id: 'g-1', title: '削除対象ゲーム');
      final game2 = Game.create(id: 'g-2', title: '保持される別ゲーム');
      await repository.saveGame(game1);
      await repository.saveGame(game2);
      await deleteController.loadGames();

      // 関連記録件数が正しく取得できる
      expect(await deleteController.getRelatedRecordCount('g-1'), 2);
      expect(await deleteController.getRelatedRecordCount('g-2'), 1);

      // 関連記録件数取得失敗時は null とエラーメッセージを設定する
      gateway.failOnCount = true;
      expect(await deleteController.getRelatedRecordCount('g-1'), isNull);
      expect(deleteController.errorMessage, '関連記録の確認に失敗しました');
      gateway.failOnCount = false;

      // 存在しないIDの削除時は関連記録削除を実行しない
      final missingResult = await deleteController.deleteGame('missing-id');
      expect(missingResult, isFalse);
      expect(repository.operationLog, isEmpty);
      expect(deleteController.games.length, 2);

      // 関連記録削除失敗時はゲーム本体削除へ進まず既存データを保護する
      gateway.failOnDelete = true;
      final relatedFailResult = await deleteController.deleteGame('g-1');
      expect(relatedFailResult, isFalse);
      expect(deleteController.errorMessage, 'ゲームの削除に失敗しました');
      expect(repository.operationLog, ['deleteRelatedRecords:g-1']);
      expect(await repository.getGameById('g-1'), isNotNull);
      expect(gateway.recordsFor('g-1').length, 2);
      expect(deleteController.games.length, 2);
      gateway.failOnDelete = false;
      repository.operationLog.clear();

      // 正常な段階的削除: 関連記録削除 → ゲーム本体削除の順で実行される
      final success = await deleteController.deleteGame('g-1');
      expect(success, isTrue);
      expect(repository.operationLog, [
        'deleteRelatedRecords:g-1',
        'deleteGame:g-1',
      ]);
      expect(await repository.getGameById('g-1'), isNull);
      expect(gateway.recordsFor('g-1'), isEmpty);
      expect(deleteController.games.length, 1);
      expect(deleteController.games.single.id, 'g-2');
      expect(gateway.recordsFor('g-2'), ['別ゲーム記録1']);

      // ゲーム本体削除失敗時もエラーを設定し既存一覧を保持する
      repository.failOnDelete = true;
      final repoFailResult = await deleteController.deleteGame('g-2');
      expect(repoFailResult, isFalse);
      expect(deleteController.errorMessage, 'ゲームの削除に失敗しました');
      expect(deleteController.games.length, 1);
    });

    testWidgets(
      'WT-13: SC-05 に削除ボタンが表示され（SC-04には非表示）、確認ダイアログで影響を表示しキャンセル時はゲームと関連記録を保持する',
      (tester) async {
        final gateway = _FakeRelatedRecordGateway(
          initialRecords: {
            'del-ui-1': ['冒険1', '冒険2', '冒険3'],
          },
        );
        final ctrl = GameController(
          repository: repository,
          relatedRecordGateway: gateway,
        );
        final game = Game.create(
          id: 'del-ui-1',
          title: '星海の大冒険',
          platform: 'Nintendo Switch',
          playStatus: PlayStatus.playing,
        );
        await repository.saveGame(game);
        await ctrl.loadGames();

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameDetailScreen(game: game, controller: ctrl),
          ),
        );

        // SC-05 に削除ボタンが存在すること
        final deleteButton = find.byKey(const Key('game_detail_delete_button'));
        expect(deleteButton, findsOneWidget);

        // SC-04（編集画面）には削除ボタンが配置されていないこと
        await tester.tap(find.byKey(const Key('game_detail_edit_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('game_detail_delete_button')),
          findsNothing,
        );
        final formCancelButton = find.byKey(
          const Key('game_form_cancel_button'),
        );
        await tester.ensureVisible(formCancelButton);
        await tester.pumpAndSettle();
        await tester.tap(formCancelButton);
        await tester.pumpAndSettle();

        // 削除ボタン押下で確認ダイアログに対象ゲーム名と関連記録件数が表示される
        await tester.ensureVisible(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('game_delete_confirm_dialog')),
          findsOneWidget,
        );
        expect(find.text('「星海の大冒険」を削除します。'), findsOneWidget);
        expect(find.textContaining('関連記録（3件）'), findsOneWidget);

        // キャンセル押下でダイアログが閉じ、ゲームと関連記録の両方が保持される
        await tester.tap(find.byKey(const Key('game_delete_cancel_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('game_delete_confirm_dialog')),
          findsNothing,
        );
        expect(find.text('ゲーム詳細'), findsOneWidget);
        expect(ctrl.games.length, 1);
        expect(await repository.getGameById('del-ui-1'), isNotNull);
        expect(gateway.recordsFor('del-ui-1').length, 3);
      },
    );

    testWidgets(
      'WT-14: 削除確定でゲームと関連記録を削除してSC-03へ戻り0件空状態を表示し、エラー時は詳細画面に留まりデータを保護する',
      (tester) async {
        final gateway = _FakeRelatedRecordGateway(
          initialRecords: {
            'del-confirm-1': ['冒険ログA'],
          },
          sharedOperationLog: repository.operationLog,
        );
        final ctrl = GameController(
          repository: repository,
          relatedRecordGateway: gateway,
        );
        final game = Game.create(
          id: 'del-confirm-1',
          title: '古書の迷宮',
          platform: 'Steam',
          playStatus: PlayStatus.paused,
        );
        await repository.saveGame(game);
        await ctrl.loadGames();

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameShelfScreen(controller: ctrl),
          ),
        );

        // ゲーム棚から詳細画面へ遷移
        await tester.tap(find.text('古書の迷宮'));
        await tester.pumpAndSettle();

        // 1. 関連記録件数取得失敗時は確認ダイアログを開かずエラー通知を表示
        gateway.failOnCount = true;
        final deleteButton = find.byKey(const Key('game_detail_delete_button'));
        await tester.ensureVisible(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('game_delete_confirm_dialog')),
          findsNothing,
        );
        expect(find.text('関連記録の確認に失敗しました'), findsOneWidget);
        expect(ctrl.games.length, 1);
        gateway.failOnCount = false;

        // 2. 削除処理失敗時は詳細画面に留まりエラー通知を表示し既存データを保護
        gateway.failOnDelete = true;
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game_delete_confirm_button')));
        await tester.pumpAndSettle();

        expect(find.text('ゲーム詳細'), findsOneWidget);
        expect(find.text('ゲームの削除に失敗しました'), findsOneWidget);
        expect(ctrl.games.length, 1);
        expect(gateway.recordsFor('del-confirm-1').length, 1);
        gateway.failOnDelete = false;
        repository.operationLog.clear();

        // 3. 正常削除確定で段階的削除を実行し、SC-03へ戻って登録0件空状態を表示
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game_delete_confirm_button')));
        await tester.pumpAndSettle();

        expect(repository.operationLog, [
          'deleteRelatedRecords:del-confirm-1',
          'deleteGame:del-confirm-1',
        ]);
        expect(find.text('ゲームを削除しました'), findsOneWidget);
        expect(find.byKey(const Key('empty_shelf_message')), findsOneWidget);
        expect(ctrl.games, isEmpty);
        expect(gateway.recordsFor('del-confirm-1'), isEmpty);
      },
    );
  });
}
