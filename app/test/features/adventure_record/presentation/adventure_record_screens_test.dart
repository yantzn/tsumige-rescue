import 'dart:async';

import 'package:app/app/theme/antique_book_theme.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/adventure_entry_repository.dart';
import 'package:app/features/adventure_record/domain/adventure_image_picker.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:app/features/adventure_record/domain/media_storage_service.dart';
import 'package:app/features/adventure_record/presentation/adventure_entry_form_screen.dart';
import 'package:app/features/adventure_record/presentation/adventure_record_controller.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:app/features/game_library/domain/game_repository.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/features/game_library/presentation/game_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryGameRepository implements GameRepository {
  final List<Game> _games = [];

  @override
  Future<List<Game>> getGames() async => List.of(_games);

  @override
  Future<Game?> getGameById(String id) async {
    for (final g in _games) {
      if (g.id == id) return g;
    }
    return null;
  }

  @override
  Future<void> saveGame(Game game) async => _games.insert(0, game);

  @override
  Future<void> updateGame(Game game) async {
    final idx = _games.indexWhere((g) => g.id == game.id);
    if (idx == -1) throw StateError('not found');
    _games[idx] = game;
  }

  @override
  Future<void> deleteGame(String id) async =>
      _games.removeWhere((g) => g.id == id);
}

class _InMemoryAdventureEntryRepository implements AdventureEntryRepository {
  final List<AdventureEntry> _entries = [];
  bool failOnLoad = false;
  bool failOnSave = false;
  bool failOnSaveMissingGame = false;
  bool failOnUpdateDate = false;
  bool failOnUpdateDateMissing = false;
  bool failOnUpdateEntry = false;
  bool failOnUpdateEntryMissing = false;
  bool failOnDeleteEntry = false;
  bool failOnDeleteEntryMissing = false;
  Completer<void>? updateDateCompleter;
  Completer<void>? deleteEntryCompleter;
  int updateDateCallCount = 0;

  @override
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) async {
    if (failOnLoad) {
      throw Exception('load error');
    }
    final filtered = _entries.where((e) => e.gameId == gameId).toList()
      ..sort((a, b) {
        final dateCmp = b.playedOn.compareTo(a.playedOn);
        if (dateCmp != 0) return dateCmp;
        final createdCmp = b.createdAt.compareTo(a.createdAt);
        if (createdCmp != 0) return createdCmp;
        return a.id.compareTo(b.id);
      });
    return filtered;
  }

  @override
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId) async {
    final entries = await getEntriesByGameId(gameId);
    for (final entry in entries) {
      if (entry.hasNextTimeMemo) {
        return entry;
      }
    }
    return null;
  }

  @override
  Future<void> saveEntry(AdventureEntry entry) async {
    if (failOnSaveMissingGame) {
      throw StateError('missing game');
    }
    if (failOnSave) {
      throw Exception('save error');
    }
    _entries.add(entry);
  }

  @override
  Future<void> updateEntry(AdventureEntry entry) async {
    if (failOnUpdateEntryMissing) {
      throw StateError('missing entry');
    }
    if (failOnUpdateEntry) {
      throw Exception('update error');
    }
    final idx = _entries.indexWhere(
      (e) => e.id == entry.id && e.gameId == entry.gameId,
    );
    if (idx < 0) {
      throw StateError('missing entry');
    }
    _entries[idx] = entry;
  }

  @override
  Future<void> deleteEntry({
    required String gameId,
    required String entryId,
  }) async {
    final pending = deleteEntryCompleter;
    if (pending != null) {
      await pending.future;
    }
    if (failOnDeleteEntryMissing) {
      throw StateError('missing entry');
    }
    if (failOnDeleteEntry) {
      throw Exception('delete error');
    }
    final before = _entries.length;
    _entries.removeWhere((e) => e.id == entryId && e.gameId == gameId);
    if (_entries.length == before) {
      throw StateError('missing entry');
    }
  }

  @override
  Future<void> updateEntryDate({
    required String entryId,
    required DateTime playedOn,
    required DateTime updatedAt,
  }) async {
    updateDateCallCount++;
    final pending = updateDateCompleter;
    if (pending != null) {
      await pending.future;
    }
    if (failOnUpdateDateMissing) {
      throw StateError('missing entry');
    }
    if (failOnUpdateDate) {
      throw Exception('update date error');
    }
    final idx = _entries.indexWhere((e) => e.id == entryId);
    if (idx < 0) {
      throw StateError('missing entry');
    }
    _entries[idx] = _entries[idx].updatePlayedOn(playedOn, now: updatedAt);
  }

  @override
  Future<int> countEntriesByGameId(String gameId) async =>
      _entries.where((e) => e.gameId == gameId).length;

  @override
  Future<void> deleteEntriesByGameId(String gameId) async =>
      _entries.removeWhere((e) => e.gameId == gameId);
}

