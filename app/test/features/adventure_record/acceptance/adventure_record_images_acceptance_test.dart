import 'dart:io';

import 'package:app/app/database/app_database.dart';
import 'package:app/features/adventure_record/data/local_adventure_entry_repository.dart';
import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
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

  late Directory tempDir;
  late Directory appDocsDir;
  late Directory galleryDir;
  late String dbPath;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('tmgr94_acceptance_');
    appDocsDir = Directory(p.join(tempDir.path, 'app_docs'))
      ..createSync(recursive: true);
    galleryDir = Directory(p.join(tempDir.path, 'gallery'))
      ..createSync(recursive: true);
    dbPath = p.join(tempDir.path, 'games.db');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('FR-M02 / TMGR-45 / TMGR-94 Acceptance Tests (AT-M06〜AT-M09)', () {
    testWidgets('AT-M06: 端末画像複数追加→保存→表示→別ゲーム非混入→再起動復元→元画像保持', (tester) async {
      final src1 = File(p.join(galleryDir.path, 'scene1.png'))
        ..writeAsBytesSync(_pngBytes);
      final src2 = File(p.join(galleryDir.path, 'scene2.png'))
        ..writeAsBytesSync(_pngBytes);

      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final picker = _ScriptedImagePicker();
      final database = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(() => tester.runAsync(() => database.close()));
      final entryRepo = LocalAdventureEntryRepository(
        database: database,
        mediaStorageService: storage,
      );
      final gameRepo = LocalGameRepository(database: database);
      final gameCtrl = GameController(
        repository: gameRepo,
        relatedRecordGateway: entryRepo,
      );
      final entryCtrl = AdventureRecordController(
        repository: entryRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );

      await tester.runAsync(() async {
        await gameCtrl.registerGame(title: 'ゲームA', platform: 'Switch');
        await gameCtrl.registerGame(title: 'ゲームB', platform: 'PS5');
      });

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl,
          adventureRecordController: entryCtrl,
        ),
      );
      await _settleWithRealIo(tester);

      // ゲームAの詳細へ遷移
      await tester.tap(find.text('ゲームA'));
      await _settleWithRealIo(tester);

      // 冒険を記録する
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      // 2枚選択
      picker.queue.add(
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: src1.path,
            displayName: 'scene1.png',
          ),
          SelectedImageCandidate(
            sourcePath: src2.path,
            displayName: 'scene2.png',
          ),
        ]),
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '美しい遺跡のスクショ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      // SC-05 で保存済み画像2枚が表示されること
      expect(find.text('写真 2枚'), findsOneWidget);
      expect(find.text('美しい遺跡のスクショ'), findsOneWidget);

      // ゲームBには混入しないこと
      await tester.tap(find.byKey(const Key('game_detail_back_button')));
      await _settleWithRealIo(tester);
      await tester.tap(find.text('ゲームB'));
      await _settleWithRealIo(tester);
      expect(
        find.byKey(const Key('adventure_entries_empty_state')),
        findsOneWidget,
      );
      expect(find.text('美しい遺跡のスクショ'), findsNothing);

      // DB再オープン（アプリ再起動相当）後もゲームAの画像付き記録が復元されること
      final gameAId = gameCtrl.games.firstWhere((g) => g.title == 'ゲームA').id;
      await tester.runAsync(() async {
        await database.close();
        final reopenedDb = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        final reopenedEntryRepo = LocalAdventureEntryRepository(
          database: reopenedDb,
          mediaStorageService: storage,
        );
        final restored = await reopenedEntryRepo.getEntriesByGameId(gameAId);
        expect(restored.length, 1);
        expect(restored.first.mediaAssets.length, 2);
        for (final asset in restored.first.mediaAssets) {
          expect(
            await storage.resolveManagedFilePath(asset.originalPath),
            isNotNull,
          );
        }
        await reopenedDb.close();
      });

      // 端末の元画像は改変・削除されていないこと
      expect(src1.existsSync(), isTrue);
      expect(src1.readAsBytesSync(), _pngBytes);
      expect(src2.existsSync(), isTrue);
      expect(src2.readAsBytesSync(), _pngBytes);
    });

    testWidgets('AT-M07: 選択取消・アクセス拒否・読み込み失敗で元画像と既存記録を完全に保持する', (tester) async {
      final existingImg = File(p.join(galleryDir.path, 'existing.png'))
        ..writeAsBytesSync(_pngBytes);
      final badImg = File(p.join(galleryDir.path, 'corrupt.jpg'))
        ..writeAsStringSync('not valid image');

      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final picker = _ScriptedImagePicker();
      final database = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(() => tester.runAsync(() => database.close()));

      final entryRepo = LocalAdventureEntryRepository(
        database: database,
        mediaStorageService: storage,
      );
      final gameRepo = LocalGameRepository(database: database);
      final gameCtrl = GameController(
        repository: gameRepo,
        relatedRecordGateway: entryRepo,
      );
      final entryCtrl = AdventureRecordController(
        repository: entryRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );

      await tester.runAsync(() async {
        await gameCtrl.registerGame(title: 'ゲームA');
        final gameA = gameCtrl.games.single;
        final existingEntry = await entryCtrl.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '既存の画像付き記録',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: existingImg.path,
              displayName: 'existing.png',
            ),
          ],
        );
        expect(existingEntry, isNotNull);
      });

      final gameA = gameCtrl.games.single;

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl,
          adventureRecordController: entryCtrl,
        ),
      );
      await _settleWithRealIo(tester);

      await tester.tap(find.text('ゲームA'));
      await _settleWithRealIo(tester);
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '入力中の感想',
      );

      // 1. 選択取消
      picker.queue.add(AdventureImagePickResult.cancelled());
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);
      expect(
        find.byKey(const Key('adventure_photo_error_banner')),
        findsNothing,
      );
      expect(find.text('入力中の感想'), findsOneWidget);

      // 2. アクセス拒否
      picker.queue.add(AdventureImagePickResult.accessDenied());
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);
      expect(find.textContaining('写真へのアクセスが許可されていません'), findsWidgets);
      expect(find.text('入力中の感想'), findsOneWidget);

      // 3. 読み込み失敗（非対応形式）
      picker.queue.add(
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: badImg.path,
            displayName: 'corrupt.jpg',
          ),
        ]),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);
      expect(find.textContaining('対応していない画像形式'), findsWidgets);
      expect(find.text('入力中の感想'), findsOneWidget);

      // キャンセルで戻り、既存記録・既存画像・元画像がすべて保持されていること
      await tester.ensureVisible(
        find.byKey(const Key('adventure_cancel_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_cancel_button')));
      await _settleWithRealIo(tester);

      await tester.runAsync(() async {
        final entries = await entryRepo.getEntriesByGameId(gameA.id);
        expect(entries.length, 1);
        expect(entries.first.comment, '既存の画像付き記録');
        expect(entries.first.mediaAssets.length, 1);
        expect(
          await storage.resolveManagedFilePath(
            entries.first.mediaAssets.first.originalPath,
          ),
          isNotNull,
        );
      });
      expect(existingImg.existsSync(), isTrue);
      expect(badImg.existsSync(), isTrue);
    });

    testWidgets('AT-M08: 保存途中失敗（2枚目コピー失敗）時に新規コピーを補償削除し入力・元画像・既存記録を保持する', (
      tester,
    ) async {
      final existingImg = File(p.join(galleryDir.path, 'existing.png'))
        ..writeAsBytesSync(_pngBytes);
      final newValidImg = File(p.join(galleryDir.path, 'new_valid.png'))
        ..writeAsBytesSync(_pngBytes);
      final removedAfterPickImg = File(
        p.join(galleryDir.path, 'vanish_later.png'),
      )..writeAsBytesSync(_pngBytes);

      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final picker = _ScriptedImagePicker();
      final database = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(() => tester.runAsync(() => database.close()));

      final entryRepo = LocalAdventureEntryRepository(
        database: database,
        mediaStorageService: storage,
      );
      final gameRepo = LocalGameRepository(database: database);
      final gameCtrl = GameController(
        repository: gameRepo,
        relatedRecordGateway: entryRepo,
      );
      final entryCtrl = AdventureRecordController(
        repository: entryRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );

      await tester.runAsync(() async {
        await gameCtrl.registerGame(title: '保全テストゲーム');
        final game = gameCtrl.games.single;
        final existing = await entryCtrl.createEntry(
          gameId: game.id,
          playedOn: DateTime(2026, 12, 1),
          comment: '既存の記録',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: existingImg.path,
              displayName: 'existing.png',
            ),
          ],
        );
        expect(existing, isNotNull);
      });

      final game = gameCtrl.games.single;
      final originalDir = Directory(
        p.join(appDocsDir.path, 'media', 'original'),
      );
      final initialManagedFiles = originalDir
          .listSync()
          .whereType<File>()
          .map((f) => p.basename(f.path))
          .toList();
      expect(initialManagedFiles.length, 1);

      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameCtrl,
          adventureRecordController: entryCtrl,
        ),
      );
      await _settleWithRealIo(tester);

      await tester.tap(find.text('保全テストゲーム'));
      await _settleWithRealIo(tester);
      await tester.tap(
        find.byKey(const Key('game_detail_add_adventure_button')),
      );
      await tester.pumpAndSettle();

      picker.queue.add(
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: newValidImg.path,
            displayName: 'new_valid.png',
          ),
          SelectedImageCandidate(
            sourcePath: removedAfterPickImg.path,
            displayName: 'vanish_later.png',
          ),
        ]),
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '失敗時も残る感想',
      );

      // 選択後に2枚目ソースが消失した状況（保存途中コピー失敗）を再現
      removedAfterPickImg.deleteSync();

      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      // SC-06 に留まり入力内容が保持され、1枚目の新規コピーは補償削除されていること
      expect(find.text('冒険記録の登録'), findsOneWidget);
      expect(find.text('失敗時も残る感想'), findsOneWidget);
      final filesAfterFailure = originalDir
          .listSync()
          .whereType<File>()
          .map((f) => p.basename(f.path))
          .toList();
      expect(filesAfterFailure, initialManagedFiles);
      expect(newValidImg.existsSync(), isTrue);
      expect(existingImg.existsSync(), isTrue);

      await tester.runAsync(() async {
        final entries = await entryRepo.getEntriesByGameId(game.id);
        expect(entries.length, 1);
        expect(entries.first.comment, '既存の記録');
      });
    });

    testWidgets('AT-M09: 段階的削除で対象ゲームの画像のみ削除し他ゲームと元画像を保護する', (tester) async {
      final srcA = File(p.join(galleryDir.path, 'gameA.png'))
        ..writeAsBytesSync(_pngBytes);
      final srcB = File(p.join(galleryDir.path, 'gameB.png'))
        ..writeAsBytesSync(_pngBytes);

      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final database = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(() => tester.runAsync(() => database.close()));

      final entryRepo = LocalAdventureEntryRepository(
        database: database,
        mediaStorageService: storage,
      );
      final gameRepo = LocalGameRepository(database: database);
      final gameCtrl = GameController(
        repository: gameRepo,
        relatedRecordGateway: entryRepo,
      );
      final entryCtrl = AdventureRecordController(
        repository: entryRepo,
        mediaStorageService: storage,
      );

      await tester.runAsync(() async {
        await gameCtrl.registerGame(title: '削除対象ゲーム');
        await gameCtrl.registerGame(title: '保持対象ゲーム');
        final gameA = gameCtrl.games.firstWhere((g) => g.title == '削除対象ゲーム');
        final gameB = gameCtrl.games.firstWhere((g) => g.title == '保持対象ゲーム');

        final entryA = await entryCtrl.createEntry(
          gameId: gameA.id,
          playedOn: DateTime(2026, 12, 1),
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: srcA.path,
              displayName: 'gameA.png',
            ),
          ],
        );
        final entryB = await entryCtrl.createEntry(
          gameId: gameB.id,
          playedOn: DateTime(2026, 12, 1),
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: srcB.path,
              displayName: 'gameB.png',
            ),
          ],
        );
        expect(entryA, isNotNull);
        expect(entryB, isNotNull);

        final deleted = await gameCtrl.deleteGame(gameA.id);
        expect(deleted, isTrue);

        // ゲームAの記録と管理コピーは削除、ゲームBと端末元画像は完全保持
        expect(await entryRepo.getEntriesByGameId(gameA.id), isEmpty);
        expect(
          await storage.resolveManagedFilePath(
            entryA!.mediaAssets.first.originalPath,
          ),
          isNull,
        );
        final remainingB = await entryRepo.getEntriesByGameId(gameB.id);
        expect(remainingB.length, 1);
        expect(
          await storage.resolveManagedFilePath(
            entryB!.mediaAssets.first.originalPath,
          ),
          isNotNull,
        );
      });
      expect(srcA.existsSync(), isTrue);
      expect(srcB.existsSync(), isTrue);
    });
  });
}
