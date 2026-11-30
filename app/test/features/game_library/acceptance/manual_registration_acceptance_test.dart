import 'dart:io';

import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('TMGR-81 手動登録 受入テスト', () {
    late Directory tempDir;
    late String dbPath;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tmgr81_acceptance_');
      dbPath = '${tempDir.path}/games.db';
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<(LocalGameRepository, GameController)> launchAppSession(
      WidgetTester tester,
    ) async {
      final repository = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      final controller = GameController(repository: repository);
      await tester.runAsync(() => controller.loadGames());
      await tester.pumpWidget(TsumigeRescueApp(controller: controller));
      await tester.pumpAndSettle();
      return (repository, controller);
    }

    testWidgets('AT-01: 0件状態から手動登録を開始し、詳細・ゲーム棚・アプリ再起動後に同じ内容を確認できる', (
      tester,
    ) async {
      final (repo1, _) = await launchAppSession(tester);

      // 0件の空状態から開始できること
      expect(find.byKey(const Key('empty_shelf_message')), findsOneWidget);
      expect(find.text('ゲームが登録されていません'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_game_fab')));
      await tester.pumpAndSettle();
      expect(find.text('ゲーム登録'), findsOneWidget);

      // 有効なタイトル・プラットフォーム・プレイ状態を入力して登録
      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        '遺跡のエコーズ',
      );
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'Nintendo Switch',
      );

      final statusDropdown = find.byKey(const Key('game_play_status_select'));
      await tester.ensureVisible(statusDropdown);
      await tester.pumpAndSettle();
      await tester.tap(statusDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('プレイ中').last);
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(saveButton);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      // 詳細画面に同じ内容が表示されること
      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('遺跡のエコーズ'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsOneWidget);
      expect(find.text('プレイ中'), findsOneWidget);

      // ゲーム棚へ戻ると空状態が消え、同じ内容が表示されること
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('empty_shelf_message')), findsNothing);
      expect(find.text('ゲーム棚'), findsOneWidget);
      expect(find.text('遺跡のエコーズ'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsOneWidget);
      expect(find.text('プレイ中'), findsOneWidget);

      // アプリ再起動相当（DBを閉じて別インスタンスで再起動）
      await tester.runAsync(() => repo1.close());
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final (repo2, _) = await launchAppSession(tester);
      addTearDown(() => tester.runAsync(() => repo2.close()));

      // 再起動後もゲーム棚と詳細画面で同じ内容を確認できること
      expect(find.text('ゲーム棚'), findsOneWidget);
      expect(find.text('遺跡のエコーズ'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsOneWidget);
      expect(find.text('プレイ中'), findsOneWidget);

      await tester.tap(find.text('遺跡のエコーズ'));
      await tester.pumpAndSettle();
      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('遺跡のエコーズ'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsOneWidget);
      expect(find.text('プレイ中'), findsOneWidget);
    });

    testWidgets('AT-02: 必須項目不足（空欄・空白のみ）では入力エラーが表示され登録が確定せず、既存記録が保持される', (
      tester,
    ) async {
      final seedRepo = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      await tester.runAsync(() async {
        await seedRepo.saveGame(
          Game.create(
            id: 'existing-1',
            title: '既存の冒険記録',
            platform: 'Steam',
            playStatus: PlayStatus.completed,
          ),
        );
        await seedRepo.close();
      });

      final (repo, controller) = await launchAppSession(tester);
      addTearDown(() => tester.runAsync(() => repo.close()));

      expect(find.text('既存の冒険記録'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_game_fab')));
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();

      // 空欄で保存試行
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      expect(find.text('タイトルを入力してください'), findsOneWidget);
      expect(find.text('ゲーム登録'), findsOneWidget);
      expect(controller.games.length, 1);

      // 空白のみ（半角・全角スペース）で保存試行
      await tester.enterText(find.byKey(const Key('game_title_input')), '  　 ');
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('タイトルを入力してください'), findsOneWidget);
      expect(find.text('ゲーム登録'), findsOneWidget);
      expect(controller.games.length, 1);
      expect(controller.games.single.title, '既存の冒険記録');
    });

    testWidgets('AT-03: キャンセルまたは戻る操作では登録されず、既存のゲーム記録が保持される', (tester) async {
      final seedRepo = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      await tester.runAsync(() async {
        await seedRepo.saveGame(
          Game.create(
            id: 'existing-2',
            title: '保持される既存ゲーム',
            platform: 'PS5',
            playStatus: PlayStatus.paused,
          ),
        );
        await seedRepo.close();
      });

      final (repo, controller) = await launchAppSession(tester);
      addTearDown(() => tester.runAsync(() => repo.close()));

      expect(find.text('保持される既存ゲーム'), findsOneWidget);

      // 1. キャンセルボタンで中断
      await tester.tap(find.byKey(const Key('add_game_fab')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        '登録されない仮タイトル',
      );
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'Switch',
      );

      final cancelButton = find.byKey(const Key('game_form_cancel_button'));
      await tester.ensureVisible(cancelButton);
      await tester.pumpAndSettle();
      await tester.tap(cancelButton);
      await tester.pumpAndSettle();

      expect(find.text('ゲーム棚'), findsOneWidget);
      expect(find.text('登録されない仮タイトル'), findsNothing);
      expect(find.text('保持される既存ゲーム'), findsOneWidget);
      expect(controller.games.length, 1);

      // 2. ヘッダー戻るボタンで中断
      await tester.tap(find.byKey(const Key('add_game_fab')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        '戻るで破棄されるタイトル',
      );

      await tester.tap(find.byKey(const Key('game_form_back_button')));
      await tester.pumpAndSettle();

      expect(find.text('ゲーム棚'), findsOneWidget);
      expect(find.text('戻るで破棄されるタイトル'), findsNothing);
      expect(find.text('保持される既存ゲーム'), findsOneWidget);
      expect(controller.games.length, 1);

      final persisted = await tester.runAsync(() => repo.getGames());
      expect(persisted!.length, 1);
      expect(persisted.single.title, '保持される既存ゲーム');
    });
  });
}