void main() {
  group('AdventureRecordController Tests (UT-M07)', () {
    test('作成成功でキャッシュ更新、読み込み失敗で既存キャッシュ保持、保存失敗で既存保護', () async {
      final repo = _InMemoryAdventureEntryRepository();
      final ctrl = AdventureRecordController(repository: repo);

      final created = await ctrl.createEntry(
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 1),
        comment: '初回の記録',
      );
      expect(created, isNotNull);
      expect(ctrl.entriesForGame('game-1').length, 1);

      repo.failOnLoad = true;
      await ctrl.loadEntriesForGame('game-1');
      expect(ctrl.loadErrorForGame('game-1'), '冒険記録の取得に失敗しました');
      expect(ctrl.entriesForGame('game-1').length, 1);

      repo.failOnLoad = false;
      repo.failOnSave = true;
      final failed = await ctrl.createEntry(
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 2),
        comment: '保存失敗テスト',
      );
      expect(failed, isNull);
      expect(ctrl.saveErrorMessage, '冒険記録の保存に失敗しました');
      expect(ctrl.entriesForGame('game-1').length, 1);

      repo.failOnSave = false;
      repo.failOnSaveMissingGame = true;
      final missing = await ctrl.createEntry(
        gameId: 'deleted-game',
        playedOn: DateTime(2026, 12, 2),
      );
      expect(missing, isNull);
      expect(ctrl.saveErrorMessage, '対象のゲームが見つからないため保存できませんでした');

      // CR-TMGR-88-02 回帰: saveEntry成功後に再取得のみ失敗しても保存成功扱いとなり重複保存を誘発しない
      repo.failOnSaveMissingGame = false;
      repo.failOnLoad = true;
      final savedDespiteReloadError = await ctrl.createEntry(
        gameId: 'game-1',
        playedOn: DateTime(2026, 12, 3),
        comment: '再取得失敗時フォールバック',
      );
      expect(savedDespiteReloadError, isNotNull);
      expect(ctrl.saveErrorMessage, isNull);
      expect(ctrl.loadErrorForGame('game-1'), '冒険記録の取得に失敗しました');
      expect(ctrl.entriesForGame('game-1').length, 2);
      expect(ctrl.entriesForGame('game-1').first.comment, '再取得失敗時フォールバック');
    });

    test(
      'UT-M17 (CR-M04-02): updateEntryDate の再取得失敗フォールバック再ソートと isSaving 競合ガード',
      () async {
        final repo = _InMemoryAdventureEntryRepository();
        final ctrl = AdventureRecordController(repository: repo);

        final older = (await ctrl.createEntry(
          gameId: 'game-1',
          playedOn: DateTime(2026, 11, 10),
          comment: '古い記録の感想',
          nextTimeMemo: '古い記録のメモ',
        ))!;
        final newer = (await ctrl.createEntry(
          gameId: 'game-1',
          playedOn: DateTime(2026, 11, 20),
          comment: '新しい記録の感想',
        ))!;

        // 1. updateEntryDate 成功後の getEntriesByGameId だけ失敗した場合、
        //    メモリキャッシュの該当要素を updatePlayedOn で差し替えて時系列順へ再ソートする
        repo.failOnLoad = true;
        final fallbackUpdated = await ctrl.updateEntryDate(
          gameId: 'game-1',
          entryId: older.id,
          playedOn: DateTime(2026, 11, 25),
        );
        expect(fallbackUpdated, isNotNull);
        expect(fallbackUpdated!.playedOn, DateTime(2026, 11, 25));
        expect(fallbackUpdated.comment, '古い記録の感想');
        expect(fallbackUpdated.nextTimeMemo, '古い記録のメモ');
        expect(fallbackUpdated.createdAt, older.createdAt);
        expect(ctrl.saveErrorMessage, isNull);
        expect(ctrl.loadErrorForGame('game-1'), '冒険記録の取得に失敗しました');
        expect(ctrl.entriesForGame('game-1').map((e) => e.id).toList(), [
          older.id,
          newer.id,
        ]);

        // 2. isSaving 競合ガード: 進行中に2重呼び出しされた場合は null を返し、リポジトリを2回呼ばない
        repo.failOnLoad = false;
        final countBefore = repo.updateDateCallCount;
        final completer = Completer<void>();
        repo.updateDateCompleter = completer;

        final firstFuture = ctrl.updateEntryDate(
          gameId: 'game-1',
          entryId: newer.id,
          playedOn: DateTime(2026, 11, 28),
        );
        expect(ctrl.isSaving, isTrue);

        final concurrentResult = await ctrl.updateEntryDate(
          gameId: 'game-1',
          entryId: older.id,
          playedOn: DateTime(2026, 11, 29),
        );
        expect(concurrentResult, isNull);
        expect(repo.updateDateCallCount, countBefore + 1);

        completer.complete();
        repo.updateDateCompleter = null;
        final firstResult = await firstFuture;
        expect(firstResult, isNotNull);
        expect(firstResult!.playedOn, DateTime(2026, 11, 28));
        expect(ctrl.isSaving, isFalse);
        expect(ctrl.entriesForGame('game-1').map((e) => e.id).toList(), [
          newer.id,
          older.id,
        ]);
      },
    );
  });

  group('SC-06 / SC-05 Widget Tests (WT-M01〜WT-M05)', () {
    testWidgets('WT-M01: SC-06 古書調UI・写真空状態・画像選択ボタン・ボタン高さ48dp以上', (
      tester,
    ) async {
      final game = Game.create(id: 'game-1', title: '遺跡のエコーズ');
      final repo = _InMemoryAdventureEntryRepository();
      final ctrl = AdventureRecordController(repository: repo);

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: AdventureEntryFormScreen(
            game: game,
            controller: ctrl,
            initialDate: DateTime(2026, 12, 1),
          ),
        ),
      );

      expect(find.text('冒険記録の登録'), findsOneWidget);
      expect(find.text('SC-06'), findsOneWidget);
      expect(find.text('遺跡のエコーズ'), findsOneWidget);
      expect(find.text('2026/12/01'), findsOneWidget);
      expect(
        find.byKey(const Key('adventure_photo_empty_state')),
        findsOneWidget,
      );
      expect(find.text('画像を選ぶ'), findsOneWidget);
      expect(find.text('次回プレイメモ（任意・非公開）'), findsOneWidget);

      final pickSize = tester.getSize(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      final saveSize = tester.getSize(
        find.byKey(const Key('adventure_save_button')),
      );
      final cancelSize = tester.getSize(
        find.byKey(const Key('adventure_cancel_button')),
      );
      expect(pickSize.height, greaterThanOrEqualTo(48));
      expect(saveSize.height, greaterThanOrEqualTo(48));
      expect(cancelSize.height, greaterThanOrEqualTo(48));
    });

    testWidgets('WT-M02: 感想・次回メモあり保存および任意項目省略保存がSC-05に反映される', (tester) async {
      final game = Game.create(id: 'game-1', title: '遺跡のエコーズ');
      final gameRepo = _InMemoryGameRepository();
      await gameRepo.saveGame(game);
      final gameCtrl = GameController(repository: gameRepo);
      await gameCtrl.loadGames();

      final entryRepo = _InMemoryAdventureEntryRepository();
      final entryCtrl = AdventureRecordController(repository: entryRepo);

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameDetailScreen(
            game: game,
            controller: gameCtrl,
            adventureRecordController: entryCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 初期は0件空状態
      expect(
        find.byKey(const Key('adventure_entries_empty_state')),
        findsOneWidget,
      );
      expect(find.text('0件'), findsOneWidget);

      // 1件目: 感想・次回メモありで保存
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '石橋を渡った\n綺麗な景色だった',
      );
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        '次は北の塔へ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('1件'), findsOneWidget);
      expect(find.text('石橋を渡った\n綺麗な景色だった'), findsOneWidget);
      expect(find.text('次は北の塔へ'), findsOneWidget);

      // 2件目: 任意項目省略（日付のみ）で保存
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('2件'), findsOneWidget);
      expect(find.text('日付のみの冒険記録'), findsOneWidget);
    });

    testWidgets('WT-M03: キャンセル時は保存されずSC-05へ戻り既存件数が変わらない', (tester) async {
      final game = Game.create(id: 'game-1', title: '遺跡のエコーズ');
      final gameRepo = _InMemoryGameRepository();
      await gameRepo.saveGame(game);
      final gameCtrl = GameController(repository: gameRepo);
      await gameCtrl.loadGames();

      final entryRepo = _InMemoryAdventureEntryRepository();
      final entryCtrl = AdventureRecordController(repository: entryRepo);

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameDetailScreen(
            game: game,
            controller: gameCtrl,
            adventureRecordController: entryCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '保存しないメモ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_cancel_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_cancel_button')));
      await tester.pumpAndSettle();

      expect(find.text('SC-05'), findsOneWidget);
      expect(find.text('0件'), findsOneWidget);
      expect(find.text('保存しないメモ'), findsNothing);
    });

    testWidgets('WT-M04: 保存失敗時はエラー通知を表示しSC-06に留まり入力内容を保持する', (tester) async {
      final game = Game.create(id: 'game-1', title: '遺跡のエコーズ');
      final entryRepo = _InMemoryAdventureEntryRepository()..failOnSave = true;
      final entryCtrl = AdventureRecordController(repository: entryRepo);

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: AdventureEntryFormScreen(game: game, controller: entryCtrl),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '消えてほしくない感想',
      );
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        '消えてほしくない次回メモ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('SC-06'), findsOneWidget);
      expect(find.text('冒険記録の保存に失敗しました'), findsOneWidget);
      expect(find.text('消えてほしくない感想'), findsOneWidget);
      expect(find.text('消えてほしくない次回メモ'), findsOneWidget);
    });

    testWidgets('WT-M05: SC-05 読み込み失敗時のエラー表示と再試行による復帰', (tester) async {
      final game = Game.create(id: 'game-1', title: '遺跡のエコーズ');
      final entryRepo = _InMemoryAdventureEntryRepository()..failOnLoad = true;
      final entryCtrl = AdventureRecordController(repository: entryRepo);

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameDetailScreen(
            game: game,
            adventureRecordController: entryCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('adventure_entries_error_state')),
        findsOneWidget,
      );
      expect(find.text('冒険記録の取得に失敗しました'), findsOneWidget);

      // 再試行で正常復帰
      entryRepo.failOnLoad = false;
      await tester.tap(find.byKey(const Key('adventure_entries_retry_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('adventure_entries_empty_state')),
        findsOneWidget,
      );
    });

    testWidgets('WT-M11: FR-M03 感想・出来事欄の改行アクション・任意案内・複数行改行保持表示・空欄/空白のみ保存', (
      tester,
    ) async {
      final game = Game.create(id: 'game-1', title: '遺跡のエコーズ');
      final gameRepo = _InMemoryGameRepository();
      await gameRepo.saveGame(game);
      final gameCtrl = GameController(repository: gameRepo);
      await gameCtrl.loadGames();

      final entryRepo = _InMemoryAdventureEntryRepository();
      final entryCtrl = AdventureRecordController(repository: entryRepo);

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameDetailScreen(
            game: game,
            controller: gameCtrl,
            adventureRecordController: entryCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // SC-06 を開いて感想・出来事入力欄の仕様を確認
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('感想・出来事（任意）'), findsOneWidget);
      expect(find.text('空欄のままでも保存できます。改行もそのまま残ります。'), findsOneWidget);

      final commentField = tester.widget<TextField>(
        find.byKey(const Key('adventure_comment_field')),
      );
      expect(commentField.keyboardType, TextInputType.multiline);
      expect(commentField.textInputAction, TextInputAction.newline);

      // 1件目: 連続空行を含む複数行の感想を保存
      const multilineText = '1行目：森の遺跡へ入った\n\n2段落目：古い石碑を読んだ\n  ・鍵を入手';
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        multilineText,
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await tester.pumpAndSettle();

      final firstEntry = entryCtrl.entriesForGame(game.id).first;
      final commentTextWidget = tester.widget<Text>(
        find.byKey(Key('adventure_entry_comment_${firstEntry.id}')),
      );
      expect(commentTextWidget.data, multilineText);
      expect(commentTextWidget.maxLines, isNull);
      expect(commentTextWidget.overflow, isNull);

      // 2件目: 空白・改行のみの入力でもエラーにならず空欄保存され、空の感想ブロックは出ない
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '   \n　\n ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('2件'), findsOneWidget);
      final blankEntry = entryCtrl
          .entriesForGame(game.id)
          .firstWhere((e) => e.id != firstEntry.id);
      expect(blankEntry.comment, isNull);
      expect(
        find.byKey(Key('adventure_entry_comment_${blankEntry.id}')),
        findsNothing,
      );
      expect(find.text('日付のみの冒険記録'), findsOneWidget);
    });

    testWidgets(
      'WT-M12: FR-M04 SC-05 の「日付を変更」で日付・時系列順・最終記録日が更新され、キャンセル・エラー時は既存表示を保持する',
      (tester) async {
        final game = Game.create(id: 'game-1', title: '時の冒険譚');
        final gameRepo = _InMemoryGameRepository();
        await gameRepo.saveGame(game);
        final gameCtrl = GameController(repository: gameRepo);
        await gameCtrl.loadGames();

        final entryRepo = _InMemoryAdventureEntryRepository();
        final entryCtrl = AdventureRecordController(repository: entryRepo);

        final older = (await entryCtrl.createEntry(
          gameId: game.id,
          playedOn: DateTime(2026, 11, 10),
          comment: '古い記録の感想',
          nextTimeMemo: '古い記録の次回メモ',
        ))!;
        final newer = (await entryCtrl.createEntry(
          gameId: game.id,
          playedOn: DateTime(2026, 11, 20),
          comment: '新しい記録の感想',
        ))!;

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameDetailScreen(
              game: game,
              controller: gameCtrl,
              adventureRecordController: entryCtrl,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 初期状態: 最終記録日は 2026/11/20、並び順は newer -> older
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('game_detail_last_adventure_date')),
              )
              .data,
          '2026/11/20',
        );
        expect(
          tester
              .getTopLeft(find.byKey(Key('adventure_entry_card_${newer.id}')))
              .dy,
          lessThan(
            tester
                .getTopLeft(find.byKey(Key('adventure_entry_card_${older.id}')))
                .dy,
          ),
        );

        // 1. キャンセル時は変更されない
        final editOlderBtn = find.byKey(
          Key('adventure_entry_edit_date_${older.id}'),
        );
        expect(tester.getSize(editOlderBtn).height, greaterThanOrEqualTo(48));
        await tester.ensureVisible(editOlderBtn);
        await tester.pumpAndSettle();
        await tester.tap(editOlderBtn);
        await tester.pumpAndSettle();
        // CR-M04-01 回帰: ピッカー表示中は日付変更ボタンが無効化され多重起動しない
        expect(tester.widget<OutlinedButton>(editOlderBtn).onPressed, isNull);
        await tester.tap(find.text('25'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('キャンセル'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<OutlinedButton>(editOlderBtn).onPressed,
          isNotNull,
        );

        expect(
          tester
              .widget<Text>(find.byKey(Key('adventure_entry_date_${older.id}')))
              .data,
          '2026/11/10',
        );

        // 2. 正常変更: older を 11/25 にすると先頭へ移動し最終記録日も更新され、感想・次回メモが保持される
        await tester.tap(editOlderBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('25'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('決定'));
        await tester.pumpAndSettle();

        expect(find.text('冒険日を更新しました'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(Key('adventure_entry_date_${older.id}')))
              .data,
          '2026/11/25',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('game_detail_last_adventure_date')),
              )
              .data,
          '2026/11/25',
        );
        expect(
          tester
              .getTopLeft(find.byKey(Key('adventure_entry_card_${older.id}')))
              .dy,
          lessThan(
            tester
                .getTopLeft(find.byKey(Key('adventure_entry_card_${newer.id}')))
                .dy,
          ),
        );
        expect(find.text('古い記録の感想'), findsOneWidget);
        expect(find.text('古い記録の次回メモ'), findsOneWidget);

        // 3. 更新失敗時は封蝋エラー通知を表示し、既存表示を保持する
        entryRepo.failOnUpdateDate = true;
        final editNewerBtn = find.byKey(
          Key('adventure_entry_edit_date_${newer.id}'),
        );
        await tester.ensureVisible(editNewerBtn);
        await tester.pumpAndSettle();
        await tester.tap(editNewerBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('28'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('決定'));
        await tester.pumpAndSettle();

        expect(find.text('冒険日の更新に失敗しました'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(Key('adventure_entry_date_${newer.id}')))
              .data,
          '2026/11/20',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('game_detail_last_adventure_date')),
              )
              .data,
          '2026/11/25',
        );
      },
    );

    test(
      'UT-M19 (Controller): latestNextTimeMemoEntryForGame が直近有効メモを返し未登録時は null・日付修正に追従する',
      () async {
        final repo = _InMemoryAdventureEntryRepository();
        final ctrl = AdventureRecordController(repository: repo);

        // 未登録ゲームは null
        expect(ctrl.latestNextTimeMemoEntryForGame('game-1'), isNull);

        // メモ未入力のみの記録でも null
        await ctrl.createEntry(
          gameId: 'game-1',
          playedOn: DateTime(2026, 11, 20),
          comment: 'メモなし記録',
          nextTimeMemo: '   \n\u3000',
        );
        expect(ctrl.latestNextTimeMemoEntryForGame('game-1'), isNull);

        // 過去日にメモあり記録を登録すると参照対象になる
        final memoEntry = await ctrl.createEntry(
          gameId: 'game-1',
          playedOn: DateTime(2026, 11, 10),
          nextTimeMemo: '過去日の次回メモ',
        );
        expect(
          ctrl.latestNextTimeMemoEntryForGame('game-1')?.id,
          memoEntry!.id,
        );

        // より新しい日付のメモあり記録を登録するとそちらが直近になる
        final newerMemoEntry = await ctrl.createEntry(
          gameId: 'game-1',
          playedOn: DateTime(2026, 11, 18),
          nextTimeMemo: '新しい次回メモ',
        );
        expect(
          ctrl.latestNextTimeMemoEntryForGame('game-1')?.id,
          newerMemoEntry!.id,
        );

        // 日付修正で memoEntry を最新日付にすると追従する
        await ctrl.updateEntryDate(
          gameId: 'game-1',
          entryId: memoEntry.id,
          playedOn: DateTime(2026, 12, 1),
        );
        expect(ctrl.latestNextTimeMemoEntryForGame('game-1')?.id, memoEntry.id);
      },
    );

    testWidgets('WT-M13: SC-06 次回プレイメモの任意案内・複数行改行保持保存と SC-05 再表示・未入力時非表示', (
      tester,
    ) async {
      final entryRepo = _InMemoryAdventureEntryRepository();
      final adventureCtrl = AdventureRecordController(repository: entryRepo);
      final game = Game.create(id: 'game-memo-wt', title: '次回メモ検証ゲーム');

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameDetailScreen(
            game: game,
            adventureRecordController: adventureCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. SC-06 を開き、次回プレイメモ欄の非公開表記・任意案内・multiline/newline を確認
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('次回プレイメモ（任意・非公開）'), findsOneWidget);
      expect(find.text('空欄のままでも保存できます。次回再開するときの目安になります。'), findsOneWidget);

      final memoField = tester.widget<TextField>(
        find.byKey(const Key('adventure_next_memo_field')),
      );
      expect(memoField.keyboardType, TextInputType.multiline);
      expect(memoField.textInputAction, TextInputAction.newline);

      // 複数行の次回メモを入力して保存
      const savedMemo = '1. 王都の鍛冶屋で剣を強化\n\n2. 北の遺跡の封印を解く';
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        savedMemo,
      );
      final saveBtn = find.byKey(const Key('adventure_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final firstEntry = adventureCtrl.entriesForGame(game.id).first;
      expect(
        find.byKey(Key('adventure_entry_next_memo_section_${firstEntry.id}')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(Key('adventure_entry_next_memo_${firstEntry.id}')),
            )
            .data,
        savedMemo,
      );
      expect(
        adventureCtrl.latestNextTimeMemoEntryForGame(game.id)?.nextTimeMemo,
        savedMemo,
      );

      // 2. 次回メモを空白のみで保存してもエラーにならず、該当カードにメモ欄や架空の予定を表示しない
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '次回メモ未入力の記録',
      );
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        '   \n\u3000',
      );
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final entries = adventureCtrl.entriesForGame(game.id);
      expect(entries.length, 2);
      final blankMemoEntry = entries.firstWhere((e) => e.id != firstEntry.id);
      expect(blankMemoEntry.nextTimeMemo, isNull);
      expect(
        find.byKey(
          Key('adventure_entry_next_memo_section_${blankMemoEntry.id}'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(Key('adventure_entry_next_memo_${blankMemoEntry.id}')),
        findsNothing,
      );
      // 既存のメモ付き記録は保持されたまま
      expect(
        find.byKey(Key('adventure_entry_next_memo_section_${firstEntry.id}')),
        findsOneWidget,
      );
    });

    test('UT-M22: Controller 編集・削除の異常系保護と isBusy による多重操作防止', () async {
      final repo = _InMemoryAdventureEntryRepository();
      final ctrl = AdventureRecordController(repository: repo);

      final created = await ctrl.createEntry(
        gameId: 'game-busy',
        playedOn: DateTime(2026, 12, 1),
        comment: '初期感想',
        nextTimeMemo: '初期メモ',
      );
      expect(created, isNotNull);

      // 1. 削除実行中（isBusy == true）は作成・更新・日付変更・二重削除が抑止される
      repo.deleteEntryCompleter = Completer<void>();
      final deleteFuture = ctrl.deleteEntry(
        gameId: 'game-busy',
        entryId: created!.id,
      );
      expect(ctrl.isDeleting, isTrue);
      expect(ctrl.isBusy, isTrue);

      expect(
        await ctrl.createEntry(
          gameId: 'game-busy',
          playedOn: DateTime(2026, 12, 2),
        ),
        isNull,
      );
      expect(
        await ctrl.updateEntry(
          originalEntry: created,
          playedOn: DateTime(2026, 12, 2),
          keptExistingAssets: const [],
        ),
        isNull,
      );
      expect(
        await ctrl.updateEntryDate(
          gameId: 'game-busy',
          entryId: created.id,
          playedOn: DateTime(2026, 12, 2),
        ),
        isNull,
      );
      expect(
        await ctrl.deleteEntry(gameId: 'game-busy', entryId: created.id),
        isFalse,
      );

      repo.deleteEntryCompleter!.complete();
      repo.deleteEntryCompleter = null;
      expect(await deleteFuture, isTrue);
      expect(ctrl.isBusy, isFalse);
      expect(ctrl.entriesForGame('game-busy'), isEmpty);

      // 2. 対象未存在・DB 失敗時は既存キャッシュが保持されエラーメッセージが設定される
      final e2 = await ctrl.createEntry(
        gameId: 'game-busy',
        playedOn: DateTime(2026, 12, 3),
        comment: '守る記録',
        nextTimeMemo: '守るメモ',
      );
      repo.failOnUpdateEntryMissing = true;
      expect(
        await ctrl.updateEntry(
          originalEntry: e2!,
          playedOn: DateTime(2026, 12, 4),
          comment: '変更後',
          keptExistingAssets: const [],
        ),
        isNull,
      );
      expect(ctrl.saveErrorMessage, '対象の冒険記録が見つからないため更新できませんでした');
      expect(ctrl.entriesForGame('game-busy').first.comment, '守る記録');
      repo.failOnUpdateEntryMissing = false;

      repo.failOnDeleteEntry = true;
      expect(
        await ctrl.deleteEntry(gameId: 'game-busy', entryId: e2.id),
        isFalse,
      );
      expect(ctrl.deleteErrorMessage, '冒険記録の削除に失敗しました');
      expect(ctrl.entriesForGame('game-busy').length, 1);
    });

    testWidgets('WT-M14: SC-05 編集/削除ボタン・SC-06 編集モード・削除確認ダイアログのキャンセル維持と確定削除', (
      tester,
    ) async {
      final entryRepo = _InMemoryAdventureEntryRepository();
      final adventureCtrl = AdventureRecordController(repository: entryRepo);
      final game = Game.create(id: 'game-ed-wt', title: '編集削除検証ゲーム');

      final entry = await adventureCtrl.createEntry(
        gameId: game.id,
        playedOn: DateTime(2026, 12, 1),
        comment: '元の感想テキスト',
        nextTimeMemo: '元の次回メモ',
      );
      expect(entry, isNotNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: GameDetailScreen(
            game: game,
            adventureRecordController: adventureCtrl,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. 編集・削除ボタンが表示されタップ領域 48dp 以上であること
      final editBtn = find.byKey(Key('adventure_entry_edit_${entry!.id}'));
      final deleteBtn = find.byKey(Key('adventure_entry_delete_${entry.id}'));
      expect(editBtn, findsOneWidget);
      expect(deleteBtn, findsOneWidget);
      expect(tester.getSize(editBtn).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(deleteBtn).height, greaterThanOrEqualTo(48));

      // 2. 編集画面を開き既存値が初期表示されること → 変更してキャンセルで維持されること
      await tester.ensureVisible(editBtn);
      await tester.pumpAndSettle();
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.text('冒険記録の編集'), findsOneWidget);
      expect(find.text('更新する'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('adventure_comment_field')))
            .controller
            ?.text,
        '元の感想テキスト',
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('adventure_next_memo_field')),
            )
            .controller
            ?.text,
        '元の次回メモ',
      );

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        'キャンセルされる変更',
      );
      final cancelBtn = find.byKey(const Key('adventure_cancel_button'));
      await tester.ensureVisible(cancelBtn);
      await tester.tap(cancelBtn);
      await tester.pumpAndSettle();

      expect(find.text('元の感想テキスト'), findsOneWidget);
      expect(find.text('キャンセルされる変更'), findsNothing);

      // 3. 再度編集画面を開き、感想と次回メモを更新して保存すると SC-05 に即時反映される
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '更新後の感想テキスト',
      );
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        '更新後の次回メモ',
      );
      final saveBtn = find.byKey(const Key('adventure_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.text('冒険記録を更新しました'), findsOneWidget);
      expect(find.text('更新後の感想テキスト'), findsOneWidget);
      expect(find.text('更新後の次回メモ'), findsOneWidget);

      // 4. 削除確認ダイアログでキャンセルするとデータが維持される
      await tester.ensureVisible(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('冒険記録を削除しますか？'), findsOneWidget);
      expect(
        find.byKey(const Key('adventure_entry_delete_target_summary')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('adventure_entry_delete_cancel_button')),
      );
      await tester.pumpAndSettle();

      expect(adventureCtrl.entriesForGame(game.id).length, 1);
      expect(find.text('更新後の感想テキスト'), findsOneWidget);

      // 5. 削除確定で最後の 1 件を削除すると 0 件空状態・未記録になる
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('adventure_entry_delete_confirm_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('冒険記録を削除しました'), findsOneWidget);
      expect(
        find.byKey(const Key('adventure_entries_empty_state')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('game_detail_adventure_count')))
            .data,
        '0件',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('game_detail_last_adventure_date')),
            )
            .data,
        '未記録',
      );
    });

    test(
      'UT-M22 (SEC-M06-01): DBコミット後の deleteManagedFiles 例外時にロールバック誤発動せず更新成功を維持する',
      () async {
        final repo = _InMemoryAdventureEntryRepository();
        final failingDeleteStorage = _ThrowingDeleteMediaStorageService();
        final ctrl = AdventureRecordController(
          repository: repo,
          mediaStorageService: failingDeleteStorage,
        );

        final oldAsset = MediaAsset.create(
          id: 'm-old-sec',
          entryId: 'e-sec-1',
          originalPath: 'media/original/m-old-sec.png',
          mimeType: 'image/png',
          fileSizeBytes: 120,
          sortOrder: 0,
        );
        final original = AdventureEntry.create(
          id: 'e-sec-1',
          gameId: 'g-sec',
          playedOn: DateTime(2026, 12, 1),
          comment: '初期',
          mediaAssets: [oldAsset],
        );
        await repo.saveEntry(original);
        await ctrl.loadEntriesForGame('g-sec');

        final updated = await ctrl.updateEntry(
          originalEntry: original,
          playedOn: DateTime(2026, 12, 2),
          comment: '更新後',
          keptExistingAssets: const [],
          newlySelectedImages: const [
            SelectedImageCandidate(
              sourcePath: '/tmp/new.png',
              displayName: 'new.png',
            ),
          ],
        );
        expect(updated, isNotNull);
        expect(updated!.mediaAssets.length, 1);
        expect(failingDeleteStorage.deletedBatches.length, 1);
        expect(
          failingDeleteStorage.deletedBatches.single,
          contains(oldAsset.originalPath),
        );
        expect(
          failingDeleteStorage.deletedBatches.single,
          isNot(contains(updated.mediaAssets.first.originalPath)),
        );
        expect(ctrl.entriesForGame('g-sec').first.comment, '更新後');
      },
    );

    testWidgets(
      'WT-M14 (CR-TMGR-98-01): 絵文字入り40文字超の抜粋と写真のみ記録の削除確認ダイアログ表示が安全に動作する',
      (tester) async {
        final entryRepo = _InMemoryAdventureEntryRepository();
        final adventureCtrl = AdventureRecordController(repository: entryRepo);
        final game = Game.create(id: 'game-emoji-wt', title: '抜粋検証ゲーム');

        final emojiEntry = AdventureEntry.create(
          id: 'e-emoji',
          gameId: game.id,
          playedOn: DateTime(2026, 12, 5),
          comment: '${'あ' * 39}🎮🎉追加テキスト',
        );
        final photoOnlyEntry = AdventureEntry.create(
          id: 'e-photo-only',
          gameId: game.id,
          playedOn: DateTime(2026, 12, 4),
          mediaAssets: [
            MediaAsset.create(
              id: 'm-po-1',
              entryId: 'e-photo-only',
              originalPath: 'media/original/m-po-1.png',
              mimeType: 'image/png',
              fileSizeBytes: 100,
              sortOrder: 0,
            ),
          ],
        );
        await entryRepo.saveEntry(emojiEntry);
        await entryRepo.saveEntry(photoOnlyEntry);

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameDetailScreen(
              game: game,
              adventureRecordController: adventureCtrl,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 絵文字境界でも文字化けせず抜粋表示される
        final delEmoji = find.byKey(
          Key('adventure_entry_delete_${emojiEntry.id}'),
        );
        await tester.ensureVisible(delEmoji);
        await tester.tap(delEmoji);
        await tester.pumpAndSettle();
        final emojiDetail = tester
            .widget<Text>(
              find.byKey(const Key('adventure_entry_delete_target_detail')),
            )
            .data;
        expect(emojiDetail, contains('🎮…'));
        await tester.tap(
          find.byKey(const Key('adventure_entry_delete_cancel_button')),
        );
        await tester.pumpAndSettle();

        // 写真のみ記録は「写真のみの冒険記録」と表示される
        final delPhoto = find.byKey(
          Key('adventure_entry_delete_${photoOnlyEntry.id}'),
        );
        await tester.ensureVisible(delPhoto);
        await tester.tap(delPhoto);
        await tester.pumpAndSettle();
        final photoDetail = tester
            .widget<Text>(
              find.byKey(const Key('adventure_entry_delete_target_detail')),
            )
            .data;
        expect(photoDetail, contains('写真のみの冒険記録'));
        await tester.tap(
          find.byKey(const Key('adventure_entry_delete_cancel_button')),
        );
        await tester.pumpAndSettle();
      },
    );
  });

  group('FR-M07 / TMGR-51 / TMGR-101 Widget Tests (WT-M15)', () {
    testWidgets(
      'WT-M15: SC-06 任意保存案内・全空/空白のみ保存・写真エラー後の日付のみ保存・編集全クリア・SC-05 日付のみ表示キー',
      (tester) async {
        final game = Game.create(id: 'game-m15', title: '霧の図書館');
        final gameRepo = _InMemoryGameRepository();
        await gameRepo.saveGame(game);
        final gameCtrl = GameController(repository: gameRepo);
        await gameCtrl.loadGames();

        final entryRepo = _InMemoryAdventureEntryRepository();
        final picker = _StubAdventureImagePicker();
        final storage = _RecordingMediaStorageService();
        final adventureCtrl = AdventureRecordController(
          repository: entryRepo,
          imagePicker: picker,
          mediaStorageService: storage,
        );

        // 既存の写真・感想・次回メモ付き記録を1件用意
        final existingWithAll = AdventureEntry.create(
          id: 'entry-existing-full',
          gameId: game.id,
          playedOn: DateTime(2026, 12, 10),
          comment: '既存の感想',
          nextTimeMemo: '既存の次回メモ',
          mediaAssets: [
            MediaAsset.create(
              id: 'media-existing-1',
              entryId: 'entry-existing-full',
              originalPath: 'media/original/media-existing-1.png',
              mimeType: 'image/png',
              fileSizeBytes: 128,
              sortOrder: 0,
            ),
          ],
          now: DateTime(2026, 12, 10, 10, 0),
        );
        await entryRepo.saveEntry(existingWithAll);

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameDetailScreen(
              game: game,
              controller: gameCtrl,
              adventureRecordController: adventureCtrl,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 既存記録（写真・感想・メモあり）には日付のみ表示が出ない
        expect(
          find.byKey(Key('adventure_entry_date_only_${existingWithAll.id}')),
          findsNothing,
        );

        // 1. SC-06 を開き、任意保存案内が表示されること・全未入力で必須エラーなく保存できること
        await tester.tap(
          find.byKey(const Key('game_detail_add_adventure_button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('adventure_form_optional_guidance')),
          findsOneWidget,
        );
        expect(find.text('思い出は、短い一言からでも、写真や文章なしの日付だけでも残せます。'), findsOneWidget);
        expect(
          find.byKey(const Key('adventure_photo_empty_state')),
          findsOneWidget,
        );

        await tester.ensureVisible(
          find.byKey(const Key('adventure_save_button')),
        );
        await tester.tap(find.byKey(const Key('adventure_save_button')));
        await tester.pumpAndSettle();

        expect(find.text('冒険記録を保存しました'), findsOneWidget);
        expect(find.text('2件'), findsOneWidget);

        final entriesAfterBlank = adventureCtrl.entriesForGame(game.id);
        final blankEntry = entriesAfterBlank.firstWhere(
          (e) => e.id != existingWithAll.id,
        );
        expect(blankEntry.comment, isNull);
        expect(blankEntry.nextTimeMemo, isNull);
        expect(blankEntry.mediaAssets, isEmpty);
        expect(blankEntry.isDateOnly, isTrue);

        expect(
          find.byKey(Key('adventure_entry_date_only_${blankEntry.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('adventure_entry_comment_${blankEntry.id}')),
          findsNothing,
        );
        expect(
          find.byKey(Key('adventure_entry_next_memo_section_${blankEntry.id}')),
          findsNothing,
        );
        expect(
          find.byKey(Key('adventure_entry_media_gallery_${blankEntry.id}')),
          findsNothing,
        );

        // 2. 空白・全角スペース・改行のみ + 写真選択エラー（取消 → アクセス拒否 → 読込失敗）の直後でも
        //    写真なし・文章なしで日付のみ保存を完了できる
        await tester.tap(
          find.byKey(const Key('game_detail_add_adventure_button')),
        );
        await tester.pumpAndSettle();

        // 取消
        picker.nextResult = AdventureImagePickResult.cancelled();
        await tester.ensureVisible(
          find.byKey(const Key('adventure_photo_pick_button')),
        );
        await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('adventure_photo_error_banner')),
          findsNothing,
        );

        // アクセス拒否
        picker.nextResult = AdventureImagePickResult.accessDenied(
          '写真へのアクセスが許可されていません。端末の設定から許可してください。',
        );
        await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('adventure_photo_error_banner')),
          findsOneWidget,
        );

        // 読込失敗
        picker.nextResult = AdventureImagePickResult.readFailed(
          '画像の読み込みに失敗しました。別の画像でお試しください。',
        );
        await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('adventure_photo_error_banner')),
          findsOneWidget,
        );

        // 空白・全角スペース・改行のみを入力して保存
        await tester.ensureVisible(
          find.byKey(const Key('adventure_comment_field')),
        );
        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '  \u3000\n\n ',
        );
        await tester.ensureVisible(
          find.byKey(const Key('adventure_next_memo_field')),
        );
        await tester.enterText(
          find.byKey(const Key('adventure_next_memo_field')),
          '\n\t\u3000',
        );
        await tester.ensureVisible(
          find.byKey(const Key('adventure_save_button')),
        );
        await tester.tap(find.byKey(const Key('adventure_save_button')));
        await tester.pumpAndSettle();

        expect(find.text('3件'), findsOneWidget);
        final whitespaceEntry = adventureCtrl
            .entriesForGame(game.id)
            .firstWhere(
              (e) => e.id != existingWithAll.id && e.id != blankEntry.id,
            );
        expect(whitespaceEntry.comment, isNull);
        expect(whitespaceEntry.nextTimeMemo, isNull);
        expect(whitespaceEntry.isDateOnly, isTrue);
        expect(
          find.byKey(Key('adventure_entry_date_only_${whitespaceEntry.id}')),
          findsOneWidget,
        );

        // 3. 編集モードで既存記録の写真・感想・次回メモをすべて外し・空欄にして更新しても必須エラーとならない
        final editButton = find.byKey(
          Key('adventure_entry_edit_${existingWithAll.id}'),
        );
        await tester.ensureVisible(editButton);
        await tester.tap(editButton);
        await tester.pumpAndSettle();

        final removeExistingPhoto = find.byKey(
          const Key('adventure_existing_photo_remove_media-existing-1'),
        );
        await tester.ensureVisible(removeExistingPhoto);
        await tester.tap(removeExistingPhoto);
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('adventure_comment_field')),
        );
        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '',
        );
        await tester.ensureVisible(
          find.byKey(const Key('adventure_next_memo_field')),
        );
        await tester.enterText(
          find.byKey(const Key('adventure_next_memo_field')),
          '   ',
        );
        await tester.ensureVisible(
          find.byKey(const Key('adventure_save_button')),
        );
        await tester.tap(find.byKey(const Key('adventure_save_button')));
        await tester.pumpAndSettle();

        expect(find.text('冒険記録を更新しました'), findsOneWidget);
        final updatedExisting = adventureCtrl
            .entriesForGame(game.id)
            .firstWhere((e) => e.id == existingWithAll.id);
        expect(updatedExisting.comment, isNull);
        expect(updatedExisting.nextTimeMemo, isNull);
        expect(updatedExisting.mediaAssets, isEmpty);
        expect(updatedExisting.isDateOnly, isTrue);
        expect(storage.deletedBatches, [
          ['media/original/media-existing-1.png'],
        ]);
        expect(
          find.byKey(Key('adventure_entry_date_only_${existingWithAll.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('adventure_entry_comment_${existingWithAll.id}')),
          findsNothing,
        );
        expect(
          find.byKey(
            Key('adventure_entry_next_memo_section_${existingWithAll.id}'),
          ),
          findsNothing,
        );
      },
    );
  });
}

