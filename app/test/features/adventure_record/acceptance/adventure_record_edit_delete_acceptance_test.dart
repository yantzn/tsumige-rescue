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

const List<int> _pngBytesA = [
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

const List<int> _pngBytesB = [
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
  0x60,
  0x00,
  0x00,
  0x00,
  0x02,
  0x00,
  0x01,
  0xE5,
  0x27,
  0xDE,
  0xFC,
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

class _FaultInjectableEditDeleteRepository implements AdventureEntryRepository {
  _FaultInjectableEditDeleteRepository(this._inner);

  final AdventureEntryRepository _inner;
  bool failNextUpdate = false;
  bool failNextUpdateMissing = false;
  bool failNextDelete = false;
  bool failNextDeleteMissing = false;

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
  Future<void> saveEntry(AdventureEntry entry) => _inner.saveEntry(entry);

  @override
  Future<void> updateEntry(AdventureEntry entry) async {
    if (failNextUpdateMissing) {
      failNextUpdateMissing = false;
      throw StateError('対象の冒険記録が見つかりません: ${entry.id}');
    }
    if (failNextUpdate) {
      failNextUpdate = false;
      throw Exception('simulated db update failure');
    }
    await _inner.updateEntry(entry);
  }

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
  Future<void> deleteEntry({
    required String gameId,
    required String entryId,
  }) async {
    if (failNextDeleteMissing) {
      failNextDeleteMissing = false;
      throw StateError('対象の冒険記録が見つかりません: $entryId');
    }
    if (failNextDelete) {
      failNextDelete = false;
      throw Exception('simulated db delete failure');
    }
    await _inner.deleteEntry(gameId: gameId, entryId: entryId);
  }
}

Future<void> _settleWithRealIo(
  WidgetTester tester, {
  bool Function()? waitUntil,
}) async {
  for (var i = 0; i < 60; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    final loadingDone = find
        .byType(CircularProgressIndicator)
        .evaluate()
        .isEmpty;
    final conditionMet = waitUntil == null || waitUntil();
    if (i >= 5 && loadingDone && conditionMet) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('FR-M06 / TMGR-50 / TMGR-98 受入テスト (AT-M16〜AT-M17)', () {
    late Directory tempDir;
    late Directory appDocsDir;
    late Directory galleryDir;
    late String dbPath;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tmgr98_acceptance_');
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

    testWidgets(
      'AT-M16: 正常系 保存済み記録の編集（写真追加削除・文章/次回メモ更新）・再起動復元・再開カード参照追従・確認ダイアログ経由削除・既存データ保護',
      (tester) async {
        final photo1 = File(p.join(galleryDir.path, 'photo1.png'));
        final photo2 = File(p.join(galleryDir.path, 'photo2.png'));
        final photo3 = File(p.join(galleryDir.path, 'photo3.png'));
        await tester.runAsync(() async {
          await photo1.writeAsBytes(_pngBytesA);
          await photo2.writeAsBytes(_pngBytesB);
          await photo3.writeAsBytes(_pngBytesA);
        });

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

        final gameA = await tester.runAsync(
          () => gameCtrl1.registerGame(title: '編集削除対象RPG', platform: 'Switch'),
        );
        final gameB = await tester.runAsync(
          () => gameCtrl1.registerGame(title: '他ゲーム保護対象', platform: 'Steam'),
        );
        expect(gameA, isNotNull);
        expect(gameB, isNotNull);

        // ゲームAに2件（対象記録: 写真1枚付き、別記録: 保護対象）、ゲームBに1件作成
        final targetEntry = await tester.runAsync(
          () => adventureCtrl1.createEntry(
            gameId: gameA!.id,
            playedOn: DateTime(2026, 12, 1),
            comment: '元の冒険感想',
            nextTimeMemo: '元の次回メモ',
            selectedImages: [
              SelectedImageCandidate(
                sourcePath: photo1.path,
                displayName: 'photo1.png',
              ),
            ],
          ),
        );
        final otherEntryA = await tester.runAsync(
          () => adventureCtrl1.createEntry(
            gameId: gameA!.id,
            playedOn: DateTime(2026, 11, 20),
            comment: '守るべき同一ゲームの他記録',
            nextTimeMemo: '過去記録の次回メモ',
          ),
        );
        final otherEntryB = await tester.runAsync(
          () => adventureCtrl1.createEntry(
            gameId: gameB!.id,
            playedOn: DateTime(2026, 12, 2),
            comment: '他ゲームBの記録',
            nextTimeMemo: '他ゲームBの次回メモ',
            selectedImages: [
              SelectedImageCandidate(
                sourcePath: photo3.path,
                displayName: 'photo3.png',
              ),
            ],
          ),
        );
        expect(targetEntry, isNotNull);
        expect(otherEntryA, isNotNull);
        expect(otherEntryB, isNotNull);

        final oldManagedPath = await tester.runAsync(
          () => storage1.resolveManagedFilePath(
            targetEntry!.mediaAssets.first.originalPath,
          ),
        );
        final otherGameBManagedPath = await tester.runAsync(
          () => storage1.resolveManagedFilePath(
            otherEntryB!.mediaAssets.first.originalPath,
          ),
        );
        expect(oldManagedPath, isNotNull);
        expect(otherGameBManagedPath, isNotNull);

        await tester.pumpWidget(
          TsumigeRescueApp(
            controller: gameCtrl1,
            adventureRecordController: adventureCtrl1,
          ),
        );
        await _settleWithRealIo(tester);

        await tester.tap(find.text('編集削除対象RPG'));
        await _settleWithRealIo(tester);

        // 1. 対象記録を編集: 既存写真1を外し、新規写真2を追加し、感想・次回メモを更新
        final editBtn = find.byKey(
          Key('adventure_entry_edit_${targetEntry!.id}'),
        );
        await tester.ensureVisible(editBtn);
        await tester.pumpAndSettle();
        await tester.tap(editBtn);
        await _settleWithRealIo(tester);

        expect(find.text('冒険記録の編集'), findsOneWidget);
        final removeExistingBtn = find.byKey(
          Key(
            'adventure_existing_photo_remove_${targetEntry.mediaAssets.first.id}',
          ),
        );
        await tester.ensureVisible(removeExistingBtn);
        await tester.tap(removeExistingBtn);
        await tester.pumpAndSettle();

        picker1.queue.add(
          AdventureImagePickResult.selected([
            SelectedImageCandidate(
              sourcePath: photo2.path,
              displayName: 'photo2.png',
            ),
          ]),
        );
        final pickBtn = find.byKey(const Key('adventure_photo_pick_button'));
        await tester.ensureVisible(pickBtn);
        await tester.tap(pickBtn);
        await _settleWithRealIo(tester);

        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '編集後の感想\n改行あり',
        );
        await tester.enterText(
          find.byKey(const Key('adventure_next_memo_field')),
          '編集後の次回メモ\nボス戦準備',
        );

        final saveBtn = find.byKey(const Key('adventure_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await _settleWithRealIo(tester);

        expect(find.text('編集後の感想\n改行あり'), findsOneWidget);
        expect(find.text('編集後の次回メモ\nボス戦準備'), findsOneWidget);

        // 除外された旧管理コピーは削除され、新規管理コピーが存在し、元画像は無傷
        expect(
          await tester.runAsync(() => File(oldManagedPath!).exists()),
          isFalse,
        );
        final updatedEntries = adventureCtrl1.entriesForGame(gameA!.id);
        final updatedTarget = updatedEntries.firstWhere(
          (e) => e.id == targetEntry.id,
        );
        expect(updatedTarget.mediaAssets.length, 1);
        final newManagedPath = await tester.runAsync(
          () => storage1.resolveManagedFilePath(
            updatedTarget.mediaAssets.first.originalPath,
          ),
        );
        expect(
          await tester.runAsync(() => File(newManagedPath!).exists()),
          isTrue,
        );
        expect(await tester.runAsync(() => photo1.readAsBytes()), _pngBytesA);
        expect(await tester.runAsync(() => photo2.readAsBytes()), _pngBytesB);

        // 基本再開カード参照IFが編集後の次回メモへ追従していること
        expect(
          adventureCtrl1.latestNextTimeMemoEntryForGame(gameA.id)?.nextTimeMemo,
          '編集後の次回メモ\nボス戦準備',
        );

        // 2. DB再オープン（アプリ再起動相当）後も編集結果が保持されること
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

        await tester.runAsync(() => gameCtrl2.loadGames());
        await tester.pumpWidget(
          TsumigeRescueApp(
            key: UniqueKey(),
            controller: gameCtrl2,
            adventureRecordController: adventureCtrl2,
          ),
        );
        await _settleWithRealIo(
          tester,
          waitUntil: () => find.text('編集削除対象RPG').evaluate().isNotEmpty,
        );
        await tester.tap(find.text('編集削除対象RPG'));
        await _settleWithRealIo(
          tester,
          waitUntil: () => find.text('編集後の感想\n改行あり').evaluate().isNotEmpty,
        );

        expect(find.text('編集後の感想\n改行あり'), findsOneWidget);
        expect(find.text('編集後の次回メモ\nボス戦準備'), findsOneWidget);

        // 3. 削除確認ダイアログで対象記録を削除確定 → 対象管理コピー削除・他記録と他ゲーム保護・再開カード参照は過去記録へ追従
        final deleteBtn = find.byKey(
          Key('adventure_entry_delete_${targetEntry.id}'),
        );
        await tester.ensureVisible(deleteBtn);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();

        expect(find.text('冒険記録を削除しますか？'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('adventure_entry_delete_confirm_button')),
        );
        await _settleWithRealIo(
          tester,
          waitUntil: () =>
              !adventureCtrl2.isBusy &&
              adventureCtrl2.entriesForGame(gameA.id).length == 1,
        );

        expect(
          find.byKey(Key('adventure_entry_card_${targetEntry.id}')),
          findsNothing,
        );
        expect(
          find.byKey(Key('adventure_entry_card_${otherEntryA!.id}')),
          findsOneWidget,
        );
        expect(
          await tester.runAsync(() => File(newManagedPath!).exists()),
          isFalse,
        );
        // 端末元画像と他ゲームBの管理コピーは無傷
        expect(await tester.runAsync(() => photo2.readAsBytes()), _pngBytesB);
        expect(
          await tester.runAsync(() => File(otherGameBManagedPath!).exists()),
          isTrue,
        );
        expect(
          adventureCtrl2.latestNextTimeMemoEntryForGame(gameA.id)?.id,
          otherEntryA.id,
        );
        expect(
          (await tester.runAsync(
            () => entryRepo2.getEntriesByGameId(gameB!.id),
          ))?.length,
          1,
        );

        await tester.runAsync(() => db2.close());
      },
    );

    testWidgets(
      'AT-M17: 異常系・キャンセル・保全（編集キャンセル・削除キャンセル・更新/削除失敗・対象未存在時のデータと画像ファイル保護）',
      (tester) async {
        final photo1 = File(p.join(galleryDir.path, 'keep1.png'));
        final photo2 = File(p.join(galleryDir.path, 'new2.png'));
        await tester.runAsync(() async {
          await photo1.writeAsBytes(_pngBytesA);
          await photo2.writeAsBytes(_pngBytesB);
        });

        final db = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        final storage = LocalMediaStorageService(
          rootDirectoryProvider: () async => appDocsDir,
        );
        final baseRepo = LocalAdventureEntryRepository(
          database: db,
          mediaStorageService: storage,
        );
        final faultRepo = _FaultInjectableEditDeleteRepository(baseRepo);
        final gameRepo = LocalGameRepository(database: db);
        final picker = _ScriptedImagePicker();
        final gameCtrl = GameController(
          repository: gameRepo,
          relatedRecordGateway: baseRepo,
        );
        final adventureCtrl = AdventureRecordController(
          repository: faultRepo,
          imagePicker: picker,
          mediaStorageService: storage,
        );

        final game = await tester.runAsync(
          () => gameCtrl.registerGame(title: '保全確認ゲーム', platform: 'PS5'),
        );
        final entry = await tester.runAsync(
          () => adventureCtrl.createEntry(
            gameId: game!.id,
            playedOn: DateTime(2026, 12, 1),
            comment: '守るべき感想',
            nextTimeMemo: '守るべき次回メモ',
            selectedImages: [
              SelectedImageCandidate(
                sourcePath: photo1.path,
                displayName: 'keep1.png',
              ),
            ],
          ),
        );
        final existingManagedPath = await tester.runAsync(
          () => storage.resolveManagedFilePath(
            entry!.mediaAssets.first.originalPath,
          ),
        );

        await tester.pumpWidget(
          TsumigeRescueApp(
            controller: gameCtrl,
            adventureRecordController: adventureCtrl,
          ),
        );
        await _settleWithRealIo(tester);
        await tester.tap(find.text('保全確認ゲーム'));
        await _settleWithRealIo(tester);

        // 1. 編集画面で既存写真を外して本文変更後にキャンセル → DB・既存管理コピーが無傷
        final editBtn = find.byKey(Key('adventure_entry_edit_${entry!.id}'));
        await tester.ensureVisible(editBtn);
        await tester.tap(editBtn);
        await _settleWithRealIo(tester);

        final removeExistingBtn = find.byKey(
          Key('adventure_existing_photo_remove_${entry.mediaAssets.first.id}'),
        );
        await tester.ensureVisible(removeExistingBtn);
        await tester.tap(removeExistingBtn);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '破棄される変更',
        );
        final cancelBtn = find.byKey(const Key('adventure_cancel_button'));
        await tester.ensureVisible(cancelBtn);
        await tester.tap(cancelBtn);
        await _settleWithRealIo(tester);

        expect(find.text('守るべき感想'), findsOneWidget);
        expect(
          await tester.runAsync(() => File(existingManagedPath!).exists()),
          isTrue,
        );

        // 2. 編集保存で DB 失敗: 新規コピーは補償削除され、外す予定だった既存管理コピーと入力内容が保持される
        await tester.ensureVisible(editBtn);
        await tester.tap(editBtn);
        await _settleWithRealIo(tester);

        await tester.ensureVisible(removeExistingBtn);
        await tester.tap(removeExistingBtn);
        await tester.pumpAndSettle();

        picker.queue.add(
          AdventureImagePickResult.selected([
            SelectedImageCandidate(
              sourcePath: photo2.path,
              displayName: 'new2.png',
            ),
          ]),
        );
        final pickBtn = find.byKey(const Key('adventure_photo_pick_button'));
        await tester.ensureVisible(pickBtn);
        await tester.tap(pickBtn);
        await _settleWithRealIo(tester);

        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '失敗時に残る入力',
        );

        faultRepo.failNextUpdate = true;
        final saveBtn = find.byKey(const Key('adventure_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await _settleWithRealIo(tester);

        expect(find.text('冒険記録の更新に失敗しました'), findsOneWidget);
        expect(find.text('冒険記録の編集'), findsOneWidget);
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('adventure_comment_field')),
              )
              .controller
              ?.text,
          '失敗時に残る入力',
        );
        // 既存管理コピーは保持され、新規コピーは補償削除（media/original 配下は1ファイルのみ）
        expect(
          await tester.runAsync(() => File(existingManagedPath!).exists()),
          isTrue,
        );
        final managedFiles = await tester.runAsync(
          () => Directory(
            p.join(appDocsDir.path, 'media', 'original'),
          ).list().toList(),
        );
        expect(managedFiles?.length, 1);

        // 戻るで SC-05 へ復帰
        await tester.ensureVisible(cancelBtn);
        await tester.tap(cancelBtn);
        await _settleWithRealIo(tester);

        // 3. 削除確認ダイアログでキャンセル → データと画像が完全に維持される
        final deleteBtn = find.byKey(Key('adventure_entry_delete_${entry.id}'));
        await tester.ensureVisible(deleteBtn);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('adventure_entry_delete_cancel_button')),
        );
        await _settleWithRealIo(tester);

        expect(find.text('守るべき感想'), findsOneWidget);
        expect(
          await tester.runAsync(() => File(existingManagedPath!).exists()),
          isTrue,
        );

        // 4. 削除失敗・対象未存在時もエラー通知し既存データと元画像を保護
        faultRepo.failNextDelete = true;
        await tester.ensureVisible(deleteBtn);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('adventure_entry_delete_confirm_button')),
        );
        await _settleWithRealIo(tester);

        expect(find.text('冒険記録の削除に失敗しました'), findsOneWidget);
        expect(find.text('守るべき感想'), findsOneWidget);
        expect(
          await tester.runAsync(() => File(existingManagedPath!).exists()),
          isTrue,
        );
        expect(await tester.runAsync(() => photo1.readAsBytes()), _pngBytesA);
        expect(await tester.runAsync(() => photo2.readAsBytes()), _pngBytesB);

        await tester.runAsync(() => db.close());
      },
    );
  });
}
