import 'dart:io';

import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:app/features/game_library/domain/game_related_record_gateway.dart';
import 'package:app/features/game_library/domain/game_repository.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FaultInjectableGameRepository implements GameRepository {
  _FaultInjectableGameRepository(this._inner);

  final GameRepository _inner;
  bool failOnGetGames = false;
  bool failOnDeleteGame = false;
  final List<String> operationLog = [];

  @override
  Future<List<Game>> getGames() {
    if (failOnGetGames) {
      return Future<List<Game>>.error(Exception('模擬読み込みエラー'));
    }
    return _inner.getGames();
  }

  @override
  Future<Game?> getGameById(String id) => _inner.getGameById(id);

  @override
  Future<void> saveGame(Game game) => _inner.saveGame(game);

  @override
  Future<void> updateGame(Game game) => _inner.updateGame(game);

  @override
  Future<void> deleteGame(String id) {
    operationLog.add('deleteGame:$id');
    if (failOnDeleteGame) {
      return Future<void>.error(Exception('模擬削除エラー'));
    }
    return _inner.deleteGame(id);
  }
}

class _AcceptanceRelatedRecordGateway implements GameRelatedRecordGateway {
  _AcceptanceRelatedRecordGateway({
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
      throw Exception('模擬関連記録件数取得エラー');
    }
    return _recordsByGameId[gameId]?.length ?? 0;
  }

