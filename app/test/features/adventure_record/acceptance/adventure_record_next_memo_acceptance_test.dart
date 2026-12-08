import 'dart:io';

import 'package:app/app/database/app_database.dart';
import 'package:app/features/adventure_record/data/local_adventure_entry_repository.dart';
import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/adventure_entry_repository.dart';
import 'package:app/features/adventure_record/domain/adventure_image_picker.dart';
import 'package:app/features/adventure_record/presentation/adventure_record_controller.dart';
import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const List<int> _pngBytes = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

class _ScriptedImagePicker implements AdventureImagePicker {
  final List<AdventureImagePickResult> queue = [];

  @override
  Future<AdventureImagePickResult> pickImages() async {
    if (queue.isEmpty) {
      return AdventureImagePickResult.cancelled();
    }
    return queue.removeAt(0);
  }
}

class _FailingSaveRepository implements AdventureEntryRepository {
  _FailingSaveRepository(this._inner);

  final AdventureEntryRepository _inner;
  bool failNextSave = false;

  @override
  Future<int> countEntriesByGameId(String gameId) =>
      _inner.countEntriesByGameId(gameId);

  @override
  Future<void> deleteEntriesByGameId(String gameId) =>
      _inner.deleteEntriesByGameId(gameId);

  @override
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) =>
      _inner.getEntriesByGameId(gameId);

  @override
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId) =>
      _inner.getLatestEntryWithNextTimeMemo(gameId);

  @override
  Future<void> saveEntry(AdventureEntry entry) async {
    if (failNextSave) {
      failNextSave = false;
      throw Exception('simulated db write failure');
    }
    await _inner.saveEntry(entry);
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
}

