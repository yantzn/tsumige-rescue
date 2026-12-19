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

class _FaultInjectableDateRepository implements AdventureEntryRepository {
  _FaultInjectableDateRepository(this._inner);

  final AdventureEntryRepository _inner;
  bool failNextDateUpdate = false;
  bool failNextDateUpdateMissing = false;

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
  Future<void> updateEntry(AdventureEntry entry) => _inner.updateEntry(entry);

  @override
  Future<void> deleteEntry({required String gameId, required String entryId}) =>
      _inner.deleteEntry(gameId: gameId, entryId: entryId);

  @override
  Future<void> updateEntryDate({
    required String entryId,
    required DateTime playedOn,
    required DateTime updatedAt,
  }) async {
    if (failNextDateUpdateMissing) {
      failNextDateUpdateMissing = false;
      throw StateError('対象の冒険記録が見つかりません: $entryId');
    }
    if (failNextDateUpdate) {
      failNextDateUpdate = false;
      throw Exception('simulated db update failure');
    }
    await _inner.updateEntryDate(
      entryId: entryId,
      playedOn: playedOn,
      updatedAt: updatedAt,
    );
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

  group('TMGR-95 / FR-M04 受入テスト (AT-M12〜AT-M13)', () {
    late Directory tempDir;
    late Directory sourceDir;
    late Directory managedDir;
    late String dbPath;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tmgr95_date_acc_');
      sourceDir = Directory(p.join(tempDir.path, 'gallery'))
        ..createSync(recursive: true);
      managedDir = Directory(p.join(tempDir.path, 'app_docs'))
        ..createSync(recursive: true);
      dbPath = p.join(tempDir.path, 'games.db');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets(
      'AT-M12: 正常系 日付修正で表示・時系列順・最終記録日が更新され、再起動後も感想・次回メモ・添付画像・管理コピー・元画像・他ゲーム記録が保持される',
      (tester) async {
        final sourcePhoto = File(p.join(sourceDir.path, 'boss_clear.png'))
          ..writeAsBytesSync(_pngBytes, flush: true);
        final originalPhotoBytes = sourcePhoto.readAsBytesSync();

        final db1 = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        final storage1 = LocalMediaStorageService(
          rootDirectoryProvider: () async => managedDir,
        );
        final entryRepo1 = LocalAdventureEntryRepository(
          database: db1,
          mediaStorageService: storage1,
        );
        final gameRepo1 = LocalGameRepository(database: db1);
        final gameCtrl1 = GameController(
          repository: gameRepo1,
          relatedRecordGateway: entryRepo1,
        );
        final picker1 = _ScriptedImagePicker();
        final advCtrl1 = AdventureRecordController(
          repository: entryRepo1,
          imagePicker: picker1,
          mediaStorageService: storage1,
        );

        await tester.runAsync(() async {
          await gameCtrl1.registerGame(
            title: 'クロノ・クロニクル',
            platform: 'Nintendo Switch',
          );
          await gameCtrl1.registerGame(title: '別ゲームの冒険', platform: 'PS5');
        });
        final gameA = gameCtrl1.games.firstWhere((g) => g.title == 'クロノ・クロニクル');
        final gameB = gameCtrl1.games.firstWhere((g) => g.title == '別ゲームの冒険');

        late AdventureEntry olderWithPhoto;
        late AdventureEntry newerEntry;
        late AdventureEntry otherGameEntry;
        await tester.runAsync(() async {
          olderWithPhoto = (await advCtrl1.createEntry(
            gameId: gameA.id,
            playedOn: DateTime(2026, 11, 10),
            comment: '1行目: 古い森の遺跡を突破！\n\n2行目: 秘密の宝箱も回収した。',
            nextTimeMemo: '次回は北の城へ向かう',
            selectedImages: [
              SelectedImageCandidate(
                sourcePath: sourcePhoto.path,
                displayName: 'boss_clear.png',
              ),
            ],
          ))!;
          newerEntry = (await advCtrl1.createEntry(
            gameId: gameA.id,
            playedOn: DateTime(2026, 11, 20),
            comment: '港町で装備を整えた。',
          ))!;
          otherGameEntry = (await advCtrl1.createEntry(
            gameId: gameB.id,
            playedOn: DateTime(2026, 11, 15),
            comment: '別ゲームの既存記録',
          ))!;
        });

        await tester.pumpWidget(
          TsumigeRescueApp(
            controller: gameCtrl1,
            adventureRecordController: advCtrl1,
          ),
        );
        await _settleWithRealIo(tester);

        // ゲームAの詳細画面（SC-05）を開く
        await tester.tap(find.text('クロノ・クロニクル'));
        await _settleWithRealIo(tester);

        // 初期状態: 最終記録日は 2026/11/20、並び順は newerEntry(11/20) → olderWithPhoto(11/10)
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
              .getTopLeft(
                find.byKey(Key('adventure_entry_card_${newerEntry.id}')),
              )
              .dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(Key('adventure_entry_card_${olderWithPhoto.id}')),
                )
                .dy,
          ),
        );
        expect(
          find.byKey(Key('adventure_entry_media_gallery_${olderWithPhoto.id}')),
          findsOneWidget,
        );

        // 過去日（11/10）の画像付き記録の「日付を変更」をタップして 11/25 へ修正
        final editBtn = find.byKey(
          Key('adventure_entry_edit_date_${olderWithPhoto.id}'),
        );
        await tester.ensureVisible(editBtn);
        await tester.pumpAndSettle();
        await tester.tap(editBtn);
        await tester.pumpAndSettle();

        expect(find.text('冒険した日を変更'), findsOneWidget);
        await tester.tap(find.text('25'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('決定'));
        await _settleWithRealIo(tester);

        // 修正後: 表示日付・最終記録日・時系列順（先頭へ移動）が更新され、感想・次回メモ・添付画像が保持される
        expect(find.text('冒険日を更新しました'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(Key('adventure_entry_date_${olderWithPhoto.id}')),
              )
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
              .getTopLeft(
                find.byKey(Key('adventure_entry_card_${olderWithPhoto.id}')),
              )
              .dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(Key('adventure_entry_card_${newerEntry.id}')),
                )
                .dy,
          ),
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(Key('adventure_entry_comment_${olderWithPhoto.id}')),
              )
              .data,
          '1行目: 古い森の遺跡を突破！\n\n2行目: 秘密の宝箱も回収した。',
        );
        expect(find.text('次回は北の城へ向かう'), findsOneWidget);
        expect(
          find.byKey(Key('adventure_entry_media_gallery_${olderWithPhoto.id}')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(
                  Key('adventure_entry_media_count_${olderWithPhoto.id}'),
                ),
              )
              .data,
          '写真 1枚',
        );