  @override
  Future<void> deleteRelatedRecords(String gameId) async {
    _operationLog.add('deleteRelatedRecords:$gameId');
    if (failOnDelete) {
      throw Exception('模擬関連記録削除エラー');
    }
    _recordsByGameId.remove(gameId);
  }
}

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
      WidgetTester tester, {
      GameRelatedRecordGateway? relatedRecordGateway,
    }) async {
      final repository = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      final controller = GameController(
        repository: repository,
        relatedRecordGateway: relatedRecordGateway,
      );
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

    testWidgets(
      'AT-10: 複数ゲームの一覧表示・タイトル検索（一致/大小文字非区別）・詳細遷移・検索解除・再起動後データ保全が仕様どおり動作する',
      (tester) async {
        final seedRepo = LocalGameRepository(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        await tester.runAsync(() async {
          await seedRepo.saveGame(
            Game.create(
              id: 'search-acc-1',
              title: '遺跡のエコーズ',
              platform: 'Nintendo Switch',
              playStatus: PlayStatus.playing,
              createdAt: DateTime(2026, 12, 1, 9, 0),
            ),
          );
          await seedRepo.saveGame(
            Game.create(
              id: 'search-acc-2',
              title: 'Hollow Knight',
              platform: 'Steam',
              playStatus: PlayStatus.completed,
              createdAt: DateTime(2026, 12, 1, 10, 0),
            ),
          );
          await seedRepo.saveGame(
            Game.create(
              id: 'search-acc-3',
              title: '夜の図書塔',
              platform: 'PS5',
              playStatus: PlayStatus.abandoned,
              createdAt: DateTime(2026, 12, 1, 11, 0),
            ),
          );
          await seedRepo.close();
        });

        final (repo1, controller1) = await launchAppSession(tester);

        // 通常一覧：全3件とプレイ状態バッジが表示される
        expect(find.text('ゲーム棚'), findsOneWidget);
        expect(find.text('遺跡のエコーズ'), findsOneWidget);
        expect(find.text('Hollow Knight'), findsOneWidget);
        expect(find.text('夜の図書塔'), findsOneWidget);
        expect(find.text('プレイ中'), findsOneWidget);
        expect(find.text('クリア済み'), findsOneWidget);
        expect(find.text('終了／断念'), findsOneWidget);

        // タイトル検索（中間一致）で絞り込み
        await tester.enterText(
          find.byKey(const Key('game_search_input')),
          '図書塔',
        );
        await tester.pumpAndSettle();

        expect(find.text('夜の図書塔'), findsOneWidget);
        expect(find.text('遺跡のエコーズ'), findsNothing);
        expect(find.text('Hollow Knight'), findsNothing);
        expect(find.text('終了／断念'), findsOneWidget);

        // 絞り込み結果から詳細画面（SC-05）へ遷移して戻れる
        await tester.tap(find.text('夜の図書塔'));
        await tester.pumpAndSettle();
        expect(find.text('ゲーム詳細'), findsOneWidget);
        expect(find.text('夜の図書塔'), findsOneWidget);
        expect(find.text('PS5'), findsOneWidget);
        expect(find.text('終了／断念'), findsOneWidget);

        await tester.tap(find.byKey(const Key('game_detail_back_button')));
        await tester.pumpAndSettle();

        // 英字大小文字非区別での検索
        await tester.enterText(
          find.byKey(const Key('game_search_input')),
          'hollow',
        );
        await tester.pumpAndSettle();
        expect(find.text('Hollow Knight'), findsOneWidget);
        expect(find.text('夜の図書塔'), findsNothing);

        // クリアボタンで検索解除すると全3件の一覧に戻る
        await tester.tap(find.byKey(const Key('game_search_clear_button')));
        await tester.pumpAndSettle();
        expect(find.text('遺跡のエコーズ'), findsOneWidget);
        expect(find.text('Hollow Knight'), findsOneWidget);
        expect(find.text('夜の図書塔'), findsOneWidget);
        expect(controller1.games.length, 3);

        // アプリ再起動相当後も3件すべて保持されている
        await tester.runAsync(() => repo1.close());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        final (repo2, _) = await launchAppSession(tester);
        addTearDown(() => tester.runAsync(() => repo2.close()));

        expect(find.text('遺跡のエコーズ'), findsOneWidget);
        expect(find.text('Hollow Knight'), findsOneWidget);
        expect(find.text('夜の図書塔'), findsOneWidget);
      },
    );

    testWidgets(
      'AT-11: 登録0件と検索該当0件の空状態が明確に区別され、各画面の次操作（登録遷移・検索解除）が機能し既存データを保持する',
      (tester) async {
        final (repo, _) = await launchAppSession(tester);
        addTearDown(() => tester.runAsync(() => repo.close()));

        // 1. 登録0件の空状態（原因と登録導線ボタン）
        expect(find.byKey(const Key('empty_shelf_message')), findsOneWidget);
        expect(
          find.byKey(const Key('empty_search_result_message')),
          findsNothing,
        );
        expect(find.text('ゲームが登録されていません'), findsOneWidget);

        // 空状態内の「ゲームを登録する」ボタンから SC-04 へ遷移して1件登録
        await tester.tap(find.byKey(const Key('empty_shelf_register_button')));
        await tester.pumpAndSettle();
        expect(find.text('ゲーム登録'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('game_title_input')),
          '潮の町と塔の物語',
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
        expect(find.text('潮の町と塔の物語'), findsOneWidget);

        // 2. 検索結果0件の空状態（原因と「検索を解除」ボタン）
        await tester.enterText(
          find.byKey(const Key('game_search_input')),
          '該当しないキーワード',
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('empty_search_result_message')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('empty_shelf_message')), findsNothing);
        expect(find.text('「該当しないキーワード」に一致するゲームが見つかりません'), findsOneWidget);

        // 「検索を解除」ボタンで一覧に戻る
        await tester.tap(find.byKey(const Key('empty_search_clear_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('empty_search_result_message')),
          findsNothing,
        );
        expect(find.text('潮の町と塔の物語'), findsOneWidget);

        // SQLite 上の既存データが失われていないこと
        final saved = await tester.runAsync(() => repo.getGames());
        expect(saved!.length, 1);
        expect(saved.single.title, '潮の町と塔の物語');
      },
    );

    testWidgets('AT-12: 読み込みエラー時に原因と再試行操作が表示され、既存データを失わずに再試行で一覧へ復旧できる', (
      tester,
    ) async {
      final localRepo = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(() => tester.runAsync(() => localRepo.close()));

      await tester.runAsync(() async {
        await localRepo.saveGame(
          Game.create(
            id: 'err-preserve-1',
            title: '風の草原のレシピ',
            platform: 'Nintendo Switch',
            playStatus: PlayStatus.paused,
          ),
        );
      });

      final flakyRepo = _FaultInjectableGameRepository(localRepo)
        ..failOnGetGames = true;
      final controller = GameController(repository: flakyRepo);
      await tester.runAsync(() => controller.loadGames());

      await tester.pumpWidget(TsumigeRescueApp(controller: controller));
      await tester.pumpAndSettle();

      // 1. 初回読み込み失敗時のエラー状態表示
      expect(find.byKey(const Key('shelf_error_state')), findsOneWidget);
      expect(find.text('ゲーム一覧の取得に失敗しました'), findsOneWidget);

      // 2. 障害解消後に再試行するとSQLiteの既存データが一覧へ復旧
      flakyRepo.failOnGetGames = false;
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('shelf_retry_button')));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shelf_error_state')), findsNothing);
      expect(find.text('風の草原のレシピ'), findsOneWidget);
      expect(find.text('中断中'), findsOneWidget);

      // 3. 既存一覧表示中の再読み込み失敗でも一覧は消えずバナーで通知され、再試行で復旧できる
      flakyRepo.failOnGetGames = true;
      await tester.runAsync(() => controller.loadGames());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shelf_error_banner')), findsOneWidget);
      expect(find.text('風の草原のレシピ'), findsOneWidget);

      flakyRepo.failOnGetGames = false;
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('shelf_retry_button')));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shelf_error_banner')), findsNothing);
      expect(find.text('風の草原のレシピ'), findsOneWidget);
    });

    testWidgets('AT-13: 編集後の永続保持と、削除確認ダイアログ表示後のキャンセル時にゲーム・関連記録・他ゲームがすべて維持される', (
      tester,
    ) async {
      final seedRepo = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      await tester.runAsync(() async {
        await seedRepo.saveGame(
          Game.create(
            id: 'at13-target',
            title: '旧タイトルの冒険',
            platform: 'Nintendo Switch',
            playStatus: PlayStatus.playing,
            createdAt: DateTime(2026, 12, 1, 10, 0),
          ),
        );
        await seedRepo.saveGame(
          Game.create(
            id: 'at13-other',
            title: '保持される別ゲーム',
            platform: 'PS5',
            playStatus: PlayStatus.paused,
            createdAt: DateTime(2026, 12, 1, 9, 0),
          ),
        );
        await seedRepo.close();
      });

      final relatedGateway = _AcceptanceRelatedRecordGateway(
        initialRecords: {
          'at13-target': ['冒険記録1', '冒険記録2'],
          'at13-other': ['別ゲームの冒険記録'],
        },
      );
      final (repo1, _) = await launchAppSession(
        tester,
        relatedRecordGateway: relatedGateway,
      );
      addTearDown(() => tester.runAsync(() => repo1.close()));

      // 1. 詳細画面から編集し、タイトル・プラットフォーム・プレイ状態を更新
      await tester.tap(find.text('旧タイトルの冒険'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('game_detail_edit_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('game_title_input')),
        '改訂版・古書の冒険',
      );
      await tester.enterText(
        find.byKey(const Key('game_platform_input')),
        'Steam',
      );
      final dropdown = find.byKey(const Key('game_play_status_select'));
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('クリア済み').last);
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('game_form_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(saveButton);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(find.text('改訂版・古書の冒険'), findsOneWidget);
      expect(find.text('Steam'), findsOneWidget);
      expect(find.text('クリア済み'), findsOneWidget);

      // 2. 削除ボタンを押下し、対象ゲーム名と関連記録件数の影響表示を確認したうえでキャンセル
      final deleteButton = find.byKey(const Key('game_detail_delete_button'));
      await tester.ensureVisible(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('game_delete_confirm_dialog')),
        findsOneWidget,
      );
      expect(find.text('「改訂版・古書の冒険」を削除します。'), findsOneWidget);
      expect(find.textContaining('関連記録（2件）'), findsOneWidget);

      await tester.tap(find.byKey(const Key('game_delete_cancel_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('game_delete_confirm_dialog')), findsNothing);
      expect(find.text('改訂版・古書の冒険'), findsOneWidget);
      expect(relatedGateway.recordsFor('at13-target'), ['冒険記録1', '冒険記録2']);
      expect(relatedGateway.recordsFor('at13-other'), ['別ゲームの冒険記録']);

      // 3. アプリ再起動相当後も編集結果と関連記録・他ゲームがすべて維持される
      await tester.runAsync(() => repo1.close());
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final (repo2, _) = await launchAppSession(
        tester,
        relatedRecordGateway: relatedGateway,
      );
      addTearDown(() => tester.runAsync(() => repo2.close()));

      expect(find.text('改訂版・古書の冒険'), findsOneWidget);
      expect(find.text('保持される別ゲーム'), findsOneWidget);
      expect(relatedGateway.recordsFor('at13-target').length, 2);
    });

    testWidgets(
      'AT-14: 削除確定時に関連記録→ゲーム本体の順で段階削除され、他ゲームと他関連記録は保持され、最後の1件削除で0件空状態になる',
      (tester) async {
        final seedRepo = LocalGameRepository(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        await tester.runAsync(() async {
          await seedRepo.saveGame(
            Game.create(
              id: 'at14-target',
              title: '削除確定テストゲーム',
              platform: 'PS5',
              playStatus: PlayStatus.playing,
              createdAt: DateTime(2026, 12, 1, 10, 0),
            ),
          );
          await seedRepo.saveGame(
            Game.create(
              id: 'at14-other',
              title: '残る別ゲーム',
              platform: 'Switch',
              playStatus: PlayStatus.notStarted,
              createdAt: DateTime(2026, 12, 1, 9, 0),
            ),
          );
          await seedRepo.close();
        });

        final localRepo = LocalGameRepository(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        addTearDown(() => tester.runAsync(() => localRepo.close()));
        final wrappedRepo = _FaultInjectableGameRepository(localRepo);
        final relatedGateway = _AcceptanceRelatedRecordGateway(
          initialRecords: {
            'at14-target': ['削除対象記録1', '削除対象記録2'],
            'at14-other': ['別ゲーム記録A'],
          },
          sharedOperationLog: wrappedRepo.operationLog,
        );
        final controller = GameController(
          repository: wrappedRepo,
          relatedRecordGateway: relatedGateway,
        );
        await tester.runAsync(() => controller.loadGames());
        await tester.pumpWidget(TsumigeRescueApp(controller: controller));
        await tester.pumpAndSettle();

        // 1件目を詳細画面から削除確定
        await tester.tap(find.text('削除確定テストゲーム'));
        await tester.pumpAndSettle();

        final deleteButton = find.byKey(const Key('game_detail_delete_button'));
        await tester.ensureVisible(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();

        expect(find.text('「削除確定テストゲーム」を削除します。'), findsOneWidget);
        expect(find.textContaining('関連記録（2件）'), findsOneWidget);

        await tester.tap(find.byKey(const Key('game_delete_confirm_button')));
        for (var i = 0; i < 40; i++) {
          await tester.pump();
          if (!controller.isLoading &&
              find.text('ゲームを削除しました').evaluate().isNotEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        }
        await tester.pumpAndSettle();

        // 関連記録→ゲーム本体の順序で段階的削除され、他ゲームと他関連記録は保持される
        expect(wrappedRepo.operationLog, [
          'deleteRelatedRecords:at14-target',
          'deleteGame:at14-target',
        ]);
        expect(find.text('ゲームを削除しました'), findsOneWidget);
        expect(find.text('削除確定テストゲーム'), findsNothing);
        expect(find.text('残る別ゲーム'), findsOneWidget);
        expect(relatedGateway.recordsFor('at14-target'), isEmpty);
        expect(relatedGateway.recordsFor('at14-other'), ['別ゲーム記録A']);

        // 再起動相当後も削除済み・他ゲーム保持を維持
        await tester.runAsync(() => localRepo.close());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final (repo2, controller2) = await launchAppSession(
          tester,
          relatedRecordGateway: relatedGateway,
        );
        addTearDown(() => tester.runAsync(() => repo2.close()));

        expect(find.text('削除確定テストゲーム'), findsNothing);
        expect(find.text('残る別ゲーム'), findsOneWidget);

        // 最後の1件も削除すると登録0件の空状態が表示される
        await tester.tap(find.text('残る別ゲーム'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('game_detail_delete_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game_detail_delete_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game_delete_confirm_button')));
        for (var i = 0; i < 40; i++) {
          await tester.pump();
          if (!controller2.isLoading &&
              find
                  .byKey(const Key('empty_shelf_message'))
                  .evaluate()
                  .isNotEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        }
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('empty_shelf_message')), findsOneWidget);
        expect(find.text('ゲームが登録されていません'), findsOneWidget);
      },
    );

    testWidgets('AT-15: 削除確認前の件数取得エラー・関連記録削除エラー・ゲーム削除エラー時にエラー通知し既存データを保護する', (
      tester,
    ) async {
      final localRepo = LocalGameRepository(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(() => tester.runAsync(() => localRepo.close()));

      await tester.runAsync(() async {
        await localRepo.saveGame(
          Game.create(
            id: 'at15-target',
            title: 'エラー保護対象ゲーム',
            platform: 'Steam',
            playStatus: PlayStatus.playing,
          ),
        );
        await localRepo.saveGame(
          Game.create(
            id: 'at15-other',
            title: '影響を受けないゲーム',
            platform: 'PS5',
            playStatus: PlayStatus.completed,
          ),
        );
      });

      final flakyRepo = _FaultInjectableGameRepository(localRepo);
      final relatedGateway = _AcceptanceRelatedRecordGateway(
        initialRecords: {
          'at15-target': ['重要記録1'],
        },
        sharedOperationLog: flakyRepo.operationLog,
      );
      final controller = GameController(
        repository: flakyRepo,
        relatedRecordGateway: relatedGateway,
      );
      await tester.runAsync(() => controller.loadGames());
      await tester.pumpWidget(TsumigeRescueApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('エラー保護対象ゲーム'));
      await tester.pumpAndSettle();

      final deleteButton = find.byKey(const Key('game_detail_delete_button'));

      // 1. 関連記録件数取得失敗時: 確認ダイアログを出さずエラー表示し両データ保持
      relatedGateway.failOnCount = true;
      await tester.ensureVisible(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('game_delete_confirm_dialog')), findsNothing);
      expect(find.text('関連記録の確認に失敗しました'), findsOneWidget);
      expect(
        await tester.runAsync(() => localRepo.getGameById('at15-target')),
        isNotNull,
      );
      expect(relatedGateway.recordsFor('at15-target'), ['重要記録1']);
      relatedGateway.failOnCount = false;

      // 2. 関連記録削除失敗時: ゲーム本体削除へ進まず詳細画面に留まり全データ保護
      relatedGateway.failOnDelete = true;
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('game_delete_confirm_button')));
      for (var i = 0; i < 40; i++) {
        await tester.pump();
        if (!controller.isLoading &&
            find.text('ゲームの削除に失敗しました').evaluate().isNotEmpty) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }
      await tester.pumpAndSettle();

      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('ゲームの削除に失敗しました'), findsOneWidget);
      expect(flakyRepo.operationLog, ['deleteRelatedRecords:at15-target']);
      expect(
        await tester.runAsync(() => localRepo.getGameById('at15-target')),
        isNotNull,
      );
      expect(
        await tester.runAsync(() => localRepo.getGameById('at15-other')),
        isNotNull,
      );
      expect(relatedGateway.recordsFor('at15-target'), ['重要記録1']);
      relatedGateway.failOnDelete = false;

      // 3. ゲーム本体削除失敗時: エラー表示し SQLite 上のゲーム本体と他ゲームを保護
      flakyRepo.failOnDeleteGame = true;
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('game_delete_confirm_button')));
      for (var i = 0; i < 40; i++) {
        await tester.pump();
        if (!controller.isLoading &&
            find.text('ゲームの削除に失敗しました').evaluate().isNotEmpty) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }
      await tester.pumpAndSettle();

      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('ゲームの削除に失敗しました'), findsOneWidget);
      expect(
        await tester.runAsync(() => localRepo.getGameById('at15-target')),
        isNotNull,
      );
      expect(
        await tester.runAsync(() => localRepo.getGameById('at15-other')),
        isNotNull,
      );
    });
  });
}
