import 'dart:io';

import 'package:app/app/database/app_database.dart';
import 'package:app/features/adventure_record/data/local_adventure_entry_repository.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/adventure_entry_repository.dart';
import 'package:app/features/adventure_record/presentation/adventure_record_controller.dart';
import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FaultInjectableAdventureEntryRepository
    implements AdventureEntryRepository {
  _FaultInjectableAdventureEntryRepository(this._inner);

  final AdventureEntryRepository _inner;
  bool failOnLoad = false;
  bool failOnSave = false;

  @override
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) {
    if (failOnLoad) {
      return Future<List<AdventureEntry>>.error(Exception('模擬読み込みエラー'));
    }
    return _inner.getEntriesByGameId(gameId);
  }

  @override
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId) =>
      _inner.getLatestEntryWithNextTimeMemo(gameId);

  @override
  Future<void> saveEntry(AdventureEntry entry) {
    if (failOnSave) {
      return Future<void>.error(Exception('模擬保存エラー'));
    }
    return _inner.saveEntry(entry);
  }

  @override
  Future<void> updateEntry(AdventureEntry entry) => _inner.updateEntry(entry);

  @override
  Future<void> deleteEntry({required String gameId, required String entryId}) =>
      _inner.deleteEntry(gameId: gameId, entryId: entryId);

  @override
  Future<void> updateEntryDate({
    required String entryId,
    required DateTime playedOn,
    required DateTime updatedAt,
  }) => _inner.updateEntryDate(
    entryId: entryId,
    playedOn: playedOn,
    updatedAt: updatedAt,
  );

  @override
  Future<int> countEntriesByGameId(String gameId) =>
      _inner.countEntriesByGameId(gameId);

  @override
  Future<void> deleteEntriesByGameId(String gameId) =>
      _inner.deleteEntriesByGameId(gameId);
}