Future<void> _settleWithRealIo(WidgetTester tester) async {
  for (var i = 0; i < 50; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    if (i >= 5 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('FR-M05 / TMGR-49 / TMGR-97 受入テスト (AT-M14〜AT-M15)', () {
    late Directory tempDir;
    late Directory appDocsDir;
    late Directory galleryDir;
    late String dbPath;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tmgr97_acceptance_');
      appDocsDir = Directory(p.join(tempDir.path, 'app_docs'));
      galleryDir = Directory(p.join(tempDir.path, 'gallery'));
      await appDocsDir.create(recursive: true);
      await galleryDir.create(recursive: true);
      dbPath = p.join(tempDir.path, 'games.db');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets('AT-M14: 次回メモ任意保存・再表示・再起動復元・基本再開カード参照IF・未入力時架空予定非表示・既存記録保全', (
      tester,
    ) async {
      final originalPhoto = File(p.join(galleryDir.path, 'existing.png'));
      await tester.runAsync(() => originalPhoto.writeAsBytes(_pngBytes));

      final db1 = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      final storage1 = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final entryRepo1 = LocalAdventureEntryRepository(
        database: db1,
        mediaStorageService: storage1,
      );
      final gameRepo1 = LocalGameRepository(database: db1);
      final picker1 = _ScriptedImagePicker();
      final gameCtrl1 = GameController(
        repository: gameRepo1,
        relatedRecordGateway: entryRepo1,
      );
      final adventureCtrl1 = AdventureRecordController(
        repository: entryRepo1,
        imagePicker: picker1,
        mediaStorageService: storage1,
      );

      // 既存ゲームA（既存画像付き記録あり）とゲームB（メモ未登録）を準備
      final gameA = await tester.runAsync(
        () => gameCtrl1.registerGame(title: '次回メモ対象RPG', platform: 'Switch'),
      );
      final gameB = await tester.runAsync(
        () => gameCtrl1.registerGame(title: 'メモ未登録ゲーム', platform: 'Steam'),
      );
      expect(gameA, isNotNull);
      expect(gameB, isNotNull);

      final existingEntry = await tester.runAsync(
        () => adventureCtrl1.createEntry(
          gameId: gameA!.id,
          playedOn: DateTime(2026, 11, 20),
          comment: '既存の感想記録',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: originalPhoto.path,
              displayName: 'existing.png',
            ),
          ],
        ),
      );
      expect(existingEntry, isNotNull);
      final existingManagedPath = await tester.runAsync(
        () => storage1.resolveManagedFilePath(
          existingEntry!.mediaAssets.first.originalPath,
        ),
      );
      expect(existingManagedPath, isNotNull);

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl1,
          adventureRecordController: adventureCtrl1,
        ),
      );
      await _settleWithRealIo(tester);

      // ゲームA詳細を開く
      await tester.tap(find.text('次回メモ対象RPG'));
      await _settleWithRealIo(tester);

      // 既存記録には次回メモ欄が表示されないこと（架空の予定を表示しない）
      expect(
        find.byKey(
          Key('adventure_entry_next_memo_section_${existingEntry!.id}'),
        ),
        findsNothing,
      );

      // 1. 次回プレイメモ（複数行・\r\n混在）を入力して保存
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      const rawMemo = '・宿屋で回復する\r\n\r\n・北の洞窟ボスへ再挑戦';
      const expectedMemo = '・宿屋で回復する\n\n・北の洞窟ボスへ再挑戦';
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '洞窟入口まで到達',
      );
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        rawMemo,
      );
      final saveBtn = find.byKey(const Key('adventure_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await _settleWithRealIo(tester);

      final entriesAfterMemo = adventureCtrl1.entriesForGame(gameA!.id);
      expect(entriesAfterMemo.length, 2);
      final memoEntry = entriesAfterMemo.firstWhere(
        (e) => e.id != existingEntry.id,
      );
      expect(memoEntry.nextTimeMemo, expectedMemo);

      // SC-05 で保存した次回メモが再表示されること
      expect(
        find.byKey(Key('adventure_entry_next_memo_section_${memoEntry.id}')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(Key('adventure_entry_next_memo_${memoEntry.id}')),
            )
            .data,
        expectedMemo,
      );

      // 2. 次回メモ未入力の記録を追加保存してもエラーにならず、架空の予定を表示しないこと
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        'メモ未入力の記録',
      );
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await _settleWithRealIo(tester);

      final entriesAfterBlank = adventureCtrl1.entriesForGame(gameA.id);
      expect(entriesAfterBlank.length, 3);
      final blankEntry = entriesAfterBlank.firstWhere(
        (e) => e.id != existingEntry.id && e.id != memoEntry.id,
      );
      expect(blankEntry.nextTimeMemo, isNull);
      expect(
        find.byKey(Key('adventure_entry_next_memo_section_${blankEntry.id}')),
        findsNothing,
      );

      // 基本再開カード参照IF: 最新記録が未入力でも直近の有効メモ（memoEntry）を参照でき、別ゲームBは null
      expect(
        adventureCtrl1.latestNextTimeMemoEntryForGame(gameA.id)?.id,
        memoEntry.id,
      );
      final repoLatestA = await tester.runAsync(
        () => entryRepo1.getLatestEntryWithNextTimeMemo(gameA.id),
      );
      expect(repoLatestA?.id, memoEntry.id);
      expect(repoLatestA?.nextTimeMemo, expectedMemo);

      final repoLatestB = await tester.runAsync(
        () => entryRepo1.getLatestEntryWithNextTimeMemo(gameB!.id),
      );
      expect(repoLatestB, isNull);

      // 3. DB再オープン（アプリ再起動相当）後も保存メモ・未入力状態・既存記録・添付画像・元画像が保持されること
      await tester.runAsync(() => db1.close());

      final db2 = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      final storage2 = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final entryRepo2 = LocalAdventureEntryRepository(
        database: db2,
        mediaStorageService: storage2,
      );
      final gameRepo2 = LocalGameRepository(database: db2);
      final gameCtrl2 = GameController(
        repository: gameRepo2,
        relatedRecordGateway: entryRepo2,
      );
      final adventureCtrl2 = AdventureRecordController(
        repository: entryRepo2,
        mediaStorageService: storage2,
      );

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl2,
          adventureRecordController: adventureCtrl2,
        ),
      );
      await _settleWithRealIo(tester);

      await tester.tap(find.text('次回メモ対象RPG'));
      await _settleWithRealIo(tester);

      expect(
        tester
            .widget<Text>(
              find.byKey(Key('adventure_entry_next_memo_${memoEntry.id}')),
            )
            .data,
        expectedMemo,
      );
      expect(
        find.byKey(Key('adventure_entry_next_memo_section_${blankEntry.id}')),
        findsNothing,
      );
      expect(
        find.byKey(Key('adventure_entry_comment_${existingEntry.id}')),
        findsOneWidget,
      );
      expect(
        await tester.runAsync(() => File(existingManagedPath!).exists()),
        isTrue,
      );
      expect(
        await tester.runAsync(() => originalPhoto.readAsBytes()),
        _pngBytes,
      );
      expect(
        adventureCtrl2.latestNextTimeMemoEntryForGame(gameA.id)?.nextTimeMemo,
        expectedMemo,
      );

      await tester.runAsync(() => db2.close());
    });

    testWidgets('AT-M15: 記録0件空状態・次回メモ入力後キャンセル・保存失敗時の入力保持と既存データ保全', (
      tester,
    ) async {
      final originalPhoto = File(p.join(galleryDir.path, 'keep.png'));
      final newPhoto = File(p.join(galleryDir.path, 'new_pick.png'));
      await tester.runAsync(() async {
        await originalPhoto.writeAsBytes(_pngBytes);
        await newPhoto.writeAsBytes(_pngBytes);
      });

      final db = AppDatabase(factory: databaseFactoryFfi, databasePath: dbPath);
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final baseEntryRepo = LocalAdventureEntryRepository(
        database: db,
        mediaStorageService: storage,
      );
      final failingRepo = _FailingSaveRepository(baseEntryRepo);
      final gameRepo = LocalGameRepository(database: db);
      final picker = _ScriptedImagePicker();
      final gameCtrl = GameController(
        repository: gameRepo,
        relatedRecordGateway: baseEntryRepo,
      );
      final adventureCtrl = AdventureRecordController(
        repository: failingRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );

      final game = await tester.runAsync(
        () => gameCtrl.registerGame(title: '異常系確認ゲーム', platform: 'PS5'),
      );
      expect(game, isNotNull);

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl,
          adventureRecordController: adventureCtrl,
        ),
      );
      await _settleWithRealIo(tester);

      // 1. 記録0件の空状態では架空の予定が表示されず、再開カード参照IFも null
      await tester.tap(find.text('異常系確認ゲーム'));
      await _settleWithRealIo(tester);

      expect(
        find.byKey(const Key('adventure_entries_empty_state')),
        findsOneWidget,
      );
      expect(find.text('次回プレイメモ（非公開）'), findsNothing);
      expect(adventureCtrl.latestNextTimeMemoEntryForGame(game!.id), isNull);

      // 既存記録（画像・メモ付き）を1件作成しておく
      final existing = await tester.runAsync(
        () => adventureCtrl.createEntry(
          gameId: game.id,
          playedOn: DateTime(2026, 11, 25),
          comment: '守るべき既存記録',
          nextTimeMemo: '既存の次回メモ',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: originalPhoto.path,
              displayName: 'keep.png',
            ),
          ],
        ),
      );
      expect(existing, isNotNull);
      await _settleWithRealIo(tester);

      final existingManagedPath = await tester.runAsync(
        () => storage.resolveManagedFilePath(
          existing!.mediaAssets.first.originalPath,
        ),
      );

      // 2. SC-06 に次回メモを入力してキャンセルすると保存されず既存記録が保持される
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        'キャンセルされるメモ',
      );
      final cancelBtn = find.byKey(const Key('adventure_cancel_button'));
      await tester.ensureVisible(cancelBtn);
      await tester.tap(cancelBtn);
      await _settleWithRealIo(tester);

      expect(adventureCtrl.entriesForGame(game.id).length, 1);
      expect(find.text('キャンセルされるメモ'), findsNothing);
      expect(find.text('既存の次回メモ'), findsOneWidget);

      // 3. DB保存失敗時は封蝋エラーを表示して SC-06 に留まり、入力中メモ・感想・選択画像・既存データをすべて保持
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      picker.queue.add(
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: newPhoto.path,
            displayName: 'new_pick.png',
          ),
        ]),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);

      const unsavedMemo = '保存失敗時に消えてはいけない次回メモ\n2行目';
      const unsavedComment = '保存失敗時に残る感想';
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        unsavedComment,
      );
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        unsavedMemo,
      );

      failingRepo.failNextSave = true;
      final saveBtn = find.byKey(const Key('adventure_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await _settleWithRealIo(tester);

      // エラー表示され SC-06 に留まり、入力中メモ・感想・選択画像が保持される
      expect(find.text('冒険記録の保存に失敗しました'), findsOneWidget);
      expect(find.text('冒険記録の登録'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('adventure_next_memo_field')),
            )
            .controller
            ?.text,
        unsavedMemo,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('adventure_comment_field')))
            .controller
            ?.text,
        unsavedComment,
      );
      expect(
        find.byKey(const Key('adventure_photo_preview_0')),
        findsOneWidget,
      );

      // 既存記録・既存管理コピー・元画像がすべて保持されていること
      final storedEntries = await tester.runAsync(
        () => baseEntryRepo.getEntriesByGameId(game.id),
      );
      expect(storedEntries?.length, 1);
      expect(storedEntries?.first.nextTimeMemo, '既存の次回メモ');
      expect(
        await tester.runAsync(() => File(existingManagedPath!).exists()),
        isTrue,
      );
      expect(
        await tester.runAsync(() => originalPhoto.readAsBytes()),
        _pngBytes,
      );
      expect(await tester.runAsync(() => newPhoto.readAsBytes()), _pngBytes);

      await tester.runAsync(() => db.close());
    });
  });
}