        // 管理コピーと元画像が保持されていること
        final managedPath = await tester.runAsync(
          () => storage1.resolveManagedFilePath(
            olderWithPhoto.mediaAssets.single.originalPath,
          ),
        );
        expect(managedPath, isNotNull);
        expect(File(managedPath!).existsSync(), isTrue);
        expect(sourcePhoto.readAsBytesSync(), originalPhotoBytes);

        // アプリ再起動相当（DBクローズ＆再オープン）後も修正後の日付・時系列順・添付画像・別ゲーム記録が保持される
        await tester.runAsync(() => db1.close());
        final db2 = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        final storage2 = LocalMediaStorageService(
          rootDirectoryProvider: () async => managedDir,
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
        final advCtrl2 = AdventureRecordController(
          repository: entryRepo2,
          mediaStorageService: storage2,
        );

        await tester.pumpWidget(
          TsumigeRescueApp(
            controller: gameCtrl2,
            adventureRecordController: advCtrl2,
          ),
        );
        await _settleWithRealIo(tester);

        await tester.tap(find.text('クロノ・クロニクル'));
        await _settleWithRealIo(tester);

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
              .getTopLeft(
                find.byKey(Key('adventure_entry_card_${olderWithPhoto.id}')),
              )
              .dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(Key('adventure_entry_card_${newerEntry.id}')),
                )
                .dy,
          ),
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(Key('adventure_entry_date_${olderWithPhoto.id}')),
              )
              .data,
          '2026/11/25',
        );
        expect(
          find.byKey(Key('adventure_entry_media_gallery_${olderWithPhoto.id}')),
          findsOneWidget,
        );

        // 別ゲームの記録も影響を受けていないこと
        final restoredOtherEntries = await tester.runAsync(
          () => entryRepo2.getEntriesByGameId(gameB.id),
        );
        expect(restoredOtherEntries, hasLength(1));
        expect(restoredOtherEntries!.single.id, otherGameEntry.id);
        expect(restoredOtherEntries.single.playedOn, DateTime(2026, 11, 15));

        await tester.runAsync(() => db2.close());
      },
    );

    testWidgets(
      'AT-M13: 異常系・空状態 記録0件空状態・日付変更キャンセル・DB更新失敗/未存在エラー時に既存記録・添付画像・元画像が保持される',
      (tester) async {
        final sourcePhoto = File(p.join(sourceDir.path, 'existing.png'))
          ..writeAsBytesSync(_pngBytes, flush: true);

        final db = AppDatabase(
          factory: databaseFactoryFfi,
          databasePath: dbPath,
        );
        final storage = LocalMediaStorageService(
          rootDirectoryProvider: () async => managedDir,
        );
        final realRepo = LocalAdventureEntryRepository(
          database: db,
          mediaStorageService: storage,
        );
        final faultRepo = _FaultInjectableDateRepository(realRepo);
        final gameRepo = LocalGameRepository(database: db);
        final gameCtrl = GameController(
          repository: gameRepo,
          relatedRecordGateway: realRepo,
        );
        final advCtrl = AdventureRecordController(
          repository: faultRepo,
          mediaStorageService: storage,
        );

        await tester.runAsync(() async {
          await gameCtrl.registerGame(title: '空状態のゲーム', platform: 'PC');
          await gameCtrl.registerGame(
            title: '既存記録ありゲーム',
            platform: 'Nintendo Switch',
          );
        });
        final emptyGame = gameCtrl.games.firstWhere(
          (g) => g.title == '空状態のゲーム',
        );
        final activeGame = gameCtrl.games.firstWhere(
          (g) => g.title == '既存記録ありゲーム',
        );

        late AdventureEntry savedEntry;
        await tester.runAsync(() async {
          savedEntry = (await advCtrl.createEntry(
            gameId: activeGame.id,
            playedOn: DateTime(2026, 11, 12),
            comment: '大切な記録本文',
            selectedImages: [
              SelectedImageCandidate(
                sourcePath: sourcePhoto.path,
                displayName: 'existing.png',
              ),
            ],
          ))!;
        });

        await tester.pumpWidget(
          TsumigeRescueApp(
            controller: gameCtrl,
            adventureRecordController: advCtrl,
          ),
        );
        await _settleWithRealIo(tester);

        // 1. 記録0件ゲームの空状態・最終記録日「未記録」確認
        await tester.tap(find.text(emptyGame.title));
        await _settleWithRealIo(tester);
        expect(
          find.byKey(const Key('adventure_entries_empty_state')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('game_detail_last_adventure_date')),
              )
              .data,
          '未記録',
        );

        await tester.tap(find.byKey(const Key('game_detail_back_button')));
        await _settleWithRealIo(tester);

        // 2. 既存記録ありゲームで日付ピッカーをキャンセル → 無変更
        await tester.tap(find.text(activeGame.title));
        await _settleWithRealIo(tester);

        final editBtn = find.byKey(
          Key('adventure_entry_edit_date_${savedEntry.id}'),
        );
        await tester.ensureVisible(editBtn);
        await tester.pumpAndSettle();
        await tester.tap(editBtn);
        await tester.pumpAndSettle();

        await tester.tap(find.text('18'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('キャンセル'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(
                find.byKey(Key('adventure_entry_date_${savedEntry.id}')),
              )
              .data,
          '2026/11/12',
        );

        // 3. DB更新失敗時 → エラー通知され、日付・感想・添付画像が保持される
        faultRepo.failNextDateUpdate = true;
        await tester.tap(editBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('22'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('決定'));
        await _settleWithRealIo(tester);

        expect(find.text('冒険日の更新に失敗しました'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(Key('adventure_entry_date_${savedEntry.id}')),
              )
              .data,
          '2026/11/12',
        );
        expect(find.text('大切な記録本文'), findsOneWidget);
        expect(
          find.byKey(Key('adventure_entry_media_gallery_${savedEntry.id}')),
          findsOneWidget,
        );

        // 4. 対象未存在エラー時 → 専用メッセージが表示され、既存データが壊れない
        faultRepo.failNextDateUpdateMissing = true;
        await tester.tap(editBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('24'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('決定'));
        await _settleWithRealIo(tester);

        expect(find.text('対象の冒険記録が見つからないため日付を更新できませんでした'), findsOneWidget);

        // DB上の実データ・管理コピー・元画像が無傷であること
        final dbEntries = await tester.runAsync(
          () => realRepo.getEntriesByGameId(activeGame.id),
        );
        expect(dbEntries, hasLength(1));
        expect(dbEntries!.single.playedOn, DateTime(2026, 11, 12));
        expect(dbEntries.single.comment, '大切な記録本文');
        expect(dbEntries.single.mediaAssets, hasLength(1));
        final managedPath = await tester.runAsync(
          () => storage.resolveManagedFilePath(
            dbEntries.single.mediaAssets.single.originalPath,
          ),
        );
        expect(File(managedPath!).existsSync(), isTrue);
        expect(sourcePhoto.existsSync(), isTrue);

        await tester.runAsync(() => db.close());
      },
    );
  });
}
