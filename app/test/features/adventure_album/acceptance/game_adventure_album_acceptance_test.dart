import 'dart:io';

import 'package:app/app/database/app_database.dart';
import 'package:app/app/theme/antique_book_theme.dart';
import 'package:app/features/adventure_album/data/local_adventure_album_repository.dart';
import 'package:app/features/adventure_album/domain/adventure_album_repository.dart';
import 'package:app/features/adventure_album/domain/album_date_group.dart';
import 'package:app/features/adventure_album/domain/game_album_summary.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_controller.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_screen.dart';
import 'package:app/features/adventure_record/data/local_adventure_entry_repository.dart';
import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/adventure_image_picker.dart';
import 'package:app/features/adventure_record/presentation/adventure_record_controller.dart';
import 'package:app/features/game_library/data/local_game_repository.dart';
import 'package:app/features/game_library/domain/game.dart';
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

class _FakeImagePicker implements AdventureImagePicker {
  AdventureImagePickResult nextResult = AdventureImagePickResult.cancelled();

  @override
  Future<AdventureImagePickResult> pickImages() async => nextResult;
}

class _FaultInjectableAlbumRepository implements AdventureAlbumRepository {
  _FaultInjectableAlbumRepository(this._inner);

  final AdventureAlbumRepository _inner;
  bool failSummaries = false;
  bool failAlbum = false;

  @override
  Future<List<GameAlbumSummary>> getGameAlbumSummaries() {
    if (failSummaries) {
      return Future.error(Exception('模擬アルバム一覧取得障害'));
    }
    return _inner.getGameAlbumSummaries();
  }

  @override
  Future<Game?> getGameById(String gameId) {
    if (failAlbum) {
      return Future.error(Exception('模擬ゲーム取得障害'));
    }
    return _inner.getGameById(gameId);
  }

  @override
  Future<List<AdventureEntry>> getAlbumEntriesByGameId(String gameId) {
    if (failAlbum) {
      return Future.error(Exception('模擬冒険記録取得障害'));
    }
    return _inner.getAlbumEntriesByGameId(gameId);
  }
}

