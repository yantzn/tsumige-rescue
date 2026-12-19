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
  AdventureImagePickResult nextResult = AdventureImagePickResult.cancelled();

  @override
  Future<AdventureImagePickResult> pickImages() async => nextResult;
}

class _FaultInjectableAdventureEntryRepository
    implements AdventureEntryRepository {
  _FaultInjectableAdventureEntryRepository(this._inner);

  final AdventureEntryRepository _inner;
  bool failOnSave = false;
  bool failOnSaveMissingGame = false;

  @override
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) =>
      _inner.getEntriesByGameId(gameId);

  @override
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId) =>
      _inner.getLatestEntryWithNextTimeMemo(gameId);

  @override
  Future<void> saveEntry(AdventureEntry entry) {
    if (failOnSaveMissingGame) {
      return Future<void>.error(StateError('対象のゲームが見つかりません'));
    }
    if (failOnSave) {
      return Future<void>.error(Exception('模擬DB保存エラー'));
    }
    return _inner.saveEntry(entry);
  }

  @override
  Future<void> updateEntry(AdventureEntry entry) => _inner.updateEntry(entry);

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
  Future<void> deleteEntry({required String gameId, required String entryId}) =>
      _inner.deleteEntry(gameId: gameId, entryId: entryId);

  @override
  Future<int> countEntriesByGameId(String gameId) =>
      _inner.countEntriesByGameId(gameId);

  @override
  Future<void> deleteEntriesByGameId(String gameId) =>
      _inner.deleteEntriesByGameId(gameId);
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
    if (i >= 3 && loadingDone && conditionMet) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('FR-M07 / TMGR-51 / TMGR-101 受入テスト (AT-M18〜AT-M19)', () {
    late Directory tempDir;
    late Directory appStorageDir;
    late Directory externalGalleryDir;
    late String dbPath;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tmgr101_acceptance_');
      appStorageDir = Directory(p.join(tempDir.path, 'app_docs'));
      externalGalleryDir = Directory(p.join(tempDir.path, 'gallery'));
      await appStorageDir.create(recursive: true);
      await externalGalleryDir.create(recursive: true);
      dbPath = p.join(tempDir.path, 'games.db');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<
      (
        AppDatabase,
        LocalAdventureEntryRepository,
        _FaultInjectableAdventureEntryRepository,
        LocalMediaStorageService,
        _ScriptedImagePicker,
        GameController,
        AdventureRecordController,
      )
    >
    buildStack(WidgetTester tester) async {
      final db = AppDatabase(factory: databaseFactoryFfi, databasePath: dbPath);
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appStorageDir,
      );
      final picker = _ScriptedImagePicker();
      final innerRepo = LocalAdventureEntryRepository(
        database: db,
        mediaStorageService: storage,
      );
      final faultRepo = _FaultInjectableAdventureEntryRepository(innerRepo);
      final gameRepo = LocalGameRepository(database: db);
      final gameCtrl = GameController(
        repository: gameRepo,
        relatedRecordGateway: innerRepo,
      );
      final entryCtrl = AdventureRecordController(
        repository: faultRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );
      await tester.runAsync(() => gameCtrl.loadGames());
      return (db, innerRepo, faultRepo, storage, picker, gameCtrl, entryCtrl);
    }

    testWidgets('AT-M18: 任意項目全省略・空白のみ・部分省略・編集全クリア・再起動復元・再開カード参照維持・別ゲーム非混入', (
      tester,
    ) async {
      final photoA = File(p.join(externalGalleryDir.path, 'photo_a.png'));
      final photoB = File(p.join(externalGalleryDir.path, 'photo_b.png'));
      await tester.runAsync(() async {
        await photoA.writeAsBytes(_pngBytesA, flush: true);
        await photoB.writeAsBytes(_pngBytesB, flush: true);
      });

      final (db1, _, _, storage1, picker1, gameCtrl1, entryCtrl1) =
          await buildStack(tester);

      final gameA = (await tester.runAsync(
        () => gameCtrl1.registerGame(title: '古書の回廊', platform: 'Switch'),
      ))!;
      final gameB = (await tester.runAsync(
        () => gameCtrl1.registerGame(title: '別世界の航路', platform: 'PS5'),
      ))!;
      final gameDateOnly = (await tester.runAsync(
        () => gameCtrl1.registerGame(title: '日付だけ遊ぶゲーム', platform: 'PC'),
      ))!;

      // 既存データ: ゲームAに過去メモ付き記録＋編集全クリア対象の写真付き記録、ゲームBにも既存記録
      final existingProtectedA = (await tester.runAsync(
        () => entryCtrl1.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '保護される既存感想',
          nextTimeMemo: '保護される過去の次回メモ',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: photoA.path,
              displayName: 'photo_a.png',
            ),
          ],
        ),
      ))!;
      final editClearTargetA = (await tester.runAsync(
        () => entryCtrl1.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 5),
          comment: 'クリア前の感想',
          nextTimeMemo: 'クリア前の次回メモ',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: photoB.path,
              displayName: 'photo_b.png',
            ),
          ],
        ),
      ))!;
      final editClearOldAbsPath = (await tester.runAsync(
        () => storage1.resolveManagedFilePath(
          editClearTargetA.mediaAssets.first.originalPath,
        ),
      ))!;
      final protectedAbsPath = (await tester.runAsync(
        () => storage1.resolveManagedFilePath(
          existingProtectedA.mediaAssets.first.originalPath,
        ),
      ))!;

      final existingB = (await tester.runAsync(
        () => entryCtrl1.createEntry(
          gameId: gameB.id,
          playedOn: DateTime(2026, 12, 3),
          comment: 'ゲームBの既存感想',
          nextTimeMemo: 'ゲームBの次回メモ',
        ),
      ))!;

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl1,
          adventureRecordController: entryCtrl1,
        ),
      );
      await tester.pumpAndSettle();

      // ゲームAのSC-05を開く
      await tester.tap(find.text('古書の回廊'));
      await _settleWithRealIo(
        tester,
        waitUntil: () =>
            !entryCtrl1.isLoadingGame(gameA.id) &&
            entryCtrl1.entriesForGame(gameA.id).length == 2,
      );
      expect(find.text('2件'), findsOneWidget);

      // (1) 画像・感想・次回メモすべて未入力のまま日付のみで新規保存
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adventure_form_optional_guidance')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(
        tester,
        waitUntil: () =>
            !entryCtrl1.isBusy &&
            entryCtrl1.entriesForGame(gameA.id).length == 3,
      );

      final emptyNewEntry = entryCtrl1
          .entriesForGame(gameA.id)
          .firstWhere(
            (e) => e.id != existingProtectedA.id && e.id != editClearTargetA.id,
          );
      expect(emptyNewEntry.comment, isNull);
      expect(emptyNewEntry.nextTimeMemo, isNull);
      expect(emptyNewEntry.mediaAssets, isEmpty);
      expect(emptyNewEntry.isDateOnly, isTrue);
      expect(
        find.byKey(Key('adventure_entry_date_only_${emptyNewEntry.id}')),
        findsOneWidget,
      );

      // (2) 空白・全角スペース・改行のみ入力での保存（必須エラーなし・NULL永続化）
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('adventure_comment_field')),
      );
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '  \u3000\n\t ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_next_memo_field')),
      );
      await tester.enterText(
        find.byKey(const Key('adventure_next_memo_field')),
        '\n\u3000  ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(
        tester,
        waitUntil: () =>
            !entryCtrl1.isBusy &&
            entryCtrl1.entriesForGame(gameA.id).length == 4,
      );

      final whitespaceNewEntry = entryCtrl1
          .entriesForGame(gameA.id)
          .firstWhere(
            (e) =>
                e.id != existingProtectedA.id &&
                e.id != editClearTargetA.id &&
                e.id != emptyNewEntry.id,
          );
      expect(whitespaceNewEntry.comment, isNull);
      expect(whitespaceNewEntry.nextTimeMemo, isNull);
      expect(whitespaceNewEntry.isDateOnly, isTrue);

      // (3) 部分省略保存（写真のみ・感想のみ・次回メモのみ）で「日付のみの冒険記録」が誤表示されないこと
      picker1.nextResult = AdventureImagePickResult.selected([
        SelectedImageCandidate(
          sourcePath: photoA.path,
          displayName: 'photo_a.png',
        ),
      ]);
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(
        tester,
        waitUntil: () => find
            .byKey(const Key('adventure_photo_preview_0'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(
        tester,
        waitUntil: () =>
            !entryCtrl1.isBusy &&
            entryCtrl1.entriesForGame(gameA.id).length == 5,
      );
      final photoOnlyEntry = entryCtrl1
          .entriesForGame(gameA.id)
          .firstWhere(
            (e) =>
                e.id != existingProtectedA.id &&
                e.id != editClearTargetA.id &&
                e.id != emptyNewEntry.id &&
                e.id != whitespaceNewEntry.id,
          );
      expect(photoOnlyEntry.hasMedia, isTrue);
      expect(photoOnlyEntry.isDateOnly, isFalse);
      expect(
        find.byKey(Key('adventure_entry_date_only_${photoOnlyEntry.id}')),
        findsNothing,
      );

      // 感想のみ・次回メモのみも登録して表示判定を確認
      final commentOnlyEntry = (await tester.runAsync(
        () => entryCtrl1.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 6),
          comment: '感想だけの記録',
        ),
      ))!;
      final memoOnlyEntry = (await tester.runAsync(
        () => entryCtrl1.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 4),
          nextTimeMemo: 'メモだけの記録',
        ),
      ))!;
      await _settleWithRealIo(
        tester,
        waitUntil: () => entryCtrl1.entriesForGame(gameA.id).length == 7,
      );
      expect(
        find.byKey(Key('adventure_entry_date_only_${commentOnlyEntry.id}')),
        findsNothing,
      );
      expect(
        find.byKey(Key('adventure_entry_date_only_${memoOnlyEntry.id}')),
        findsNothing,
      );

      // (4) 既存の画像・感想・次回メモ付き記録を編集モードで全任意項目クリアして日付のみへ更新
      final editButton = find.byKey(
        Key('adventure_entry_edit_${editClearTargetA.id}'),
      );
      await tester.ensureVisible(editButton);
      await tester.tap(editButton);
      await _settleWithRealIo(tester);

      final removePhotoBtn = find.byKey(
        Key(
          'adventure_existing_photo_remove_${editClearTargetA.mediaAssets.first.id}',
        ),
      );
      await tester.ensureVisible(removePhotoBtn);
      await tester.tap(removePhotoBtn);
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
      await _settleWithRealIo(
        tester,
        waitUntil: () =>
            !entryCtrl1.isBusy &&
            entryCtrl1
                .entriesForGame(gameA.id)
                .firstWhere((e) => e.id == editClearTargetA.id)
                .isDateOnly,
      );

      // 編集全クリア後: 対象は日付のみ表示へ、旧管理コピーは削除、保護対象管理コピーと端末元画像は無傷
      expect(
        find.byKey(Key('adventure_entry_date_only_${editClearTargetA.id}')),
        findsOneWidget,
      );
      expect(
        await tester.runAsync(() => File(editClearOldAbsPath).exists()),
        isFalse,
      );
      expect(
        await tester.runAsync(() => File(protectedAbsPath).exists()),
        isTrue,
      );
      expect(await tester.runAsync(() => photoA.exists()), isTrue);
      expect(await tester.runAsync(() => photoB.exists()), isTrue);
      expect(await tester.runAsync(() => photoB.readAsBytes()), _pngBytesB);

      // SQLite 生行検証: 日付のみ記録群が comment=NULL, next_time_memo=NULL かつ media_assets 0件
      await tester.runAsync(() async {
        final rawDb = await db1.open();
        for (final id in [
          emptyNewEntry.id,
          whitespaceNewEntry.id,
          editClearTargetA.id,
        ]) {
          final rows = await rawDb.query(
            'adventure_entries',
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.length, 1);
          expect(rows.first['comment'], isNull);
          expect(rows.first['next_time_memo'], isNull);
          final mediaRows = await rawDb.query(
            'media_assets',
            where: 'entry_id = ?',
            whereArgs: [id],
          );
          expect(mediaRows, isEmpty);
        }

        // 日付のみ記録だけの別ゲームを作成
        await entryCtrl1.createEntry(
          gameId: gameDateOnly.id,
          playedOn: DateTime(2026, 12, 19),
        );
        await db1.close();
      });

      // (5) DB 再オープン（アプリ再起動相当）後の永続化・再開カードIF・別ゲーム非混入検証
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final (db2, innerRepo2, _, _, _, gameCtrl2, entryCtrl2) =
          await buildStack(tester);
      try {
        await tester.pumpWidget(
          TsumigeRescueApp(
            controller: gameCtrl2,
            adventureRecordController: entryCtrl2,
          ),
        );
        await _settleWithRealIo(tester);

        await tester.tap(find.text('古書の回廊'));
        await _settleWithRealIo(
          tester,
          waitUntil: () =>
              !entryCtrl2.isLoadingGame(gameA.id) &&
              entryCtrl2.entriesForGame(gameA.id).length == 7,
        );

        expect(find.text('7件'), findsOneWidget);
        expect(
          find.byKey(Key('adventure_entry_date_only_${emptyNewEntry.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('adventure_entry_date_only_${whitespaceNewEntry.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('adventure_entry_date_only_${editClearTargetA.id}')),
          findsOneWidget,
        );

        // 既存の保護対象記録（感想・メモ・写真）が完全保持
        final restoredProtected = entryCtrl2
            .entriesForGame(gameA.id)
            .firstWhere((e) => e.id == existingProtectedA.id);
        expect(restoredProtected.comment, '保護される既存感想');
        expect(restoredProtected.nextTimeMemo, '保護される過去の次回メモ');
        expect(restoredProtected.mediaAssets.length, 1);

        // 基本再開カード参照IF: 日付のみ記録が最新に追加されても過去の直近有効メモを維持
        // （memoOnlyEntry: 12/04 > existingProtectedA: 12/01）
        final latestMemoDb = await tester.runAsync(
          () => innerRepo2.getLatestEntryWithNextTimeMemo(gameA.id),
        );
        expect(latestMemoDb?.id, memoOnlyEntry.id);
        expect(latestMemoDb?.nextTimeMemo, 'メモだけの記録');
        expect(
          entryCtrl2.latestNextTimeMemoEntryForGame(gameA.id)?.id,
          memoOnlyEntry.id,
        );

        // 日付のみ記録のみのゲームでは再開カード参照IFは null（架空の予定を生成しない）
        await tester.runAsync(
          () => entryCtrl2.loadEntriesForGame(gameDateOnly.id),
        );
        expect(
          await tester.runAsync(
            () => innerRepo2.getLatestEntryWithNextTimeMemo(gameDateOnly.id),
          ),
          isNull,
        );
        expect(
          entryCtrl2.latestNextTimeMemoEntryForGame(gameDateOnly.id),
          isNull,
        );

        // 別ゲームBは一切混入・変化なし
        final restoredB = (await tester.runAsync(
          () => innerRepo2.getEntriesByGameId(gameB.id),
        ))!;
        expect(restoredB.map((e) => e.id).toList(), [existingB.id]);
        expect(restoredB.first.comment, 'ゲームBの既存感想');
      } finally {
        await tester.runAsync(() => db2.close());
      }
    });

    testWidgets(
      'AT-M19: 異常系・空状態・未入力キャンセル・写真エラー後の日付のみ保存・DB/削除済みゲーム保存失敗時保護・日付のみ削除確認',
      (tester) async {
        final photoA = File(p.join(externalGalleryDir.path, 'keep_photo.png'));
        final invalidTextFile = File(
          p.join(externalGalleryDir.path, 'fake_image.jpg'),
        );
        await tester.runAsync(() async {
          await photoA.writeAsBytes(_pngBytesA, flush: true);
          await invalidTextFile.writeAsBytes(
            'not an image'.codeUnits,
            flush: true,
          );
        });

        final (db, innerRepo, faultRepo, storage, picker, gameCtrl, entryCtrl) =
            await buildStack(tester);
        try {
          final gameEmpty = (await tester.runAsync(
            () => gameCtrl.registerGame(title: '空状態のゲーム', platform: 'Switch'),
          ))!;
          final gameWithExisting = (await tester.runAsync(
            () => gameCtrl.registerGame(title: '既存記録のあるゲーム', platform: 'PS5'),
          ))!;

          // 既存保護データ
          final existingEntry = (await tester.runAsync(
            () => entryCtrl.createEntry(
              gameId: gameWithExisting.id,
              playedOn: DateTime(2026, 12, 10),
              comment: '失われてはいけない既存感想',
              nextTimeMemo: '失われてはいけない既存メモ',
              selectedImages: [
                SelectedImageCandidate(
                  sourcePath: photoA.path,
                  displayName: 'keep_photo.png',
                ),
              ],
            ),
          ))!;
          final managedAbsPath = (await tester.runAsync(
            () => storage.resolveManagedFilePath(
              existingEntry.mediaAssets.first.originalPath,
            ),
          ))!;

          await tester.pumpWidget(
            TsumigeRescueApp(
              controller: gameCtrl,
              adventureRecordController: entryCtrl,
            ),
          );
          await tester.pumpAndSettle();

          // (1) 記録0件空状態から SC-06 を開き、未入力のまま「キャンセル」で0件・未記録維持
          await tester.tap(find.text('空状態のゲーム'));
          await _settleWithRealIo(
            tester,
            waitUntil: () => !entryCtrl.isLoadingGame(gameEmpty.id),
          );
          expect(
            find.byKey(const Key('adventure_entries_empty_state')),
            findsOneWidget,
          );
          expect(find.text('未記録'), findsOneWidget);

          await tester.tap(
            find.byKey(const Key('game_detail_add_adventure_button')),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(const Key('adventure_cancel_button')),
          );
          await tester.tap(find.byKey(const Key('adventure_cancel_button')));
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('adventure_entries_empty_state')),
            findsOneWidget,
          );
          expect(find.text('0件'), findsOneWidget);
          expect(find.text('未記録'), findsOneWidget);

          // 戻って既存記録のあるゲームを開く
          await tester.tap(find.byKey(const Key('game_detail_back_button')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('既存記録のあるゲーム'));
          await _settleWithRealIo(
            tester,
            waitUntil: () =>
                !entryCtrl.isLoadingGame(gameWithExisting.id) &&
                entryCtrl.entriesForGame(gameWithExisting.id).length == 1,
          );
          expect(find.text('1件'), findsOneWidget);

          // (2) 写真選択アクセス拒否および非対応形式読込失敗の直後でも、画像・文章なしで日付のみ保存成功
          await tester.tap(
            find.byKey(const Key('game_detail_add_adventure_button')),
          );
          await tester.pumpAndSettle();

          picker.nextResult = AdventureImagePickResult.accessDenied(
            '写真へのアクセスが許可されていません。端末の設定から許可してください。',
          );
          await tester.ensureVisible(
            find.byKey(const Key('adventure_photo_pick_button')),
          );
          await tester.tap(
            find.byKey(const Key('adventure_photo_pick_button')),
          );
          await _settleWithRealIo(
            tester,
            waitUntil: () => find
                .byKey(const Key('adventure_photo_error_banner'))
                .evaluate()
                .isNotEmpty,
          );
          expect(
            find.byKey(const Key('adventure_photo_error_banner')),
            findsOneWidget,
          );

          picker.nextResult = AdventureImagePickResult.selected([
            SelectedImageCandidate(
              sourcePath: invalidTextFile.path,
              displayName: 'fake_image.jpg',
            ),
          ]);
          await tester.tap(
            find.byKey(const Key('adventure_photo_pick_button')),
          );
          await _settleWithRealIo(
            tester,
            waitUntil: () => find
                .byKey(const Key('adventure_photo_error_banner'))
                .evaluate()
                .isNotEmpty,
          );
          expect(
            find.byKey(const Key('adventure_photo_error_banner')),
            findsOneWidget,
          );

          // そのまま写真なし・文章なしで保存すると成功する
          await tester.ensureVisible(
            find.byKey(const Key('adventure_save_button')),
          );
          await tester.tap(find.byKey(const Key('adventure_save_button')));
          await _settleWithRealIo(
            tester,
            waitUntil: () =>
                !entryCtrl.isBusy &&
                entryCtrl.entriesForGame(gameWithExisting.id).length == 2,
          );

          final savedDateOnly = entryCtrl
              .entriesForGame(gameWithExisting.id)
              .firstWhere((e) => e.id != existingEntry.id);
          expect(savedDateOnly.isDateOnly, isTrue);
          expect(
            find.byKey(Key('adventure_entry_date_only_${savedDateOnly.id}')),
            findsOneWidget,
          );

          // (3) 日付のみ保存時に DB 失敗・削除済みゲーム失敗が起きても SC-06 に留まり選択日付と既存データを保護
          await tester.tap(
            find.byKey(const Key('game_detail_add_adventure_button')),
          );
          await tester.pumpAndSettle();
          final initialDateText = tester
              .widget<Text>(find.byKey(const Key('adventure_date_value')))
              .data;

          // DB 保存失敗
          faultRepo.failOnSave = true;
          await tester.ensureVisible(
            find.byKey(const Key('adventure_save_button')),
          );
          await tester.tap(find.byKey(const Key('adventure_save_button')));
          await _settleWithRealIo(tester, waitUntil: () => !entryCtrl.isBusy);

          expect(find.text('冒険記録の保存に失敗しました'), findsOneWidget);
          expect(find.text('SC-06'), findsOneWidget);
          expect(
            tester
                .widget<Text>(find.byKey(const Key('adventure_date_value')))
                .data,
            initialDateText,
          );

          // 削除済みゲーム保存失敗
          faultRepo.failOnSave = false;
          faultRepo.failOnSaveMissingGame = true;
          await tester.tap(find.byKey(const Key('adventure_save_button')));
          await _settleWithRealIo(tester, waitUntil: () => !entryCtrl.isBusy);

          expect(find.text('対象のゲームが見つからないため保存できませんでした'), findsOneWidget);
          expect(find.text('SC-06'), findsOneWidget);
          expect(
            tester
                .widget<Text>(find.byKey(const Key('adventure_date_value')))
                .data,
            initialDateText,
          );

          faultRepo.failOnSaveMissingGame = false;
          await tester.ensureVisible(
            find.byKey(const Key('adventure_cancel_button')),
          );
          await tester.tap(find.byKey(const Key('adventure_cancel_button')));
          await tester.pumpAndSettle();

          // 既存データ・管理コピー・元画像がすべて保持されていること
          expect(find.text('2件'), findsOneWidget);
          expect(
            await tester.runAsync(() => File(managedAbsPath).exists()),
            isTrue,
          );
          expect(await tester.runAsync(() => photoA.exists()), isTrue);
          expect(await tester.runAsync(() => photoA.readAsBytes()), _pngBytesA);

          // (4) 日付のみ記録の削除確認ダイアログ表示・キャンセル維持・確定削除
          final deleteBtn = find.byKey(
            Key('adventure_entry_delete_${savedDateOnly.id}'),
          );
          await tester.ensureVisible(deleteBtn);
          await tester.tap(deleteBtn);
          await tester.pumpAndSettle();

          final dialogDetail = tester
              .widget<Text>(
                find.byKey(const Key('adventure_entry_delete_target_detail')),
              )
              .data;
          expect(dialogDetail, '写真: 0枚 / 内容: 日付のみの冒険記録');

          // キャンセルで維持
          await tester.tap(
            find.byKey(const Key('adventure_entry_delete_cancel_button')),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(Key('adventure_entry_card_${savedDateOnly.id}')),
            findsOneWidget,
          );

          // 削除確定で対象のみ削除され、既存記録と画像が保護される
          await tester.ensureVisible(deleteBtn);
          await tester.tap(deleteBtn);
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('adventure_entry_delete_confirm_button')),
          );
          await _settleWithRealIo(
            tester,
            waitUntil: () =>
                !entryCtrl.isBusy &&
                entryCtrl.entriesForGame(gameWithExisting.id).length == 1,
          );

          expect(
            find.byKey(Key('adventure_entry_card_${savedDateOnly.id}')),
            findsNothing,
          );
          final remaining = (await tester.runAsync(
            () => innerRepo.getEntriesByGameId(gameWithExisting.id),
          ))!;
          expect(remaining.map((e) => e.id).toList(), [existingEntry.id]);
          expect(remaining.first.comment, '失われてはいけない既存感想');
          expect(remaining.first.nextTimeMemo, '失われてはいけない既存メモ');
          expect(
            await tester.runAsync(() => File(managedAbsPath).exists()),
            isTrue,
          );
          expect(await tester.runAsync(() => photoA.exists()), isTrue);
        } finally {
          await tester.runAsync(() => db.close());
        }
      },
    );
  });
}