class _StubAdventureImagePicker implements AdventureImagePicker {
  AdventureImagePickResult nextResult = AdventureImagePickResult.cancelled();

  @override
  Future<AdventureImagePickResult> pickImages() async => nextResult;
}

class _RecordingMediaStorageService implements MediaStorageService {
  final List<List<String>> deletedBatches = [];

  @override
  Future<void> validateCandidateFile(String sourcePath) async {}

  @override
  Future<MediaAsset> importImage({
    required String mediaId,
    required String entryId,
    required String sourcePath,
    required int sortOrder,
    DateTime? now,
  }) async {
    return MediaAsset.create(
      id: mediaId,
      entryId: entryId,
      originalPath: 'media/original/$mediaId.png',
      mimeType: 'image/png',
      fileSizeBytes: 128,
      sortOrder: sortOrder,
      now: now,
    );
  }

  @override
  Future<void> deleteManagedFiles(Iterable<String> relativePaths) async {
    deletedBatches.add(relativePaths.toList());
  }

  @override
  Future<String?> resolveManagedFilePath(String relativePath) async => null;
}

class _ThrowingDeleteMediaStorageService implements MediaStorageService {
  final List<List<String>> deletedBatches = [];

  @override
  Future<void> validateCandidateFile(String sourcePath) async {}

  @override
  Future<MediaAsset> importImage({
    required String mediaId,
    required String entryId,
    required String sourcePath,
    required int sortOrder,
    DateTime? now,
  }) async {
    return MediaAsset.create(
      id: mediaId,
      entryId: entryId,
      originalPath: 'media/original/$mediaId.png',
      mimeType: 'image/png',
      fileSizeBytes: 128,
      sortOrder: sortOrder,
      now: now,
    );
  }

  @override
  Future<void> deleteManagedFiles(Iterable<String> relativePaths) async {
    deletedBatches.add(relativePaths.toList());
    throw Exception('simulated post-commit file delete io error');
  }

  @override
  Future<String?> resolveManagedFilePath(String relativePath) async => null;
}
