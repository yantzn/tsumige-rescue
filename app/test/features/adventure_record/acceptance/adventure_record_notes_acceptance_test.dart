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

  group('TMGR-93 / FR-M03 受入テスト (AT-M10〜AT-M11)', () {
    late Directory tempDir;
    late Directory sourceDir;
    late Directory managedDir;
    late String dbPath;
    late File originalImage;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tmgr93_notes_at_');
      sourceDir = Directory(p.join(tempDir.path, 'device_photos'))
        ..createSync(recursive: true);
      managedDir = Directory(p.join(tempDir.path, 'app_docs'))
        ..createSync(recursive: true);
      dbPath = p.join(tempDir.path, 'games.db');
      originalImage = File(p.join(sourceDir.path, 'existing_scene.png'))
        ..writeAsBytesSync(_pngBytes, flush: true);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets('AT-M10: 複数行感想の改行保持・空欄保存・再起動復元・既存記録と添付画像の保持', (tester) async {
      final db1 = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(() => tester.runAsync(() => db1.close()));
      final storage1 = LocalMediaStorageService(
        rootDirectoryProvider: () async => managedDir,
      );
      final entryRepo1 = LocalAdventureEntryRepository(
        database: db1,
        mediaStorageService: storage1,
      );
      final gameRepo1 = LocalGameRepository(database: db1);
      final picker1 = _ScriptedImagePicker()
        ..queue.add(
          AdventureImagePickResult.selected([
            SelectedImageCandidate(
              sourcePath: originalImage.path,
              displayName: 'existing_scene.png',
            ),
          ]),
        );
      final gameCtrl1 = GameController(
        repository: gameRepo1,
        relatedRecordGateway: entryRepo1,
      );
      final entryCtrl1 = AdventureRecordController(
        repository: entryRepo1,
        imagePicker: picker1,
        mediaStorageService: storage1,
      );

      await tester.runAsync(() async {
        await gameCtrl1.registerGame(title: '星降る渓谷の旅', platform: 'Switch');
      });

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl1,
          adventureRecordController: entryCtrl1,
        ),
      );
      await _settleWithRealIo(tester);

      await tester.tap(find.text('星降る渓谷の旅'));
      await _settleWithRealIo(tester);

      // 1件目（既存データ）: 添付画像付きの冒険記録を作成
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '既存の画像付き記録',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      expect(find.text('1件'), findsOneWidget);
      expect(find.text('写真 1枚'), findsOneWidget);
      expect(find.text('既存の画像付き記録'), findsOneWidget);

      // 2件目: 複数行・連続空行・CRLF混在を含む感想・出来事を保存
      const rawMultilineInput =
          '1行目：古びた橋を渡った。\r\n\r\n3行目：星空がとても綺麗だった✨\n  ・隠し宝箱を発見';
      const expectedNormalized =
          '1行目：古びた橋を渡った。\n\n3行目：星空がとても綺麗だった✨\n  ・隠し宝箱を発見';

      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        rawMultilineInput,
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      expect(find.text('2件'), findsOneWidget);
      expect(find.text(expectedNormalized), findsOneWidget);

      // 3件目: 感想・出来事を空欄のまま（画像なし）保存
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      expect(find.text('3件'), findsOneWidget);
      expect(find.text('日付のみの冒険記録'), findsOneWidget);

      // 4件目: 感想・出来事を空欄のまま（画像あり）保存
      picker1.queue.add(
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: originalImage.path,
            displayName: 'existing_scene.png',
          ),
        ]),
      );
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      expect(find.text('4件'), findsOneWidget);

      // DB再オープン（アプリ再起動相当）後も4件すべて復元され、改行・空欄・既存画像が保持されること
      final gameId = gameCtrl1.games.first.id;
      await tester.runAsync(() async {
        await db1.close();
        final reopenedDb = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        try {
          final reopenedStorage = LocalMediaStorageService(
            rootDirectoryProvider: () async => managedDir,
          );
          final reopenedEntryRepo = LocalAdventureEntryRepository(
            database: reopenedDb,
            mediaStorageService: reopenedStorage,
          );
          final restored = await reopenedEntryRepo.getEntriesByGameId(gameId);
          expect(restored.length, 4);

          final restoredMultiline = restored.firstWhere(
            (e) => e.comment == expectedNormalized,
          );
          expect(restoredMultiline.comment, expectedNormalized);

          final restoredBlankNoMedia = restored.firstWhere(
            (e) => e.comment == null && e.mediaAssets.isEmpty,
          );
          expect(restoredBlankNoMedia.comment, isNull);

          final restoredBlankWithMedia = restored.firstWhere(
            (e) => e.comment == null && e.mediaAssets.isNotEmpty,
          );
          expect(restoredBlankWithMedia.comment, isNull);
          expect(restoredBlankWithMedia.mediaAssets.length, 1);

          final restoredMediaEntry = restored.firstWhere(
            (e) => e.comment == '既存の画像付き記録' && e.mediaAssets.isNotEmpty,
          );
          final managedFilePath = await reopenedStorage.resolveManagedFilePath(
            restoredMediaEntry.mediaAssets.first.originalPath,
          );
          expect(managedFilePath, isNotNull);
          expect(await File(managedFilePath!).exists(), isTrue);
        } finally {
          await reopenedDb.close();
        }
      });

      // 端末の元画像が保持されていること
      expect(originalImage.existsSync(), isTrue);
      expect(originalImage.readAsBytesSync(), _pngBytes);
    });

    testWidgets('AT-M11: 複数行感想のキャンセル・保存失敗時入力保持と既存記録・添付画像の保護', (tester) async {
      final db = AppDatabase(factory: databaseFactoryFfi, databasePath: dbPath);
      addTearDown(() => tester.runAsync(() => db.close()));
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => managedDir,
      );
      final baseEntryRepo = LocalAdventureEntryRepository(
        database: db,
        mediaStorageService: storage,
      );
      final entryRepo = _FailingSaveRepository(baseEntryRepo);
      final gameRepo = LocalGameRepository(database: db);
      final picker = _ScriptedImagePicker()
        ..queue.add(
          AdventureImagePickResult.selected([
            SelectedImageCandidate(
              sourcePath: originalImage.path,
              displayName: 'existing_scene.png',
            ),
          ]),
        );
      final gameCtrl = GameController(
        repository: gameRepo,
        relatedRecordGateway: baseEntryRepo,
      );
      final entryCtrl = AdventureRecordController(
        repository: entryRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );

      await tester.runAsync(() async {
        await gameCtrl.registerGame(title: '霧の港の記憶', platform: 'PS5');
      });

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl,
          adventureRecordController: entryCtrl,
        ),
      );
      await _settleWithRealIo(tester);

      await tester.tap(find.text('霧の港の記憶'));
      await _settleWithRealIo(tester);

      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '守られるべき既存記録\n2行目',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      final gameId = gameCtrl.games.first.id;
      final existingManagedPath = await tester.runAsync(() async {
        final existingEntry = (await baseEntryRepo.getEntriesByGameId(
          gameId,
        )).first;
        final resolved = await storage.resolveManagedFilePath(
          existingEntry.mediaAssets.first.originalPath,
        );
        expect(resolved, isNotNull);
        return resolved;
      });

      // 1. 保存失敗時: 封蝋エラー表示で SC-06 に留まり、選択画像と複数行感想が保持される
      picker.queue.add(
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: originalImage.path,
            displayName: 'draft_scene.png',
          ),
        ]),
      );
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);

      const draftMultiline = '保存失敗でも消えない感想\n\n3行目の下書き';
      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        draftMultiline,
      );
      entryRepo.failNextSave = true;
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      expect(find.text('SC-06'), findsOneWidget);
      expect(find.text('冒険記録の保存に失敗しました'), findsOneWidget);
      expect(find.text(draftMultiline), findsOneWidget);
      expect(
        find.byKey(const Key('adventure_photo_preview_0')),
        findsOneWidget,
      );

      // 2. キャンセル押下: 保存されず SC-05 へ戻り、既存記録・添付画像・元画像が保持される
      await tester.ensureVisible(
        find.byKey(const Key('adventure_cancel_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_cancel_button')));
      await _settleWithRealIo(tester);

      expect(find.text('SC-05'), findsOneWidget);
      expect(find.text('1件'), findsOneWidget);
      expect(find.text('守られるべき既存記録\n2行目'), findsOneWidget);
      expect(find.text('写真 1枚'), findsOneWidget);
      expect(find.text(draftMultiline), findsNothing);

      await tester.runAsync(() async {
        expect(await File(existingManagedPath!).exists(), isTrue);
        expect(await originalImage.exists(), isTrue);
        expect(await originalImage.readAsBytes(), _pngBytes);
      });
    });
  });
}