void main() {
  sqfliteFfiInit();

  group('FR-M01 / TMGR-46 / TMGR-88 受入テスト (AT-M01〜AT-M05)', () {
    late Directory tempDir;
    late String dbPath;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tmgr88_acceptance_');
      dbPath = '${tempDir.path}/games.db';
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<(AppDatabase, GameController, AdventureRecordController)>
    buildStack() async {
      final db = AppDatabase(factory: databaseFactoryFfi, databasePath: dbPath);
      final entryRepo = LocalAdventureEntryRepository(database: db);
      final gameRepo = LocalGameRepository(database: db);
      final gameCtrl = GameController(
        repository: gameRepo,
        relatedRecordGateway: entryRepo,
      );
      final entryCtrl = AdventureRecordController(repository: entryRepo);
      await gameCtrl.loadGames();
      return (db, gameCtrl, entryCtrl);
    }

    Future<void> waitForEntriesLoaded(
      WidgetTester tester,
      AdventureRecordController entryCtrl,
      String gameId,
    ) async {
      for (var i = 0; i < 40; i++) {
        await tester.pump();
        if (!entryCtrl.isLoadingGame(gameId) && i > 0) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }
      await tester.pumpAndSettle();
    }

    Future<void> waitForSaveComplete(
      WidgetTester tester,
      AdventureRecordController entryCtrl,
    ) async {
      for (var i = 0; i < 40; i++) {
        await tester.pump();
        if (!entryCtrl.isSaving && i > 0) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }
      await tester.pumpAndSettle();
    }

    testWidgets('AT-M01: 対象ゲームに冒険記録を作成し別ゲームに誤表示されず再起動後も保持される', (tester) async {
      final (db1, gameCtrl1, entryCtrl1) = (await tester.runAsync(buildStack))!;
      addTearDown(() => tester.runAsync(() => db1.close()));

      final gameA = (await tester.runAsync(
        () => gameCtrl1.registerGame(title: '遺跡のエコーズ'),
      ))!;
      final gameB = (await tester.runAsync(
        () => gameCtrl1.registerGame(title: '星屑のクロニクル'),
      ))!;

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl1,
          adventureRecordController: entryCtrl1,
        ),
      );
      await tester.pumpAndSettle();

      // ゲームAの詳細を開き、冒険記録を作成
      await tester.tap(find.text('遺跡のエコーズ'));
      await waitForEntriesLoaded(tester, entryCtrl1, gameA.id);
      expect(
        find.byKey(const Key('adventure_entries_empty_state')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '古い石橋を発見\n綺麗な光景だった',
      );
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        '次は森の奥へ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await waitForSaveComplete(tester, entryCtrl1);

      // ゲームAの詳細に反映される
      expect(find.text('1件'), findsOneWidget);
      expect(find.text('古い石橋を発見\n綺麗な光景だった'), findsOneWidget);
      expect(find.text('次は森の奥へ'), findsOneWidget);

      // ゲーム棚へ戻り、ゲームBの詳細を開く -> 誤表示されない（0件空状態）
      await tester.tap(find.byKey(const Key('game_detail_back_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('星屑のクロニクル'));
      await waitForEntriesLoaded(tester, entryCtrl1, gameB.id);
      expect(find.text('0件'), findsOneWidget);
      expect(
        find.byKey(const Key('adventure_entries_empty_state')),
        findsOneWidget,
      );
      expect(find.text('古い石橋を発見\n綺麗な光景だった'), findsNothing);

      // アプリ再起動相当（DB再オープン）
      await tester.runAsync(() => db1.close());
      final (db2, gameCtrl2, entryCtrl2) = (await tester.runAsync(buildStack))!;
      addTearDown(() => tester.runAsync(() => db2.close()));

      await tester.pumpWidget(
        TsumigeRescueApp(
          key: UniqueKey(),
          controller: gameCtrl2,
          adventureRecordController: entryCtrl2,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('遺跡のエコーズ'));
      await waitForEntriesLoaded(tester, entryCtrl2, gameA.id);
      expect(find.text('1件'), findsOneWidget);
      expect(find.text('古い石橋を発見\n綺麗な光景だった'), findsOneWidget);
    });

    testWidgets('AT-M02 / AT-M03: 任意項目省略・同日複数件・キャンセル時の既存データ保護', (tester) async {
      final (db, gameCtrl, entryCtrl) = (await tester.runAsync(buildStack))!;
      addTearDown(() => tester.runAsync(() => db.close()));

      final game = (await tester.runAsync(
        () => gameCtrl.registerGame(title: '遺跡のエコーズ'),
      ))!;

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl,
          adventureRecordController: entryCtrl,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('遺跡のエコーズ'));
      await waitForEntriesLoaded(tester, entryCtrl, game.id);

      // 1件目: 任意項目省略で保存
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await waitForSaveComplete(tester, entryCtrl);
      expect(find.text('1件'), findsOneWidget);

      // 2件目: 同日でコメント付き保存
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '同日2件目の冒険',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await waitForSaveComplete(tester, entryCtrl);
      expect(find.text('2件'), findsOneWidget);
      expect(find.text('同日2件目の冒険'), findsOneWidget);

      // 3回目: 入力後にキャンセル -> 既存2件が保持される
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        'キャンセルする記録',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_cancel_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_cancel_button')));
      await tester.pumpAndSettle();

      expect(find.text('2件'), findsOneWidget);
      expect(find.text('同日2件目の冒険'), findsOneWidget);
      expect(find.text('キャンセルする記録'), findsNothing);
    });

    testWidgets(
      'AT-M04: 既存記録あり状態での保存失敗時に入力と既存記録を保持し、読み込み失敗時はエラーバナー表示と再試行で復帰できる',
      (tester) async {
        final db = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        addTearDown(() => tester.runAsync(() => db.close()));

        final rawEntryRepo = LocalAdventureEntryRepository(database: db);
        final faultEntryRepo = _FaultInjectableAdventureEntryRepository(
          rawEntryRepo,
        );
        final gameRepo = LocalGameRepository(database: db);
        final gameCtrl = GameController(
          repository: gameRepo,
          relatedRecordGateway: rawEntryRepo,
        );
        final entryCtrl = AdventureRecordController(repository: faultEntryRepo);

        final game = (await tester.runAsync(() async {
          await gameCtrl.loadGames();
          final g = (await gameCtrl.registerGame(title: 'エラー耐性ゲーム'))!;
          await entryCtrl.createEntry(
            gameId: g.id,
            playedOn: DateTime(2026, 12, 1),
            comment: '守るべき既存記録',
          );
          return g;
        }))!;

        await tester.pumpWidget(
          TsumigeRescueApp(
            controller: gameCtrl,
            adventureRecordController: entryCtrl,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('エラー耐性ゲーム'));
        await waitForEntriesLoaded(tester, entryCtrl, game.id);
        expect(find.text('1件'), findsOneWidget);
        expect(find.text('守るべき既存記録'), findsOneWidget);

        // 1. 保存失敗: SC-06に留まり入力内容を保持、戻っても既存記録が失われない
        faultEntryRepo.failOnSave = true;
        await tester.tap(
          find.byKey(const Key('game_detail_add_adventure_button')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '保存失敗しても消えない入力',
        );
        await tester.ensureVisible(
          find.byKey(const Key('adventure_save_button')),
        );
        await tester.tap(find.byKey(const Key('adventure_save_button')));
        await waitForSaveComplete(tester, entryCtrl);

        expect(find.text('SC-06'), findsOneWidget);
        expect(find.text('冒険記録の保存に失敗しました'), findsOneWidget);
        expect(find.text('保存失敗しても消えない入力'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('adventure_cancel_button')),
        );
        await tester.tap(find.byKey(const Key('adventure_cancel_button')));
        await tester.pumpAndSettle();
        expect(find.text('1件'), findsOneWidget);
        expect(find.text('守るべき既存記録'), findsOneWidget);
        faultEntryRepo.failOnSave = false;

        // 2. 既存記録あり状態での読み込み失敗: 既存記録を消去せずエラーバナーを表示し再試行で復帰
        faultEntryRepo.failOnLoad = true;
        await tester.runAsync(() => entryCtrl.loadEntriesForGame(game.id));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('adventure_entries_error_banner')),
          findsOneWidget,
        );
        expect(find.text('守るべき既存記録'), findsOneWidget);

        faultEntryRepo.failOnLoad = false;
        await tester.ensureVisible(
          find.byKey(const Key('adventure_entries_retry_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('adventure_entries_retry_button')),
        );
        await waitForEntriesLoaded(tester, entryCtrl, game.id);

        expect(
          find.byKey(const Key('adventure_entries_error_banner')),
          findsNothing,
        );
        expect(find.text('守るべき既存記録'), findsOneWidget);
      },
    );

    testWidgets('AT-M05: 冒険記録を持つゲームの削除確認に関連記録件数が表示され段階的削除で他ゲーム記録を保護する', (
      tester,
    ) async {
      final (db, gameCtrl, entryCtrl) = (await tester.runAsync(buildStack))!;
      addTearDown(() => tester.runAsync(() => db.close()));

      final gameA = (await tester.runAsync(
        () => gameCtrl.registerGame(title: '削除対象ゲーム'),
      ))!;
      final gameB = (await tester.runAsync(
        () => gameCtrl.registerGame(title: '残すゲーム'),
      ))!;

      await tester.runAsync(
        () => entryCtrl.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 1),
          comment: 'ゲームAの記録',
        ),
      );
      await tester.runAsync(
        () => entryCtrl.createEntry(
          gameId: gameB.id,
          playedOn: DateTime(2026, 12, 1),
          comment: 'ゲームBの記録',
        ),
      );

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl,
          adventureRecordController: entryCtrl,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('削除対象ゲーム'));
      await waitForEntriesLoaded(tester, entryCtrl, gameA.id);

      // 削除ボタン押下 -> 関連記録（1件）の影響表示を確認してキャンセル
      await tester.ensureVisible(
        find.byKey(const Key('game_detail_delete_button')),
      );
      await tester.tap(find.byKey(const Key('game_detail_delete_button')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('このゲームに紐付く関連記録（1件）もあわせて削除されます'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('game_delete_cancel_button')));
      await tester.pumpAndSettle();
      expect(find.text('ゲームAの記録'), findsOneWidget);

      // 再度削除 -> 確定
      await tester.ensureVisible(
        find.byKey(const Key('game_detail_delete_button')),
      );
      await tester.tap(find.byKey(const Key('game_detail_delete_button')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('game_delete_confirm_button')));
      for (var i = 0; i < 40; i++) {
        await tester.pump();
        if (!gameCtrl.isLoading && i > 0) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }
      await tester.pumpAndSettle();

      // ゲームBとゲームBの記録は保持される
      expect(find.text('削除対象ゲーム'), findsNothing);
      await tester.tap(find.text('残すゲーム'));
      await waitForEntriesLoaded(tester, entryCtrl, gameB.id);
      expect(find.text('1件'), findsOneWidget);
      expect(find.text('ゲームBの記録'), findsOneWidget);
    });
  });
}