void main() {
  sqfliteFfiInit();

  group('TMGR-103（統合元 TMGR-106 / FR-A01）ゲーム別冒険アルバム 受入テスト', () {
    late Directory tempDir;
    late Directory managedDir;
    late Directory devicePhotoDir;
    late String dbPath;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tmgr103_acceptance_');
      managedDir = Directory(p.join(tempDir.path, 'managed'))
        ..createSync(recursive: true);
      devicePhotoDir = Directory(p.join(tempDir.path, 'device_photos'))
        ..createSync(recursive: true);
      dbPath = p.join(tempDir.path, 'games.db');
    });

    Future<void> settleWithRealIo(
      WidgetTester tester, {
      bool Function()? isBusy,
    }) async {
      await tester.pump();
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        final busy = isBusy?.call() ?? false;
        if (i >= 12 &&
            !busy &&
            find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    tearDown(() async {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      for (var attempt = 0; attempt < 5; attempt++) {
        if (!tempDir.existsSync()) break;
        try {
          tempDir.deleteSync(recursive: true);
          break;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    });

    Future<
      ({
        AppDatabase db,
        LocalGameRepository gameRepo,
        LocalAdventureEntryRepository entryRepo,
        LocalAdventureAlbumRepository albumRepo,
        _FaultInjectableAlbumRepository faultAlbumRepo,
        LocalMediaStorageService storage,
        _FakeImagePicker picker,
        GameController gameController,
        AdventureRecordController recordController,
        AdventureAlbumController albumController,
      })
    >
    launchSession(WidgetTester tester) async {
      final db = AppDatabase(factory: databaseFactoryFfi, databasePath: dbPath);
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => managedDir,
      );
      final picker = _FakeImagePicker();
      final gameRepo = LocalGameRepository(database: db);
      final entryRepo = LocalAdventureEntryRepository(
        database: db,
        mediaStorageService: storage,
      );
      final albumRepo = LocalAdventureAlbumRepository(database: db);
      final faultAlbumRepo = _FaultInjectableAlbumRepository(albumRepo);
      final gameController = GameController(
        repository: gameRepo,
        relatedRecordGateway: entryRepo,
      );
      final recordController = AdventureRecordController(
        repository: entryRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );
      final albumController = AdventureAlbumController(
        repository: faultAlbumRepo,
        mediaStorageService: storage,
      );

      await tester.runAsync(() => gameController.loadGames());
      await tester.pumpWidget(
        TsumigeRescueApp(
          controller: gameController,
          adventureRecordController: recordController,
          adventureAlbumController: albumController,
        ),
      );
      await tester.pumpAndSettle();

      addTearDown(() => tester.runAsync(() => db.close()));

      return (
        db: db,
        gameRepo: gameRepo,
        entryRepo: entryRepo,
        albumRepo: albumRepo,
        faultAlbumRepo: faultAlbumRepo,
        storage: storage,
        picker: picker,
        gameController: gameController,
        recordController: recordController,
        albumController: albumController,
      );
    }

    testWidgets(
      'AT-A01: 0件からゲーム登録・SC-18/SC-07閲覧・空状態・記録追加・別ゲーム非混入・SC-05導線・再起動復元を検証する',
      (tester) async {
        final originalPhoto = File(p.join(devicePhotoDir.path, 'memory_a.png'));
        originalPhoto.writeAsBytesSync(_pngBytesA);

        final s1 = await launchSession(tester);

        // 1. SC-03 → SC-18（0件空状態）→ SC-04 でゲームAを登録して SC-18 へ直接復帰
        await tester.tap(find.byKey(const Key('shelf_album_list_button')));
        await settleWithRealIo(tester);

        expect(find.text('SC-18'), findsOneWidget);
        expect(find.byKey(const Key('album_list_empty_state')), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('album_list_register_game_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('SC-04'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('game_title_input')),
          '遺跡のエコーズ',
        );
        await tester.enterText(
          find.byKey(const Key('game_platform_input')),
          'Nintendo Switch',
        );
        final saveGameBtn = find.byKey(const Key('game_form_save_button'));
        await tester.ensureVisible(saveGameBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveGameBtn);
        await settleWithRealIo(tester);

        // SC-18 へ直接復帰し、ゲームAが 0件・まだ記録なし で表示される
        expect(find.text('SC-18'), findsOneWidget);
        expect(find.text('遺跡のエコーズ'), findsOneWidget);
        expect(find.text('記録：0件'), findsOneWidget);
        expect(find.text('最終：まだ記録なし'), findsOneWidget);

        // SC-03 へ戻り、ゲームBを通常登録 → 自動遷移した SC-05 に「アルバムを見る」があることを確認
        await tester.tap(find.byKey(const Key('album_list_back_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('add_game_fab')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('game_title_input')),
          '潮の町と塔の物語',
        );
        await tester.ensureVisible(saveGameBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveGameBtn);
        await settleWithRealIo(tester);

        expect(find.text('SC-05'), findsOneWidget);
        expect(
          find.byKey(const Key('game_detail_album_button')),
          findsOneWidget,
        );

        // SC-03 → SC-18 を開き、2ゲームとも 0件表示
        await tester.tap(find.byKey(const Key('game_detail_back_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('shelf_album_list_button')));
        await settleWithRealIo(tester);

        final gameA = s1.gameController.games.firstWhere(
          (g) => g.title == '遺跡のエコーズ',
        );
        final gameB = s1.gameController.games.firstWhere(
          (g) => g.title == '潮の町と塔の物語',
        );

        expect(
          find.byKey(Key('album_summary_cover_placeholder_${gameA.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('album_summary_cover_placeholder_${gameB.id}')),
          findsOneWidget,
        );

        // 2. ゲームAの SC-07 を開き空状態を確認 → SC-06 で写真＋複数行感想＋次回メモを保存
        await tester.tap(find.byKey(Key('album_summary_card_${gameA.id}')));
        await settleWithRealIo(tester);

        expect(find.text('SC-07'), findsOneWidget);
        expect(find.byKey(const Key('album_empty_state')), findsOneWidget);
        expect(
          find.byKey(const Key('album_back_to_list_button')),
          findsOneWidget,
        );

        s1.picker.nextResult = AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: originalPhoto.path,
            displayName: 'memory_a.png',
          ),
        ]);

        final addFromEmpty = find.byKey(
          const Key('album_empty_add_record_button'),
        );
        await tester.ensureVisible(addFromEmpty);
        await tester.pumpAndSettle();
        await tester.tap(addFromEmpty);
        await tester.pumpAndSettle();

        final pickBtn = find.byKey(const Key('adventure_photo_pick_button'));
        await tester.ensureVisible(pickBtn);
        await tester.pumpAndSettle();
        await tester.tap(pickBtn);
        await settleWithRealIo(tester);

        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '森の石橋を発見\n光が差し込んでいた',
        );
        await tester.enterText(
          find.byKey(const Key('adventure_next_memo_field')),
          '次は地下遺跡を調べる',
        );

        final saveEntryBtn = find.byKey(const Key('adventure_save_button'));
        await tester.ensureVisible(saveEntryBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveEntryBtn);
        await settleWithRealIo(tester);

        // SC-07 へ戻り、新しい記録が即時表示される
        expect(find.text('SC-07'), findsOneWidget);
        expect(find.byKey(const Key('album_empty_state')), findsNothing);
        expect(find.text('1件'), findsOneWidget);
        expect(find.text('森の石橋を発見\n光が差し込んでいた'), findsOneWidget);
        expect(find.text('次は地下遺跡を調べる'), findsOneWidget);

        // さらに日付のみ記録を1件追加
        final addRecordBtn = find.byKey(const Key('album_add_record_button'));
        await tester.ensureVisible(addRecordBtn);
        await tester.pumpAndSettle();
        await tester.tap(addRecordBtn);
        await tester.pumpAndSettle();

        await tester.ensureVisible(saveEntryBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveEntryBtn);
        await settleWithRealIo(
          tester,
          isBusy: () =>
              s1.recordController.isBusy ||
              s1.albumController.isLoadingAlbum(gameA.id),
        );

        await tester.scrollUntilVisible(
          find.byKey(const Key('album_game_info_bar')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('2件'), findsOneWidget);
        expect(find.text('日付のみの冒険記録'), findsOneWidget);

        // 3. 「一覧へ戻る」で SC-18 へ戻るとゲームAの件数・代表写真が更新、ゲームBは0件維持
        final backToListBtn = find.byKey(
          const Key('album_back_to_list_button'),
        );
        await tester.ensureVisible(backToListBtn);
        await tester.pumpAndSettle();
        await tester.tap(backToListBtn);
        await settleWithRealIo(tester);

        expect(find.text('SC-18'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(Key('album_summary_count_${gameA.id}')))
              .data,
          '記録：2件',
        );
        expect(
          find.byKey(Key('album_summary_cover_image_${gameA.id}')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(find.byKey(Key('album_summary_count_${gameB.id}')))
              .data,
          '記録：0件',
        );

        // 4. ゲームBの SC-07 は空状態のままでゲームAの記録が一切混入しない
        await tester.tap(find.byKey(Key('album_summary_card_${gameB.id}')));
        await settleWithRealIo(tester);

        expect(find.byKey(const Key('album_empty_state')), findsOneWidget);
        expect(find.text('森の石橋を発見\n光が差し込んでいた'), findsNothing);
        expect(find.text('次は地下遺跡を調べる'), findsNothing);

        // 5. SC-05（ゲームA詳細）→「アルバムを見る」からも同一の SC-07 を閲覧（一覧へ戻る非表示）
        await tester.tap(find.byKey(const Key('album_back_to_list_button')));
        await settleWithRealIo(tester);
        await tester.tap(find.byKey(const Key('album_list_back_button')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('遺跡のエコーズ'));
        await settleWithRealIo(tester);
        final detailAlbumBtn = find.byKey(
          const Key('game_detail_album_button'),
        );
        await tester.ensureVisible(detailAlbumBtn);
        await tester.pumpAndSettle();
        await tester.tap(detailAlbumBtn);
        await settleWithRealIo(tester);

        expect(find.text('SC-07'), findsOneWidget);
        expect(
          find.byKey(const Key('album_back_to_list_button')),
          findsNothing,
        );
        expect(find.text('2件'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('森の石橋を発見\n光が差し込んでいた'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await settleWithRealIo(tester);
        expect(find.text('森の石橋を発見\n光が差し込んでいた'), findsOneWidget);

        // 6. アプリ再起動相当（DBクローズ→新セッション起動）後も全データと元画像が保持される
        await tester.runAsync(() => s1.db.close());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        await launchSession(tester);

        await tester.tap(find.byKey(const Key('shelf_album_list_button')));
        await settleWithRealIo(tester);

        expect(
          tester
              .widget<Text>(find.byKey(Key('album_summary_count_${gameA.id}')))
              .data,
          '記録：2件',
        );
        expect(
          tester
              .widget<Text>(find.byKey(Key('album_summary_count_${gameB.id}')))
              .data,
          '記録：0件',
        );

        await tester.tap(find.byKey(Key('album_summary_card_${gameA.id}')));
        await settleWithRealIo(tester);

        expect(find.text('2件'), findsOneWidget);
        expect(find.text('日付のみの冒険記録'), findsOneWidget);
        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('森の石橋を発見\n光が差し込んでいた'),
          250,
          scrollable: scrollable,
        );
        await settleWithRealIo(tester);
        expect(find.text('森の石橋を発見\n光が差し込んでいた'), findsOneWidget);
        expect(find.text('次は地下遺跡を調べる'), findsOneWidget);
        // 端末元画像が改変・削除されていないこと
        expect(originalPhoto.existsSync(), isTrue);
        expect(originalPhoto.readAsBytesSync(), equals(_pngBytesA));
      },
    );

    testWidgets('AT-A02: 読み込み障害・再試行復旧・キャッシュ保持・削除済みゲーム安全案内・既存データ保護を検証する', (
      tester,
    ) async {
      final originalPhoto = File(p.join(devicePhotoDir.path, 'orig.png'));
      originalPhoto.writeAsBytesSync(_pngBytesA);

      final s = await launchSession(tester);
      addTearDown(() => tester.runAsync(() => s.db.close()));

      final gameA = Game.create(id: 'game-a', title: '保護対象ゲームA');
      final gameB = Game.create(id: 'game-b', title: '保護対象ゲームB');
      await tester.runAsync(() async {
        await s.gameRepo.saveGame(gameA);
        await s.gameRepo.saveGame(gameB);
        final imported = await s.storage.importImage(
          mediaId: 'm-a-1',
          entryId: 'e-a-1',
          sourcePath: originalPhoto.path,
          sortOrder: 0,
        );
        await s.entryRepo.saveEntry(
          AdventureEntry.create(
            id: 'e-a-1',
            gameId: gameA.id,
            playedOn: DateTime(2026, 12, 10),
            comment: 'ゲームAの大切な記録',
            mediaAssets: [imported],
          ),
        );
        await s.entryRepo.saveEntry(
          AdventureEntry.create(
            id: 'e-b-1',
            gameId: gameB.id,
            playedOn: DateTime(2026, 12, 11),
            comment: 'ゲームBの記録',
          ),
        );
        await s.gameController.loadGames();
      });
      await tester.pumpAndSettle();

      // 1. SC-18 初回障害 → 再試行復旧
      s.faultAlbumRepo.failSummaries = true;
      await tester.tap(find.byKey(const Key('shelf_album_list_button')));
      await settleWithRealIo(tester);

      expect(find.byKey(const Key('album_list_error_state')), findsOneWidget);

      s.faultAlbumRepo.failSummaries = false;
      await tester.tap(find.byKey(const Key('album_list_retry_button')));
      await settleWithRealIo(tester);

      expect(find.text('保護対象ゲームA'), findsOneWidget);
      expect(find.text('保護対象ゲームB'), findsOneWidget);

      // 2. SC-07 初回障害 → 再試行復旧 → キャッシュ保持再読込障害
      s.faultAlbumRepo.failAlbum = true;
      await tester.tap(find.byKey(Key('album_summary_card_${gameA.id}')));
      await settleWithRealIo(tester);

      expect(find.byKey(const Key('album_error_state')), findsOneWidget);
      expect(find.byKey(const Key('album_game_info_bar')), findsNothing);

      s.faultAlbumRepo.failAlbum = false;
      await tester.tap(find.byKey(const Key('album_retry_button')));
      await settleWithRealIo(tester);

      expect(find.text('ゲームAの大切な記録'), findsOneWidget);

      s.faultAlbumRepo.failAlbum = true;
      await tester.runAsync(() => s.albumController.loadAlbumForGame(gameA.id));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('album_error_banner')), findsOneWidget);
      expect(find.text('ゲームAの大切な記録'), findsOneWidget);

      // 3. 削除済み／未存在ゲームID で SC-07 を開くと安全案内のみで他ゲーム非表示
      s.faultAlbumRepo.failAlbum = false;
      final ghostGame = Game.create(id: 'ghost-deleted', title: '削除済みゲーム');
      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: AdventureAlbumScreen(
            game: ghostGame,
            controller: s.albumController,
            adventureRecordController: s.recordController,
          ),
        ),
      );
      await settleWithRealIo(tester);

      expect(
        find.byKey(const Key('album_game_not_found_state')),
        findsOneWidget,
      );
      expect(find.text('ゲームAの大切な記録'), findsNothing);
      expect(find.text('ゲームBの記録'), findsNothing);

      // 4. DB および管理コピー・元画像がすべて保持されていること
      final persistedA = await tester.runAsync(
        () => s.entryRepo.getEntriesByGameId(gameA.id),
      );
      final persistedB = await tester.runAsync(
        () => s.entryRepo.getEntriesByGameId(gameB.id),
      );
      expect(persistedA!.single.comment, 'ゲームAの大切な記録');
      expect(persistedB!.single.comment, 'ゲームBの記録');
      final managedPath = await tester.runAsync(
        () => s.storage.resolveManagedFilePath(
          persistedA.single.mediaAssets.single.originalPath,
        ),
      );
      expect(managedPath, isNotNull);
      expect(File(managedPath!).existsSync(), isTrue);
      expect(originalPhoto.existsSync(), isTrue);
    });

    testWidgets('AT-A03: 管理コピー画像欠損時の安全な代替表示（DB維持）とゲーム削除連動による他ゲーム完全保護を検証する', (
      tester,
    ) async {
      final photoA = File(p.join(devicePhotoDir.path, 'photo_a.png'));
      final photoB = File(p.join(devicePhotoDir.path, 'photo_b.png'));
      photoA.writeAsBytesSync(_pngBytesA);
      photoB.writeAsBytesSync(_pngBytesA);

      final s = await launchSession(tester);
      addTearDown(() => tester.runAsync(() => s.db.close()));

      final gameA = Game.create(id: 'game-a', title: '残るゲームA');
      final gameB = Game.create(id: 'game-b', title: '削除するゲームB');
      late String managedPathA;
      await tester.runAsync(() async {
        await s.gameRepo.saveGame(gameA);
        await s.gameRepo.saveGame(gameB);
        final assetA = await s.storage.importImage(
          mediaId: 'm-a-missing',
          entryId: 'e-a-1',
          sourcePath: photoA.path,
          sortOrder: 0,
        );
        final assetB = await s.storage.importImage(
          mediaId: 'm-b-del',
          entryId: 'e-b-1',
          sourcePath: photoB.path,
          sortOrder: 0,
        );
        await s.entryRepo.saveEntry(
          AdventureEntry.create(
            id: 'e-a-1',
            gameId: gameA.id,
            playedOn: DateTime(2026, 12, 10),
            comment: '画像欠損後も残る記録A',
            mediaAssets: [assetA],
          ),
        );
        await s.entryRepo.saveEntry(
          AdventureEntry.create(
            id: 'e-b-1',
            gameId: gameB.id,
            playedOn: DateTime(2026, 12, 11),
            comment: '削除対象記録B',
            mediaAssets: [assetB],
          ),
        );
        managedPathA = (await s.storage.resolveManagedFilePath(
          assetA.originalPath,
        ))!;
        // ゲームAの管理コピーファイルのみ意図的に削除
        File(managedPathA).deleteSync();
        await s.gameController.loadGames();
      });
      await tester.pumpAndSettle();

      // 1. SC-18 でクラッシュせず古書表紙プレースホルダー表示
      await tester.tap(find.byKey(const Key('shelf_album_list_button')));
      await settleWithRealIo(tester);

      expect(
        find.byKey(Key('album_summary_cover_placeholder_${gameA.id}')),
        findsOneWidget,
      );

      // 2. ゲームAの SC-07 で欠損代替枠と本文が表示され、DB レコードは削除されない
      await tester.tap(find.byKey(Key('album_summary_card_${gameA.id}')));
      await settleWithRealIo(tester);

      expect(
        find.byKey(const Key('album_entry_media_missing_m-a-missing')),
        findsOneWidget,
      );
      expect(find.text('画像を読み込めませんでした'), findsOneWidget);
      expect(find.text('画像欠損後も残る記録A'), findsOneWidget);

      final entriesABefore = await tester.runAsync(
        () => s.entryRepo.getEntriesByGameId(gameA.id),
      );
      expect(entriesABefore!.single.mediaAssets.length, 1);

      // 3. SC-05 からゲームBを削除 → SC-18 にゲームAのみ残り、ゲームAの記録と端末元画像が保護される
      await tester.tap(find.byKey(const Key('album_back_to_list_button')));
      await settleWithRealIo(tester);
      await tester.tap(find.byKey(const Key('album_list_back_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('削除するゲームB'));
      await settleWithRealIo(tester);

      final deleteBtn = find.byKey(const Key('game_detail_delete_button'));
      await tester.ensureVisible(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(deleteBtn);
      await settleWithRealIo(tester);

      await tester.tap(find.byKey(const Key('game_delete_confirm_button')));
      await settleWithRealIo(tester);

      await tester.tap(find.byKey(const Key('shelf_album_list_button')));
      await settleWithRealIo(tester);

      expect(find.text('残るゲームA'), findsOneWidget);
      expect(find.text('削除するゲームB'), findsNothing);
      expect(photoA.existsSync(), isTrue);
      expect(photoB.existsSync(), isTrue);
    });

    testWidgets(
      'AT-A04: FR-A02 複数日付・同日複数記録無欠落・時系列順切替・SC-07同日追加・FR-M04日付変更再グループ化・セッション内順保持・再起動既定順復元を検証する',
      (tester) async {
        final originalPhoto = File(p.join(devicePhotoDir.path, 'day22_a.png'));
        originalPhoto.writeAsBytesSync(_pngBytesA);

        final s1 = await launchSession(tester);

        final gameA = Game.create(
          id: 'game-a',
          title: '時系列冒険記',
          platform: 'Nintendo Switch',
        );
        final gameB = Game.create(id: 'game-b', title: '別タイトルB');

        await tester.runAsync(() async {
          await s1.gameRepo.saveGame(gameA);
          await s1.gameRepo.saveGame(gameB);
          final importedA = await s1.storage.importImage(
            mediaId: 'm-a-22',
            entryId: 'e-a-22-2',
            sourcePath: originalPhoto.path,
            sortOrder: 0,
          );
          await s1.entryRepo.saveEntry(
            AdventureEntry.create(
              id: 'e-a-20',
              gameId: gameA.id,
              playedOn: DateTime(2026, 11, 20),
              comment: '11月20日の探索',
              now: DateTime.utc(2026, 11, 20, 10, 0),
            ),
          );
          await s1.entryRepo.saveEntry(
            AdventureEntry.create(
              id: 'e-a-22-1',
              gameId: gameA.id,
              playedOn: DateTime(2026, 11, 22),
              comment: '11月22日 午前の記録',
              nextTimeMemo: '次は東の塔へ',
              now: DateTime.utc(2026, 11, 22, 9, 0),
            ),
          );
          await s1.entryRepo.saveEntry(
            AdventureEntry.create(
              id: 'e-a-22-2',
              gameId: gameA.id,
              playedOn: DateTime(2026, 11, 22),
              comment: '11月22日 夕方の写真記録',
              mediaAssets: [importedA],
              now: DateTime.utc(2026, 11, 22, 18, 0),
            ),
          );
          await s1.entryRepo.saveEntry(
            AdventureEntry.create(
              id: 'e-b-22',
              gameId: gameB.id,
              playedOn: DateTime(2026, 11, 22),
              comment: '別ゲームBの11月22日記録（混入禁止）',
              now: DateTime.utc(2026, 11, 22, 15, 0),
            ),
          );
          await s1.gameController.loadGames();
        });
        await tester.pumpAndSettle();

        // 1. SC-03 → SC-05（ゲームA）→ SC-07 を開き、既定「新しい順」で日付別・同日2件を確認
        await tester.tap(find.text('時系列冒険記'));
        await settleWithRealIo(tester);
        final detailAlbumBtn = find.byKey(
          const Key('game_detail_album_button'),
        );
        await tester.ensureVisible(detailAlbumBtn);
        await tester.pumpAndSettle();
        await tester.tap(detailAlbumBtn);
        await settleWithRealIo(tester);

        expect(find.text('SC-07'), findsOneWidget);
        expect(find.text('3件'), findsOneWidget);
        expect(find.text('2日'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('album_last_played_on')))
              .data,
          '2026/11/22',
        );
        expect(
          find.byKey(const Key('album_date_section_2026-11-22')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_date_section_count_2026-11-22')),
              )
              .data,
          'この日 2件',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-a-22-2')),
              )
              .data,
          '同日 1 / 2',
        );
        expect(find.text('別ゲームBの11月22日記録（混入禁止）'), findsNothing);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-a-22-1')),
          250,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-a-22-1')),
              )
              .data,
          '同日 2 / 2',
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_date_section_2026-11-20')),
          250,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_date_section_count_2026-11-20')),
              )
              .data,
          'この日 1件',
        );

        // 2. 「古い順」へ切替 → 2026/11/20 が先頭、最終記録日は 2026/11/22 のまま不変
        await tester.scrollUntilVisible(
          find.text('✦ MY ADVENTURE MEMORIES'),
          -400,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        final oldestBtn = find.byKey(const Key('album_order_oldest_button'));
        await tester.ensureVisible(oldestBtn);
        await tester.pumpAndSettle();
        await tester.tap(oldestBtn);
        await settleWithRealIo(tester);

        expect(
          s1.albumController.timelineOrderForGame(gameA.id),
          AlbumTimelineOrder.oldestFirst,
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_last_played_on')),
          -200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const Key('album_last_played_on')))
              .data,
          '2026/11/22',
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_date_section_2026-11-20')),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('album_date_section_2026-11-20')),
          findsOneWidget,
        );
        expect(
          s1.albumController
              .dateGroupsForGame(gameA.id)
              .map((g) => g.dateKey)
              .toList(),
          ['2026-11-20', '2026-11-22'],
        );

        // 3. oldestFirst のまま SC-07 の「冒険を記録する」から 2026/11/22 に3件目（日付のみ）を追加
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_add_record_button')),
          -200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        final addRecordBtn = find.byKey(const Key('album_add_record_button'));
        await tester.ensureVisible(addRecordBtn);
        await tester.pumpAndSettle();
        await tester.tap(addRecordBtn);
        await tester.pumpAndSettle();

        expect(find.text('SC-06'), findsOneWidget);
        await tester.tap(find.byKey(const Key('adventure_date_field')));
        await tester.pumpAndSettle();
        // DatePicker のテキスト入力モードで 2026/11/22 を指定
        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).last, '11/22/2026');
        await tester.pumpAndSettle();
        await tester.tap(find.text('決定'));
        await tester.pumpAndSettle();

        final saveEntryBtn = find.byKey(const Key('adventure_save_button'));
        await tester.ensureVisible(saveEntryBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveEntryBtn);
        await settleWithRealIo(
          tester,
          isBusy: () =>
              s1.recordController.isBusy ||
              s1.albumController.isLoadingAlbum(gameA.id),
        );

        // 選択中の「古い順」を維持したまま 2026/11/22 が 3件へ即時更新
        expect(find.text('SC-07'), findsOneWidget);
        expect(
          s1.albumController.timelineOrderForGame(gameA.id),
          AlbumTimelineOrder.oldestFirst,
        );
        await tester.scrollUntilVisible(
          find.text('✦ MY ADVENTURE MEMORIES'),
          -400,
          scrollable: find.byType(Scrollable).first,
        );
        await settleWithRealIo(tester);
        expect(find.text('4件'), findsOneWidget);
        expect(find.text('2日'), findsOneWidget);
        expect(
          s1.albumController
              .dateGroupsForGame(gameA.id)
              .firstWhere((g) => g.dateKey == '2026-11-22')
              .entryCount,
          3,
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_date_section_2026-11-22')),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await settleWithRealIo(tester);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_date_section_count_2026-11-22')),
              )
              .data,
          'この日 3件',
        );

        // 4. SC-05 へ戻り、2026/11/20 の記録を SC-06 編集モードで 2026/11/25 へ日付変更（FR-M04）
        await tester.tap(find.byKey(const Key('album_back_button')));
        await settleWithRealIo(tester);
        expect(find.text('SC-05'), findsOneWidget);

        final editOlderEntryBtn = find.byKey(
          const Key('adventure_entry_edit_e-a-20'),
        );
        await tester.scrollUntilVisible(
          editOlderEntryBtn,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(editOlderEntryBtn);
        await tester.pumpAndSettle();

        expect(find.text('SC-06'), findsOneWidget);
        await tester.tap(find.byKey(const Key('adventure_date_field')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('25'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('決定'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(saveEntryBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveEntryBtn);
        await settleWithRealIo(tester);

        // 同一セッション内で SC-07 を再び開く → oldestFirst 保持のまま 2026/11/20 消滅、2026/11/22 先頭→2026/11/25 後続、最終記録日 2026/11/25
        await tester.scrollUntilVisible(
          find.byKey(const Key('game_detail_album_button')),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game_detail_album_button')));
        await settleWithRealIo(tester);

        expect(find.text('SC-07'), findsOneWidget);
        expect(
          s1.albumController.timelineOrderForGame(gameA.id),
          AlbumTimelineOrder.oldestFirst,
        );
        expect(
          s1.albumController
              .dateGroupsForGame(gameA.id)
              .map((g) => g.dateKey)
              .toList(),
          ['2026-11-22', '2026-11-25'],
        );
        expect(
          find.byKey(const Key('album_date_section_2026-11-20')),
          findsNothing,
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('album_last_played_on')))
              .data,
          '2026/11/25',
        );
        expect(
          find.byKey(const Key('album_date_section_2026-11-22')),
          findsOneWidget,
        );

        // 「新しい順」へ切り替えると 2026/11/25 が先頭・2026/11/22 が後続へ即時入れ替わる
        await tester.tap(find.byKey(const Key('album_order_newest_button')));
        await settleWithRealIo(tester);
        expect(
          s1.albumController
              .dateGroupsForGame(gameA.id)
              .map((g) => g.dateKey)
              .toList(),
          ['2026-11-25', '2026-11-22'],
        );
        expect(
          find.byKey(const Key('album_date_section_2026-11-25')),
          findsOneWidget,
        );

        // 5. DBクローズ→新セッション再起動後は既定「新しい順」（2026/11/25→2026/11/22）で全件・管理コピー・元画像が復元
        await tester.runAsync(() => s1.db.close());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        final s2 = await launchSession(tester);
        await tester.tap(find.text('時系列冒険記'));
        await settleWithRealIo(tester);
        await tester.ensureVisible(
          find.byKey(const Key('game_detail_album_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game_detail_album_button')));
        await settleWithRealIo(tester);

        expect(
          s2.albumController.timelineOrderForGame(gameA.id),
          AlbumTimelineOrder.newestFirst,
        );
        expect(
          s2.albumController
              .dateGroupsForGame(gameA.id)
              .map((g) => g.dateKey)
              .toList(),
          ['2026-11-25', '2026-11-22'],
        );
        expect(find.text('4件'), findsOneWidget);
        expect(find.text('2日'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('album_last_played_on')))
              .data,
          '2026/11/25',
        );
        final persistedB = await tester.runAsync(
          () => s2.entryRepo.getEntriesByGameId(gameB.id),
        );
        expect(persistedB!.single.comment, '別ゲームBの11月22日記録（混入禁止）');
        // 再起動後も管理コピー画像の実体と SC-07 上の再表示、および端末元画像がすべて保持されていること（CR-TMGR-105-03）
        final persistedA = await tester.runAsync(
          () => s2.entryRepo.getEntriesByGameId(gameA.id),
        );
        final photoEntryA = persistedA!.firstWhere((e) => e.id == 'e-a-22-2');
        final managedPathAfterRestart = await tester.runAsync(
          () => s2.storage.resolveManagedFilePath(
            photoEntryA.mediaAssets.single.originalPath,
          ),
        );
        expect(managedPathAfterRestart, isNotNull);
        expect(File(managedPathAfterRestart!).existsSync(), isTrue);
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-a-22-2')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await settleWithRealIo(tester);
        expect(
          find.byKey(const Key('album_entry_media_image_m-a-22')),
          findsOneWidget,
        );
        expect(originalPhoto.existsSync(), isTrue);
        expect(originalPhoto.readAsBytesSync(), equals(_pngBytesA));
      },
    );

    testWidgets('AT-A05: FR-A02 読み込み障害・同日内欠損画像共存・既存データ保護を検証する', (tester) async {
      final photoOk = File(p.join(devicePhotoDir.path, 'ok_same.png'));
      final photoMissingSrc = File(
        p.join(devicePhotoDir.path, 'miss_same.png'),
      );
      photoOk.writeAsBytesSync(_pngBytesA);
      photoMissingSrc.writeAsBytesSync(_pngBytesA);

      final s = await launchSession(tester);
      final gameA = Game.create(id: 'game-a', title: '障害耐性タイムラインゲーム');

      await tester.runAsync(() async {
        await s.gameRepo.saveGame(gameA);
        final assetOk = await s.storage.importImage(
          mediaId: 'm-ok-same',
          entryId: 'e-ok-same',
          sourcePath: photoOk.path,
          sortOrder: 0,
        );
        final assetMissing = await s.storage.importImage(
          mediaId: 'm-miss-same',
          entryId: 'e-miss-same',
          sourcePath: photoMissingSrc.path,
          sortOrder: 0,
        );
        await s.entryRepo.saveEntry(
          AdventureEntry.create(
            id: 'e-ok-same',
            gameId: gameA.id,
            playedOn: DateTime(2026, 11, 22),
            comment: '同日正常画像の記録',
            mediaAssets: [assetOk],
            now: DateTime.utc(2026, 11, 22, 10, 0),
          ),
        );
        await s.entryRepo.saveEntry(
          AdventureEntry.create(
            id: 'e-miss-same',
            gameId: gameA.id,
            playedOn: DateTime(2026, 11, 22),
            comment: '同日欠損画像の記録',
            mediaAssets: [assetMissing],
            now: DateTime.utc(2026, 11, 22, 18, 0),
          ),
        );
        final missingManagedPath = (await s.storage.resolveManagedFilePath(
          assetMissing.originalPath,
        ))!;
        File(missingManagedPath).deleteSync();
        await s.gameController.loadGames();
      });
      await tester.pumpAndSettle();

      // 1. SC-07 初回読み込み障害 → 日付見出し・並び順切替なし → 再試行で同日2件復旧
      await tester.tap(find.text('障害耐性タイムラインゲーム'));
      await settleWithRealIo(tester);

      s.faultAlbumRepo.failAlbum = true;
      await tester.ensureVisible(
        find.byKey(const Key('game_detail_album_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('game_detail_album_button')));
      await settleWithRealIo(tester);

      expect(find.byKey(const Key('album_error_state')), findsOneWidget);
      expect(find.byKey(const Key('album_timeline_order_bar')), findsNothing);
      expect(
        find.byKey(const Key('album_date_section_2026-11-22')),
        findsNothing,
      );

      s.faultAlbumRepo.failAlbum = false;
      await tester.tap(find.byKey(const Key('album_retry_button')));
      await settleWithRealIo(tester);

      expect(
        find.byKey(const Key('album_date_section_2026-11-22')),
        findsOneWidget,
      );
      expect(find.text('この日 2件'), findsOneWidget);
      expect(
        find.byKey(const Key('album_entry_media_missing_m-miss-same')),
        findsOneWidget,
      );
      expect(find.text('同日欠損画像の記録'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('album_entry_card_e-ok-same')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await settleWithRealIo(tester);
      expect(
        find.byKey(const Key('album_entry_media_image_m-ok-same')),
        findsOneWidget,
      );
      expect(find.text('同日正常画像の記録'), findsOneWidget);

      // 2. 表示中の再読込障害でも既存日付グループ・並び順保持 → エラーバナーから再試行復旧
      await tester.scrollUntilVisible(
        find.byKey(const Key('album_game_info_bar')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final oldestBtn = find.byKey(const Key('album_order_oldest_button'));
      await tester.ensureVisible(oldestBtn);
      await tester.pumpAndSettle();
      await tester.tap(oldestBtn);
      await settleWithRealIo(tester);

      s.faultAlbumRepo.failAlbum = true;
      await tester.runAsync(() => s.albumController.loadAlbumForGame(gameA.id));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('album_error_banner')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('album_error_banner')), findsOneWidget);
      expect(
        s.albumController.timelineOrderForGame(gameA.id),
        AlbumTimelineOrder.oldestFirst,
      );
      expect(
        find.byKey(const Key('album_date_section_2026-11-22')),
        findsOneWidget,
      );

      s.faultAlbumRepo.failAlbum = false;
      final retryBtn = find.byKey(const Key('album_retry_button'));
      await tester.ensureVisible(retryBtn);
      await tester.pumpAndSettle();
      await tester.tap(retryBtn);
      await settleWithRealIo(tester);
      expect(find.byKey(const Key('album_error_banner')), findsNothing);

      // 3. DB の全レコード・正常画像管理コピー・端末元画像が一切失われていないこと
      final persisted = await tester.runAsync(
        () => s.entryRepo.getEntriesByGameId(gameA.id),
      );
      expect(persisted!.length, 2);
      final okEntry = persisted.firstWhere((e) => e.id == 'e-ok-same');
      final okManaged = await tester.runAsync(
        () => s.storage.resolveManagedFilePath(
          okEntry.mediaAssets.single.originalPath,
        ),
      );
      expect(okManaged, isNotNull);
      expect(File(okManaged!).existsSync(), isTrue);
      expect(photoOk.existsSync(), isTrue);
      expect(photoMissingSrc.existsSync(), isTrue);
    });
  });
}
