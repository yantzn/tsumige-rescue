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
      await tester.tap(find.byKey(const Key('game_detail_back_button')));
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

    testWidgets('AT-04: プラットフォームを編集して保存すると詳細・ゲーム棚・再起動後に更新後の値が表示され、他ゲームも保持される', (
      tester,
    ) async {
      final seedRepo = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      await tester.runAsync(() async {
        await seedRepo.saveGame(
          Game.create(
            id: 'game-a',
            title: '編集対象ゲーム',
            platform: 'Nintendo Switch',
            playStatus: PlayStatus.playing,
          ),
        );
        await seedRepo.saveGame(
          Game.create(
            id: 'game-b',
            title: '保持される別ゲーム',
            platform: 'PS5',
            playStatus: PlayStatus.completed,
          ),
        );
        await seedRepo.close();
      });

      final (repo1, _) = await launchAppSession(tester);

      await tester.tap(find.text('編集対象ゲーム'));
      await tester.pumpAndSettle();
      expect(find.text('Nintendo Switch'), findsOneWidget);

      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        '  Steam  ',
      );
      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(saveButton);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      // 詳細画面に更新後のプラットフォームが即時表示されること
      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('Steam'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsNothing);

      // ゲーム棚でも更新後の値と別ゲームが保持されていること
      await tester.tap(find.byKey(const Key('game_detail_back_button')));
      await tester.pumpAndSettle();
      expect(find.text('編集対象ゲーム'), findsOneWidget);
      expect(find.text('Steam'), findsOneWidget);
      expect(find.text('保持される別ゲーム'), findsOneWidget);
      expect(find.text('PS5'), findsOneWidget);

      // 再起動後も更新後のプラットフォームと別ゲームが保持されること
      await tester.runAsync(() => repo1.close());
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final (repo2, _) = await launchAppSession(tester);
      addTearDown(() => tester.runAsync(() => repo2.close()));

      expect(find.text('編集対象ゲーム'), findsOneWidget);
      expect(find.text('Steam'), findsOneWidget);
      expect(find.text('保持される別ゲーム'), findsOneWidget);
      expect(find.text('PS5'), findsOneWidget);

      await tester.tap(find.text('編集対象ゲーム'));
      await tester.pumpAndSettle();
      expect(find.text('Steam'), findsOneWidget);
    });

    testWidgets('AT-05: プラットフォーム空欄の登録・設定後の空欄クリア・編集キャンセルが仕様どおり動作する', (
      tester,
    ) async {
      final (repo1, _) = await launchAppSession(tester);

      // 空欄で新規登録 -> 詳細画面で「未設定」
      await tester.tap(find.byKey(const Key('add_game_fab')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        '空欄プラットフォーム検証',
      );
      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(saveButton);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.text('未設定'), findsOneWidget);

      // 編集でプラットフォームを設定 -> 「PS5」表示
      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'PS5',
      );
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(saveButton);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.text('PS5'), findsOneWidget);

      // 編集画面で別値を入れてキャンセル -> 「PS5」が維持される
      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'キャンセルされる機種',
      );
      final cancelButton = find.byKey(const Key('game_form_cancel_button'));
      await tester.ensureVisible(cancelButton);
      await tester.pumpAndSettle();
      await tester.tap(cancelButton);
      await tester.pumpAndSettle();
      expect(find.text('PS5'), findsOneWidget);
      expect(find.text('キャンセルされる機種'), findsNothing);

      // 編集でプラットフォームを空欄クリア -> 再起動後も「未設定」
      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        '   ',
      );
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(saveButton);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.text('未設定'), findsOneWidget);

      await tester.runAsync(() => repo1.close());
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final (repo2, _) = await launchAppSession(tester);
      addTearDown(() => tester.runAsync(() => repo2.close()));

      await tester.tap(find.text('空欄プラットフォーム検証'));
      await tester.pumpAndSettle();
      expect(find.text('未設定'), findsOneWidget);
    });

    testWidgets('AT-06: 複数ゲーム登録状態で編集をキャンセル・戻る中断すると以前の値が保持され、他のゲーム記録にも影響しない', (
      tester,
    ) async {
      final seedRepo = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      await tester.runAsync(() async {
        await seedRepo.saveGame(
          Game.create(
            id: 'cancel-target',
            title: 'キャンセル対象ゲーム',
            platform: 'Nintendo Switch',
            playStatus: PlayStatus.playing,
          ),
        );
        await seedRepo.saveGame(
          Game.create(
            id: 'other-preserved',
            title: '影響を受けない別ゲーム',
            platform: 'PS5',
            playStatus: PlayStatus.completed,
          ),
        );
        await seedRepo.close();
      });

      final (repo, _) = await launchAppSession(tester);
      addTearDown(() => tester.runAsync(() => repo.close()));

      await tester.tap(find.text('キャンセル対象ゲーム'));
      await tester.pumpAndSettle();
      expect(find.text('Nintendo Switch'), findsOneWidget);

      // 1. キャンセルボタンで中断
      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        '破棄されるプラットフォーム1',
      );
      final cancelButton = find.byKey(const Key('game_form_cancel_button'));
      await tester.ensureVisible(cancelButton);
      await tester.pumpAndSettle();
      await tester.tap(cancelButton);
      await tester.pumpAndSettle();

      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsOneWidget);
      expect(find.text('破棄されるプラットフォーム1'), findsNothing);

      // 2. ヘッダー戻るボタンで中断
      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        '破棄されるプラットフォーム2',
      );
      await tester.tap(find.byKey(const Key('game_form_back_button')));
      await tester.pumpAndSettle();

      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsOneWidget);
      expect(find.text('破棄されるプラットフォーム2'), findsNothing);

      // ゲーム棚に戻り、対象・別ゲームとも元の値を保持していることを確認
      await tester.tap(find.byKey(const Key('game_detail_back_button')));
      await tester.pumpAndSettle();
      expect(find.text('キャンセル対象ゲーム'), findsOneWidget);
      expect(find.text('Nintendo Switch'), findsOneWidget);
      expect(find.text('影響を受けない別ゲーム'), findsOneWidget);
      expect(find.text('PS5'), findsOneWidget);

      // SQLite上も変化がないことを確認
      final persisted = await tester.runAsync(() => repo.getGames());
      expect(persisted!.length, 2);
      final target = persisted.firstWhere((g) => g.id == 'cancel-target');
      final other = persisted.firstWhere((g) => g.id == 'other-preserved');
      expect(target.platform, 'Nintendo Switch');
      expect(other.title, '影響を受けない別ゲーム');
      expect(other.platform, 'PS5');
      expect(other.playStatus, PlayStatus.completed);
    });

    testWidgets('AT-07: 編集時に必須項目（タイトル）が不正入力だと更新されず既存記録が保持され、修正後に正常更新できる', (
      tester,
    ) async {
      final seedRepo = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      await tester.runAsync(() async {
        await seedRepo.saveGame(
          Game.create(
            id: 'err-target',
            title: 'エラー検証ゲーム',
            platform: 'Switch',
            playStatus: PlayStatus.notStarted,
          ),
        );
        await seedRepo.saveGame(
          Game.create(
            id: 'err-other',
            title: '保護される別ゲーム',
            platform: 'Steam',
            playStatus: PlayStatus.playing,
          ),
        );
        await seedRepo.close();
      });

      final (repo, _) = await launchAppSession(tester);
      addTearDown(() => tester.runAsync(() => repo.close()));

      await tester.tap(find.text('エラー検証ゲーム'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();

      // タイトルを空白のみに変更しプラットフォームも変更して更新試行
      await tester.enterText(find.byKey(const Key('game_title_input')), '  　 ');
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'PS5',
      );
      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      // エラー表示され編集画面に留まり、DB上の元データは変化しない
      expect(find.text('タイトルを入力してください'), findsOneWidget);
      expect(find.text('ゲーム編集'), findsOneWidget);
      final afterError = await tester.runAsync(
        () => repo.getGameById('err-target'),
      );
      expect(afterError!.title, 'エラー検証ゲーム');
      expect(afterError.platform, 'Switch');

      // 異常処理後に有効なタイトルを再入力して更新すると正常に反映される
      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        'エラー検証ゲーム',
      );
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(saveButton);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('PS5'), findsOneWidget);

      final persistedOther = await tester.runAsync(
        () => repo.getGameById('err-other'),
      );
      expect(persistedOther!.platform, 'Steam');
    });

    testWidgets(
      'AT-08: 0件表示から複数ゲームを登録し、5つのプレイ状態すべてへ順次変更しても一覧・詳細・再起動後に反映され既存項目・他ゲームが保持される',
      (tester) async {
        final (repo1, _) = await launchAppSession(tester);

        // 0件の空状態表示を確認
        expect(find.byKey(const Key('empty_shelf_message')), findsOneWidget);
        expect(find.text('ゲームが登録されていません'), findsOneWidget);

        // 1件目（他ゲームとして保持される対象）を登録
        await tester.tap(find.byKey(const Key('add_game_fab')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('game_title_input')),
          '保持される別ゲーム',
        );
        await tester.enterText(
          find.byKey(const Key('game_platform_input')),
          'PS5',
        );
        final saveButton = find.byKey(const Key('game_form_save_button'));
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(saveButton);
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game_detail_back_button')));
        await tester.pumpAndSettle();

        // 2件目（状態遷移検証対象）を初期状態「未プレイ」で登録
        await tester.tap(find.byKey(const Key('add_game_fab')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('game_title_input')),
          '状態管理テストゲーム',
        );
        await tester.enterText(
          find.byKey(const Key('game_platform_input')),
          'Nintendo Switch',
        );
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(saveButton);
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await tester.pumpAndSettle();
        expect(find.text('未プレイ'), findsOneWidget);

        // 残り4状態へ順次変更し、詳細画面・ゲーム棚への反映を確認
        for (final statusLabel in ['プレイ中', '中断中', 'クリア済み', '終了／断念']) {
          await tester.tap(find.byKey(const Key('game_detail_edit_button')));
          await tester.pumpAndSettle();

          final dropdown = find.byKey(const Key('game_play_status_select'));
          await tester.ensureVisible(dropdown);
          await tester.pumpAndSettle();
          await tester.tap(dropdown);
          await tester.pumpAndSettle();
          await tester.tap(find.text(statusLabel).last);
          await tester.pumpAndSettle();

          await tester.ensureVisible(saveButton);
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            await tester.tap(saveButton);
            await Future<void>.delayed(const Duration(milliseconds: 200));
          });
          await tester.pumpAndSettle();

          expect(find.text('ゲーム詳細'), findsOneWidget);
          expect(find.text('状態管理テストゲーム'), findsOneWidget);
          expect(find.text('Nintendo Switch'), findsOneWidget);
          expect(find.text(statusLabel), findsOneWidget);

          // ゲーム棚へ戻って一覧反映と他ゲーム保持を確認
          await tester.tap(find.byKey(const Key('game_detail_back_button')));
          await tester.pumpAndSettle();
          expect(find.text('ゲーム棚'), findsOneWidget);
          expect(find.text('状態管理テストゲーム'), findsOneWidget);
          expect(find.text('Nintendo Switch'), findsOneWidget);
          expect(find.text(statusLabel), findsOneWidget);
          expect(find.text('保持される別ゲーム'), findsOneWidget);
          expect(find.text('PS5'), findsOneWidget);

          // 次の遷移のため詳細画面へ戻る
          await tester.tap(find.text('状態管理テストゲーム'));
          await tester.pumpAndSettle();
        }

        // アプリ再起動相当後に最終状態「終了／断念」と既存項目・他ゲームが保持されること
        await tester.runAsync(() => repo1.close());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        final (repo2, _) = await launchAppSession(tester);
        addTearDown(() => tester.runAsync(() => repo2.close()));

        expect(find.text('状態管理テストゲーム'), findsOneWidget);
        expect(find.text('Nintendo Switch'), findsOneWidget);
        expect(find.text('終了／断念'), findsOneWidget);
        expect(find.text('保持される別ゲーム'), findsOneWidget);
        expect(find.text('PS5'), findsOneWidget);
        expect(find.text('未プレイ'), findsOneWidget);

        await tester.tap(find.text('状態管理テストゲーム'));
        await tester.pumpAndSettle();
        expect(find.text('終了／断念'), findsOneWidget);
        expect(find.text('Nintendo Switch'), findsOneWidget);
      },
    );

    testWidgets(
      'AT-09: プレイ状態変更の編集をキャンセル・戻る中断すると元の状態・タイトル・プラットフォーム・他ゲームが保持される',
      (tester) async {
        final seedRepo = LocalGameRepository(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        await tester.runAsync(() async {
          await seedRepo.saveGame(
            Game.create(
              id: 'ps-cancel-1',
              title: '状態キャンセル対象',
              platform: 'Steam',
              playStatus: PlayStatus.playing,
            ),
          );
          await seedRepo.saveGame(
            Game.create(
              id: 'ps-cancel-2',
              title: '他ゲーム記録',
              platform: 'Switch',
              playStatus: PlayStatus.paused,
            ),
          );
          await seedRepo.close();
        });

        final (repo, _) = await launchAppSession(tester);
        addTearDown(() => tester.runAsync(() => repo.close()));

        await tester.tap(find.text('状態キャンセル対象'));
        await tester.pumpAndSettle();
        expect(find.text('プレイ中'), findsOneWidget);

        // 1. 状態を変更してキャンセルボタン
        await tester.tap(find.byKey(const Key('game_detail_edit_button')));
        await tester.pumpAndSettle();
        final dropdown = find.byKey(const Key('game_play_status_select'));
        await tester.ensureVisible(dropdown);
        await tester.pumpAndSettle();
        await tester.tap(dropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text('クリア済み').last);
        await tester.pumpAndSettle();

        final cancelButton = find.byKey(const Key('game_form_cancel_button'));
        await tester.ensureVisible(cancelButton);
        await tester.pumpAndSettle();
        await tester.tap(cancelButton);
        await tester.pumpAndSettle();

        expect(find.text('ゲーム詳細'), findsOneWidget);
        expect(find.text('プレイ中'), findsOneWidget);
        expect(find.text('クリア済み'), findsNothing);

        // 2. 状態を変更してヘッダー戻るボタン
        await tester.tap(find.byKey(const Key('game_detail_edit_button')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(dropdown);
        await tester.pumpAndSettle();
        await tester.tap(dropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text('終了／断念').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('game_form_back_button')));
        await tester.pumpAndSettle();

        expect(find.text('ゲーム詳細'), findsOneWidget);
        expect(find.text('プレイ中'), findsOneWidget);
        expect(find.text('終了／断念'), findsNothing);

        // SQLite上も対象・他ゲームともに変化なし
        final games = await tester.runAsync(() => repo.getGames());
        expect(games!.length, 2);
        final target = games.firstWhere((g) => g.id == 'ps-cancel-1');
        final other = games.firstWhere((g) => g.id == 'ps-cancel-2');
        expect(target.playStatus, PlayStatus.playing);
        expect(target.title, '状態キャンセル対象');
        expect(target.platform, 'Steam');
        expect(other.playStatus, PlayStatus.paused);
        expect(other.title, '他ゲーム記録');
        expect(other.platform, 'Switch');
      },
    );
  });
}
