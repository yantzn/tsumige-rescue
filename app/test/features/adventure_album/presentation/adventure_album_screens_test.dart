import 'dart:async';
import 'dart:io';

import 'package:app/app/theme/antique_book_theme.dart';
import 'package:app/features/adventure_album/domain/adventure_album_repository.dart';
import 'package:app/features/adventure_album/domain/album_date_group.dart';
import 'package:app/features/adventure_album/domain/game_album_summary.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_controller.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_list_screen.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_screen.dart';
import 'package:app/features/adventure_album/presentation/album_media_thumbnail.dart';
import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/adventure_entry_repository.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:app/features/adventure_record/presentation/adventure_record_controller.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:app/features/game_library/domain/game_repository.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/features/game_library/presentation/game_detail_screen.dart';
import 'package:app/features/game_library/presentation/game_shelf_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const List<int> _pngBytes1 = [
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

class _MemoryStore
    implements
        GameRepository,
        AdventureEntryRepository,
        AdventureAlbumRepository {
  final Map<String, Game> games = {};
  final Map<String, AdventureEntry> entries = {};

  bool failOnGetSummaries = false;
  bool failOnGetAlbum = false;
  Completer<void>? summariesGate;
  Completer<void>? albumGate;

  @override
  Future<List<Game>> getGames() async {
    final list = games.values.toList()
      ..sort((a, b) {
        final cmp = b.createdAt.compareTo(a.createdAt);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
    return list;
  }

  @override
  Future<Game?> getGameById(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) throw ArgumentError('gameId is empty');
    if (albumGate != null) {
      await albumGate!.future;
    }
    if (failOnGetAlbum) {
      throw Exception('DB読み込みエラー');
    }
    return games[trimmed];
  }

  @override
  Future<void> saveGame(Game game) async {
    games[game.id] = game;
  }

  @override
  Future<void> updateGame(Game game) async {
    games[game.id] = game;
  }

  @override
  Future<void> deleteGame(String id) async {
    games.remove(id);
  }

  @override
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) async {
    final list = entries.values.where((e) => e.gameId == gameId).toList()
      ..sort((a, b) {
        final dateCmp = b.playedOn.compareTo(a.playedOn);
        if (dateCmp != 0) return dateCmp;
        final createdCmp = b.createdAt.compareTo(a.createdAt);
        if (createdCmp != 0) return createdCmp;
        return a.id.compareTo(b.id);
      });
    return list;
  }

  @override
  Future<List<AdventureEntry>> getAlbumEntriesByGameId(String gameId) async {
    final trimmed = gameId.trim();
    if (trimmed.isEmpty) throw ArgumentError('gameId is empty');
    if (failOnGetAlbum) {
      throw Exception('DB読み込みエラー');
    }
    return getEntriesByGameId(trimmed);
  }

  @override
  Future<List<GameAlbumSummary>> getGameAlbumSummaries() async {
    if (summariesGate != null) {
      await summariesGate!.future;
    }
    if (failOnGetSummaries) {
      throw Exception('一覧読み込みエラー');
    }
    final allGames = await getGames();
    final result = <GameAlbumSummary>[];
    for (final g in allGames) {
      final gameEntries = await getEntriesByGameId(g.id);
      MediaAsset? cover;
      for (final e in gameEntries) {
        if (e.mediaAssets.isNotEmpty) {
          cover = e.mediaAssets.first;
          break;
        }
      }
      result.add(
        GameAlbumSummary(
          game: g,
          entryCount: gameEntries.length,
          latestPlayedOn: gameEntries.isEmpty
              ? null
              : gameEntries.first.playedOn,
          coverMediaAsset: cover,
        ),
      );
    }
    return result;
  }

  @override
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId) async {
    final list = await getEntriesByGameId(gameId);
    for (final e in list) {
      if (e.hasNextTimeMemo) return e;
    }
    return null;
  }

  @override
  Future<void> saveEntry(AdventureEntry entry) async {
    if (!games.containsKey(entry.gameId)) {
      throw StateError('Game not found');
    }
    entries[entry.id] = entry;
  }

  @override
  Future<void> updateEntry(AdventureEntry entry) async {
    entries[entry.id] = entry;
  }

  @override
  Future<void> updateEntryDate({
    required String entryId,
    required DateTime playedOn,
    required DateTime updatedAt,
  }) async {
    final current = entries[entryId];
    if (current == null) throw StateError('not found');
    entries[entryId] = current.updatePlayedOn(playedOn, now: updatedAt);
  }

  @override
  Future<void> deleteEntry({
    required String gameId,
    required String entryId,
  }) async {
    entries.remove(entryId);
  }

  @override
  Future<int> countEntriesByGameId(String gameId) async =>
      entries.values.where((e) => e.gameId == gameId).length;

  @override
  Future<void> deleteEntriesByGameId(String gameId) async {
    entries.removeWhere((_, e) => e.gameId == gameId);
  }
}

void main() {
  group('Adventure Album UI Widget Tests (FR-A01)', () {
    late Directory tempDir;
    late LocalMediaStorageService mediaStorage;
    late _MemoryStore store;
    late GameController gameController;
    late AdventureRecordController recordController;
    late AdventureAlbumController albumController;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tmgr103_widget_');
      mediaStorage = LocalMediaStorageService(
        rootDirectoryProvider: () async => tempDir,
      );
      store = _MemoryStore();
      gameController = GameController(repository: store);
      recordController = AdventureRecordController(
        repository: store,
        mediaStorageService: mediaStorage,
      );
      albumController = AdventureAlbumController(
        repository: store,
        mediaStorageService: mediaStorage,
      );
    });

    Future<void> pumpWithRealIo(WidgetTester tester) async {
      await tester.pump();
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (i >= 6 &&
            find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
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

    testWidgets(
      'WT-A01: SC-07 記録0件空状態・古書調UI・タップ領域・起点別「一覧へ戻る」・SC-06 直接遷移と即時反映',
      (tester) async {
        final gameA = Game.create(
          id: 'game-a',
          title: '遺跡のエコーズ',
          platform: 'Nintendo Switch',
          playStatus: PlayStatus.playing,
        );
        await store.saveGame(gameA);

        // 1. SC-05 起点（openedFromAlbumList: false）では「一覧へ戻る」が非表示
        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumScreen(
              game: gameA,
              controller: albumController,
              adventureRecordController: recordController,
              openedFromAlbumList: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('冒険アルバム'), findsWidgets);
        expect(find.text('SC-07'), findsOneWidget);
        expect(find.byKey(const Key('album_game_title')), findsOneWidget);
        expect(find.text('0件'), findsOneWidget);
        expect(find.text('未記録'), findsOneWidget);
        expect(find.byKey(const Key('album_empty_state')), findsOneWidget);
        expect(find.text('まだ冒険の記録がありません'), findsOneWidget);
        expect(
          find.byKey(const Key('album_back_to_list_button')),
          findsNothing,
        );

        // 承認外モック要素（絞り込みチップ）が表示されないこと
        expect(find.text('お気に入り'), findsNothing);
        expect(find.text('自分の記録'), findsNothing);

        // タップ領域 48dp 以上
        final backBtn = find.byKey(const Key('album_back_button'));
        final addBtn = find.byKey(const Key('album_empty_add_record_button'));
        expect(tester.getSize(backBtn).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(backBtn).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(addBtn).height, greaterThanOrEqualTo(48));

        // 2. 「冒険を記録する」から SC-06 へ遷移して保存 → SC-07 へ戻り空状態が解消する
        await tester.ensureVisible(addBtn);
        await tester.pumpAndSettle();
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        expect(find.text('SC-06'), findsOneWidget);
        expect(find.text('遺跡のエコーズ'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '初めてのページを記録！',
        );
        final saveBtn = find.byKey(const Key('adventure_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.text('SC-07'), findsOneWidget);
        expect(find.byKey(const Key('album_empty_state')), findsNothing);
        expect(find.byKey(const Key('album_entries_list')), findsOneWidget);
        expect(find.text('初めてのページを記録！'), findsOneWidget);
        expect(find.text('1件'), findsOneWidget);

        // 3. SC-18 起点（openedFromAlbumList: true）では「一覧へ戻る」が表示されタップで前画面へ戻る
        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const Key('open_from_list'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AdventureAlbumScreen(
                            game: gameA,
                            controller: albumController,
                            adventureRecordController: recordController,
                            openedFromAlbumList: true,
                          ),
                        ),
                      );
                    },
                    child: const Text('開く'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_from_list')));
        await tester.pumpAndSettle();

        final backToListBtn = find.byKey(
          const Key('album_back_to_list_button'),
        );
        expect(backToListBtn, findsOneWidget);
        expect(tester.getSize(backToListBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(backToListBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('open_from_list')), findsOneWidget);
      },
    );

    testWidgets(
      'WT-A02: SC-07 記録あり表示・複数写真・破損画像フォールバック・別ゲーム非混入・改行感想・次回メモ・日付のみ・文字拡大耐性',
      (tester) async {
        final srcFile = File(p.join(tempDir.path, 'src.png'));
        srcFile.writeAsBytesSync(_pngBytes1);
        final validMedia = await tester.runAsync(
          () => mediaStorage.importImage(
            mediaId: 'valid-img',
            entryId: 'e-a-1',
            sourcePath: srcFile.path,
            sortOrder: 0,
          ),
        );
        final validMediaMulti1 = await tester.runAsync(
          () => mediaStorage.importImage(
            mediaId: 'multi-img-1',
            entryId: 'e-a-multi',
            sourcePath: srcFile.path,
            sortOrder: 0,
          ),
        );
        // 管理領域内に破損バイト列のファイルを配置して Image.file の errorBuilder 経路を検証（SR-TMGR-103-02）
        final corruptFile = File(
          p.join(tempDir.path, 'media', 'original', 'corrupt-img.png'),
        );
        corruptFile.parent.createSync(recursive: true);
        corruptFile.writeAsBytesSync(const [0xDE, 0xAD, 0xBE, 0xEF, 0x00]);
        final corruptMedia = MediaAsset.create(
          id: 'corrupt-img',
          entryId: 'e-a-multi',
          originalPath: 'media/original/corrupt-img.png',
          mimeType: 'image/png',
          fileSizeBytes: 5,
          sortOrder: 1,
        );
        final missingMedia = MediaAsset.create(
          id: 'missing-img',
          entryId: 'e-a-2',
          originalPath: 'media/original/does_not_exist.png',
          mimeType: 'image/png',
          fileSizeBytes: 100,
          sortOrder: 0,
        );

        final gameA = Game.create(id: 'game-a', title: '対象ゲームA');
        final gameB = Game.create(id: 'game-b', title: '別ゲームB');
        await store.saveGame(gameA);
        await store.saveGame(gameB);

        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-a-multi',
            gameId: gameA.id,
            playedOn: DateTime(2026, 12, 16),
            comment: '複数写真と破損画像混在の記録',
            mediaAssets: [validMediaMulti1!, corruptMedia],
            now: DateTime(2026, 12, 16, 10, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-a-1',
            gameId: gameA.id,
            playedOn: DateTime(2026, 12, 15),
            comment: '1行目の感想\n\n3行目の感想',
            nextTimeMemo: '次は東の塔へ行く',
            mediaAssets: [validMedia!],
            now: DateTime(2026, 12, 15, 10, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-a-2',
            gameId: gameA.id,
            playedOn: DateTime(2026, 12, 14),
            comment: '画像欠損でも本文は読める',
            mediaAssets: [missingMedia],
            now: DateTime(2026, 12, 14, 10, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-a-3',
            gameId: gameA.id,
            playedOn: DateTime(2026, 12, 13),
            now: DateTime(2026, 12, 13, 10, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-b-1',
            gameId: gameB.id,
            playedOn: DateTime(2026, 12, 17),
            comment: '混入してはいけない別ゲームBの記録',
            now: DateTime(2026, 12, 17, 10, 0),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumScreen(
              game: gameA,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await pumpWithRealIo(tester);

        expect(find.text('4件'), findsOneWidget);
        expect(find.text('2026/12/16'), findsWidgets);
        expect(find.text('1 / 4'), findsOneWidget);

        // 複数写真ギャラリー・枚数表記・正常画像＋破損バイト列 errorBuilder フォールバック（CR-TMGR-103-01, SR-TMGR-103-02）
        expect(
          find.byKey(const Key('album_entry_media_count_e-a-multi')),
          findsOneWidget,
        );
        expect(find.text('写真 2枚'), findsOneWidget);
        expect(
          find.byKey(const Key('album_entry_media_gallery_e-a-multi')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('album_entry_media_image_multi-img-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('album_entry_media_missing_corrupt-img')),
          findsOneWidget,
        );
        expect(find.text('複数写真と破損画像混在の記録'), findsOneWidget);

        final scrollable = find.byType(Scrollable).first;

        // 正常単一画像・改行保持感想・次回メモ
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-a-1')),
          250,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(find.text('2 / 4'), findsOneWidget);
        expect(
          find.byKey(const Key('album_entry_media_image_valid-img')),
          findsOneWidget,
        );
        expect(find.text('1行目の感想\n\n3行目の感想'), findsOneWidget);
        expect(find.text('次回プレイメモ（非公開）'), findsOneWidget);
        expect(find.text('次は東の塔へ行く'), findsOneWidget);

        // 欠損画像でもクラッシュせず代替表示と本文表示を維持
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-a-2')),
          250,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(find.text('3 / 4'), findsOneWidget);
        expect(
          find.byKey(const Key('album_entry_media_missing_missing-img')),
          findsOneWidget,
        );
        expect(find.text('画像を読み込めませんでした'), findsWidgets);
        expect(find.text('画像欠損でも本文は読める'), findsOneWidget);

        // 日付のみ記録
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-a-3')),
          250,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('4 / 4'), findsOneWidget);
        expect(
          find.byKey(const Key('album_entry_date_only_e-a-3')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('album_entry_next_memo_section_e-a-3')),
          findsNothing,
        );

        // 別ゲームBの記録は一切混入せず、破損画像レコードもDBから消されない
        expect(find.text('混入してはいけない別ゲームBの記録'), findsNothing);
        expect(store.entries['e-a-multi']?.mediaAssets.length, 2);

        // 実幅 360dp の狭幅画面＋文字拡大 1.6x でも複数写真付きカードがオーバーフローしない（CR-TMGR-103-03）
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('narrow_text_scale_app'),
            theme: AntiqueBookTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            ),
            home: AdventureAlbumScreen(
              game: gameA,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await pumpWithRealIo(tester);

        final narrowScrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-a-multi')),
          200,
          scrollable: narrowScrollable,
        );
        await pumpWithRealIo(tester);

        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(AdventureAlbumScreen)).width,
          lessThanOrEqualTo(360),
        );
        expect(
          tester
              .getSize(find.byKey(const Key('album_entry_card_e-a-multi')))
              .width,
          lessThanOrEqualTo(360),
        );
        expect(find.text('写真 2枚'), findsOneWidget);
        expect(find.text('1 / 4'), findsOneWidget);
      },
    );

    testWidgets(
      'WT-A03: SC-07 読み込みエラー時の0件誤表示防止・遅延再試行中の空状態誤遷移防止・キャッシュ保持バナー・削除済みゲーム安全案内',
      (tester) async {
        final gameA = Game.create(id: 'game-a', title: 'エラー検証ゲーム');
        await store.saveGame(gameA);
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-1',
            gameId: gameA.id,
            playedOn: DateTime(2026, 12, 10),
            comment: '復旧後に表示される記録',
          ),
        );

        // 1. 初回読み込み失敗（キャッシュ空）: エラー表示のみ、0件・未記録・空状態・記録追加ボタンなし
        store.failOnGetAlbum = true;
        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumScreen(
              game: gameA,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('album_error_state')), findsOneWidget);
        expect(find.byKey(const Key('album_retry_button')), findsOneWidget);
        expect(find.byKey(const Key('album_empty_state')), findsNothing);
        expect(find.byKey(const Key('album_game_info_bar')), findsNothing);
        expect(find.byKey(const Key('album_entry_count')), findsNothing);
        expect(find.byKey(const Key('album_last_played_on')), findsNothing);

        // 2. 遅延再試行中: 空状態へ落ちずローディングを維持し、完了後に復旧
        store.failOnGetAlbum = false;
        store.albumGate = Completer<void>();
        await tester.tap(find.byKey(const Key('album_retry_button')));
        await tester.pump();

        expect(
          find.byKey(const Key('album_loading_indicator')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('album_empty_state')), findsNothing);
        expect(find.byKey(const Key('album_game_info_bar')), findsNothing);

        store.albumGate!.complete();
        store.albumGate = null;
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('album_error_state')), findsNothing);
        expect(find.text('復旧後に表示される記録'), findsOneWidget);
        expect(find.text('1件'), findsOneWidget);

        // 3. 既存キャッシュありで再読込失敗: 一覧・情報バーを保持したまま上部にエラーバナー表示
        store.failOnGetAlbum = true;
        await albumController.loadAlbumForGame(gameA.id);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('album_error_banner')), findsOneWidget);
        expect(find.byKey(const Key('album_retry_button')), findsOneWidget);
        expect(find.text('復旧後に表示される記録'), findsOneWidget);
        expect(find.byKey(const Key('album_game_info_bar')), findsOneWidget);

        // 4. 対象ゲーム削除済み／未存在: 安全案内のみ（情報バー・別ゲーム・記録追加なし）
        store.failOnGetAlbum = false;
        await store.deleteGame(gameA.id);
        await albumController.loadAlbumForGame(gameA.id);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('album_game_not_found_state')),
          findsOneWidget,
        );
        expect(find.text('このゲームは見つかりませんでした'), findsOneWidget);
        expect(
          find.byKey(const Key('album_not_found_back_button')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('album_game_info_bar')), findsNothing);
        expect(find.byKey(const Key('album_add_record_button')), findsNothing);
      },
    );

    testWidgets(
      'WT-A04: SC-18 登録0件からのSC-04直接復帰同期・複数ゲーム集計・代表写真更新・0件ゲームの空SC-07遷移と一覧復帰',
      (tester) async {
        // 1. 登録0件空状態 → SC-04（popOnCreate: true）で登録 → SC-18 へ直接復帰して即時反映
        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumListScreen(
              controller: albumController,
              gameController: gameController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('SC-18'), findsOneWidget);
        expect(find.byKey(const Key('album_list_empty_state')), findsOneWidget);
        final registerBtn = find.byKey(
          const Key('album_list_register_game_button'),
        );
        expect(registerBtn, findsOneWidget);
        expect(tester.getSize(registerBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(registerBtn);
        await tester.pumpAndSettle();
        expect(find.text('SC-04'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('game_title_input')),
          '潮の町と塔の物語',
        );
        final saveGameBtn = find.byKey(const Key('game_form_save_button'));
        await tester.ensureVisible(saveGameBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveGameBtn);
        await tester.pumpAndSettle();

        // SC-18 へ直接復帰し、登録したゲームが 0件・まだ記録なし・プレースホルダーで表示されること
        expect(find.text('SC-18'), findsOneWidget);
        expect(find.text('潮の町と塔の物語'), findsOneWidget);
        expect(find.text('記録：0件'), findsOneWidget);
        expect(find.text('最終：まだ記録なし'), findsOneWidget);

        final createdGameId = store.games.keys.single;
        expect(
          find.byKey(Key('album_summary_cover_placeholder_$createdGameId')),
          findsOneWidget,
        );

        // 2. 記録0件カードをタップ → 空の SC-07 へ遷移 → 「一覧へ戻る」で SC-18 へ復帰
        await tester.tap(find.byKey(Key('album_summary_card_$createdGameId')));
        await tester.pumpAndSettle();
        expect(find.text('SC-07'), findsOneWidget);
        expect(find.byKey(const Key('album_empty_state')), findsOneWidget);
        expect(
          find.byKey(const Key('album_back_to_list_button')),
          findsOneWidget,
        );

        // SC-07 から写真付き記録を追加して一覧へ戻ると代表写真が更新される（AlbumMediaThumbnail 追従）
        final srcFile1 = File(p.join(tempDir.path, 'cover1.png'));
        srcFile1.writeAsBytesSync(_pngBytes1);
        final imported1 = await tester.runAsync(
          () => mediaStorage.importImage(
            mediaId: 'cover-img-1',
            entryId: 'e-cover-1',
            sourcePath: srcFile1.path,
            sortOrder: 0,
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-cover-1',
            gameId: createdGameId,
            playedOn: DateTime(2026, 12, 18),
            comment: '代表写真あり',
            mediaAssets: [imported1!],
          ),
        );

        await tester.tap(find.byKey(const Key('album_back_to_list_button')));
        await pumpWithRealIo(tester);

        expect(find.text('SC-18'), findsOneWidget);
        expect(find.text('記録：1件'), findsOneWidget);
        expect(find.text('最終：2026/12/18'), findsOneWidget);
        expect(
          find.byKey(Key('album_summary_cover_image_$createdGameId')),
          findsOneWidget,
        );

        // 別写真へ差し替わった場合も didUpdateWidget で最新代表写真へ追従
        final srcFile2 = File(p.join(tempDir.path, 'cover2.png'));
        srcFile2.writeAsBytesSync(_pngBytes1);
        final imported2 = await tester.runAsync(
          () => mediaStorage.importImage(
            mediaId: 'cover-img-2',
            entryId: 'e-cover-2',
            sourcePath: srcFile2.path,
            sortOrder: 0,
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-cover-2',
            gameId: createdGameId,
            playedOn: DateTime(2026, 12, 19),
            mediaAssets: [imported2!],
          ),
        );
        await albumController.loadAlbumSummaries();
        await pumpWithRealIo(tester);

        expect(find.text('記録：2件'), findsOneWidget);
        expect(find.text('最終：2026/12/19'), findsOneWidget);
        expect(
          find.byKey(Key('album_summary_cover_image_$createdGameId')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'WT-A05: SC-18 読み込みエラー・遅延再試行中の空状態誤遷移防止・キャッシュ保持バナー・欠損/破損代表写真の古書表紙代替',
      (tester) async {
        final gameA = Game.create(id: 'game-a', title: '表紙欠損ゲーム');
        final gameCorrupt = Game.create(
          id: 'game-corrupt',
          title: '表紙破損ゲーム',
          createdAt: DateTime(2026, 12, 11, 10, 0),
        );
        await store.saveGame(gameA);
        await store.saveGame(gameCorrupt);
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-missing',
            gameId: gameA.id,
            playedOn: DateTime(2026, 12, 12),
            mediaAssets: [
              MediaAsset.create(
                id: 'missing-cover',
                entryId: 'e-missing',
                originalPath: 'media/original/missing_cover.png',
                mimeType: 'image/png',
                fileSizeBytes: 100,
                sortOrder: 0,
              ),
            ],
          ),
        );
        // 実在ファイルに破損バイト列を配置し SC-18 でも Image.file の errorBuilder 経路を検証（SR-TMGR-103-02）
        final corruptCoverFile = File(
          p.join(tempDir.path, 'media', 'original', 'corrupt_cover.png'),
        );
        corruptCoverFile.parent.createSync(recursive: true);
        corruptCoverFile.writeAsBytesSync(const [0xDE, 0xAD, 0xBE, 0xEF, 0x01]);
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-corrupt',
            gameId: gameCorrupt.id,
            playedOn: DateTime(2026, 12, 11),
            mediaAssets: [
              MediaAsset.create(
                id: 'corrupt-cover',
                entryId: 'e-corrupt',
                originalPath: 'media/original/corrupt_cover.png',
                mimeType: 'image/png',
                fileSizeBytes: 5,
                sortOrder: 0,
              ),
            ],
          ),
        );

        // 1. 初回読み込み失敗
        store.failOnGetSummaries = true;
        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumListScreen(
              controller: albumController,
              gameController: gameController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('album_list_error_state')), findsOneWidget);
        expect(find.byKey(const Key('album_list_empty_state')), findsNothing);

        // 2. 遅延再試行中: 空状態へ落ちずローディング維持 → 完了後、欠損・破損代表写真とも古書表紙代替
        store.failOnGetSummaries = false;
        store.summariesGate = Completer<void>();
        await tester.tap(find.byKey(const Key('album_list_retry_button')));
        await tester.pump();

        expect(
          find.byKey(const Key('album_list_loading_indicator')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('album_list_empty_state')), findsNothing);

        store.summariesGate!.complete();
        store.summariesGate = null;
        await pumpWithRealIo(tester);

        expect(find.text('表紙欠損ゲーム'), findsOneWidget);
        expect(
          find.byKey(const Key('album_summary_cover_placeholder_game-a')),
          findsOneWidget,
        );
        expect(find.text('表紙破損ゲーム'), findsOneWidget);
        expect(
          find.byKey(const Key('album_summary_cover_placeholder_game-corrupt')),
          findsOneWidget,
        );
        expect(store.entries['e-corrupt']?.mediaAssets.length, 1);

        // 3. キャッシュ保持中の再読込失敗: 一覧を消去せず上部にエラーバナー表示
        store.failOnGetSummaries = true;
        await albumController.loadAlbumSummaries();
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('album_list_error_banner')),
          findsOneWidget,
        );
        expect(find.text('表紙欠損ゲーム'), findsOneWidget);
      },
    );

    testWidgets(
      'WT-A06: SC-03「アルバム一覧」・SC-04新規登録後SC-05引き継ぎ・SC-05「アルバムを見る」導線と後方互換',
      (tester) async {
        // 1. adventureAlbumController == null の場合は両ボタン非表示（後方互換）
        final existingGame = Game.create(id: 'compat-1', title: '互換確認ゲーム');
        await store.saveGame(existingGame);
        await gameController.loadGames();

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameShelfScreen(controller: gameController),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('shelf_album_list_button')), findsNothing);

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameDetailScreen(
              game: existingGame,
              controller: gameController,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('game_detail_album_button')), findsNothing);

        // 2. adventureAlbumController 注入時: SC-03 ヘッダーから SC-18 へ遷移できる
        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: GameShelfScreen(
              controller: gameController,
              adventureRecordController: recordController,
              adventureAlbumController: albumController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final shelfAlbumBtn = find.byKey(const Key('shelf_album_list_button'));
        expect(shelfAlbumBtn, findsOneWidget);
        expect(tester.getSize(shelfAlbumBtn).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(shelfAlbumBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(shelfAlbumBtn);
        await tester.pumpAndSettle();
        expect(find.text('SC-18'), findsOneWidget);

        await tester.tap(find.byKey(const Key('album_list_back_button')));
        await tester.pumpAndSettle();
        expect(find.text('SC-03'), findsOneWidget);

        // 3. SC-03 FAB → SC-04 新規登録 → 自動遷移した SC-05 に「アルバムを見る」が引き継がれ SC-07 を開ける
        await tester.tap(find.byKey(const Key('add_game_fab')));
        await tester.pumpAndSettle();
        expect(find.text('SC-04'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('game_title_input')),
          '新規登録直後のゲーム',
        );
        final saveGameBtn = find.byKey(const Key('game_form_save_button'));
        await tester.ensureVisible(saveGameBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveGameBtn);
        await tester.pumpAndSettle();

        expect(find.text('SC-05'), findsOneWidget);
        final detailAlbumBtn = find.byKey(
          const Key('game_detail_album_button'),
        );
        expect(detailAlbumBtn, findsOneWidget);
        expect(tester.getSize(detailAlbumBtn).height, greaterThanOrEqualTo(48));

        await tester.ensureVisible(detailAlbumBtn);
        await tester.pumpAndSettle();
        await tester.tap(detailAlbumBtn);
        await tester.pumpAndSettle();

        expect(find.text('SC-07'), findsOneWidget);
        expect(find.byKey(const Key('album_empty_state')), findsOneWidget);
        expect(
          find.byKey(const Key('album_back_to_list_button')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'WT-A07: SC-07 大量写真付き記録（50件）で SliverList.builder により遅延描画されること（SR-TMGR-103-01）',
      (tester) async {
        final srcFile = File(p.join(tempDir.path, 'lazy_src.png'));
        srcFile.writeAsBytesSync(_pngBytes1);
        final sharedAsset = await tester.runAsync(
          () => mediaStorage.importImage(
            mediaId: 'lazy-img-shared',
            entryId: 'e-lazy-0',
            sourcePath: srcFile.path,
            sortOrder: 0,
          ),
        );

        final gameLazy = Game.create(id: 'game-lazy', title: '大量記録ゲーム');
        await store.saveGame(gameLazy);

        for (var i = 0; i < 50; i++) {
          final id = 'e-lazy-${i.toString().padLeft(2, '0')}';
          await store.saveEntry(
            AdventureEntry.create(
              id: id,
              gameId: gameLazy.id,
              playedOn: DateTime(2026, 12, 1).add(Duration(days: i)),
              comment: '遅延描画ページ #$i',
              mediaAssets: [
                MediaAsset.create(
                  id: 'm-lazy-$i',
                  entryId: id,
                  originalPath: sharedAsset!.originalPath,
                  mimeType: 'image/png',
                  fileSizeBytes: sharedAsset.fileSizeBytes,
                  sortOrder: 0,
                ),
              ],
              now: DateTime(2026, 12, 1, 10, 0).add(Duration(minutes: i)),
            ),
          );
        }

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumScreen(
              game: gameLazy,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await pumpWithRealIo(tester);

        expect(find.text('50件'), findsOneWidget);
        // 全50件同時マウントされずビューポート近傍のみ生成されること
        final initialThumbCount = find
            .byType(AlbumMediaThumbnail)
            .evaluate()
            .length;
        expect(initialThumbCount, greaterThan(0));
        expect(initialThumbCount, lessThan(15));
        expect(
          find.byKey(const Key('album_entry_card_e-lazy-00')),
          findsNothing,
        );

        // 下端カード（最古: e-lazy-00 / 50 / 50）までスクロールすると遅延生成されて描画されること
        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-lazy-00')),
          600,
          maxScrolls: 60,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);

        expect(
          find.byKey(const Key('album_entry_card_e-lazy-00')),
          findsOneWidget,
        );
        expect(find.text('50 / 50'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('WT-A08: FR-A02 日付見出し・同日複数記録無欠落表示・時系列順切替・最終記録日不変・SC-07 同日記録追加即時反映', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final targetDay = DateTime(2026, 11, 22);
        final olderDay = DateTime(2026, 11, 20);
        const targetKey = '2026-11-22';
        const olderKey = '2026-11-20';

        final srcFile = File(p.join(tempDir.path, 'same_day.png'));
        srcFile.writeAsBytesSync(_pngBytes1);
        final mediaToday = await tester.runAsync(
          () => mediaStorage.importImage(
            mediaId: 'same-day-img-1',
            entryId: 'e-t-3',
            sourcePath: srcFile.path,
            sortOrder: 0,
          ),
        );

        final gameA = Game.create(id: 'game-a', title: '時系列検証ゲームA');
        final gameB = Game.create(id: 'game-b', title: '別ゲームB');
        await store.saveGame(gameA);
        await store.saveGame(gameB);

        // 2026/11/22 に3件（写真＋感想、感想＋次回メモ、日付のみ）＋2026/11/20 に1件＋別ゲームBに同日1件
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-older',
            gameId: gameA.id,
            playedOn: olderDay,
            comment: '2日前の冒険記録',
            now: DateTime.utc(2026, 11, 20, 10, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-t-1',
            gameId: gameA.id,
            playedOn: targetDay,
            // 日付のみ記録（最古作成）
            now: DateTime.utc(2026, 11, 22, 9, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-t-2',
            gameId: gameA.id,
            playedOn: targetDay,
            comment: '同日2件目の感想',
            nextTimeMemo: '同日2件目の次回メモ',
            now: DateTime.utc(2026, 11, 22, 13, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-t-3',
            gameId: gameA.id,
            playedOn: targetDay,
            comment: '同日3件目の写真付き記録',
            mediaAssets: [mediaToday!],
            now: DateTime.utc(2026, 11, 22, 18, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-b-same',
            gameId: gameB.id,
            playedOn: targetDay,
            comment: '別ゲームBの同日記録（非混入）',
            now: DateTime.utc(2026, 11, 22, 20, 0),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumScreen(
              game: gameA,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await pumpWithRealIo(tester);

        // 1. 初期表示（新しい順）: 4件・2日・最終記録日 = 2026/11/22・日付グループ降順
        expect(find.text('4件'), findsOneWidget);
        expect(find.text('2日'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('album_last_played_on')))
              .data,
          '2026/11/22',
        );
        expect(
          find.byKey(const Key('album_timeline_order_bar')),
          findsOneWidget,
        );
        expect(
          albumController
              .dateGroupsForGame(gameA.id)
              .map((g) => g.dateKey)
              .toList(),
          [targetKey, olderKey],
        );

        // 並び順切替ボタンのタップ領域（48dp以上）と Semantics（button + selected 統合）を検証（CR-TMGR-105-01）
        final newestBtn = find.byKey(const Key('album_order_newest_button'));
        final oldestBtn = find.byKey(const Key('album_order_oldest_button'));
        expect(tester.getSize(newestBtn).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(newestBtn).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(oldestBtn).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(oldestBtn).height, greaterThanOrEqualTo(48));
        expect(
          tester.getSemantics(newestBtn),
          matchesSemantics(
            label: '新しい順',
            isButton: true,
            hasSelectedState: true,
            isSelected: true,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
            hasFocusAction: true,
            hasTapAction: true,
          ),
        );
        expect(
          tester.getSemantics(oldestBtn),
          matchesSemantics(
            label: '古い順',
            isButton: true,
            hasSelectedState: true,
            isSelected: false,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
            hasFocusAction: true,
            hasTapAction: true,
          ),
        );

        // 2026/11/22 見出しが先頭、同日3件すべて欠落なく降順表示（1/4〜3/4）、別ゲームBは非混入
        expect(
          find.byKey(const Key('album_date_section_$targetKey')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_date_section_count_$targetKey')),
              )
              .data,
          'この日 3件',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-t-3')),
              )
              .data,
          '同日 1 / 3',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_page_number_e-t-3')),
              )
              .data,
          '1 / 4',
        );

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-t-2')),
          250,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-t-2')),
              )
              .data,
          '同日 2 / 3',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_page_number_e-t-2')),
              )
              .data,
          '2 / 4',
        );

        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-t-1')),
          250,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-t-1')),
              )
              .data,
          '同日 3 / 3',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_page_number_e-t-1')),
              )
              .data,
          '3 / 4',
        );
        expect(
          find.byKey(const Key('album_entry_date_only_e-t-1')),
          findsOneWidget,
        );

        // 2026/11/20 見出し（単一記録日のため同日バッジなし、全体 4 / 4）
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-older')),
          250,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(
          find.byKey(const Key('album_date_section_$olderKey')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_date_section_count_$olderKey')),
              )
              .data,
          'この日 1件',
        );
        expect(
          find.byKey(const Key('album_entry_same_day_order_e-older')),
          findsNothing,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_page_number_e-older')),
              )
              .data,
          '4 / 4',
        );
        expect(find.text('別ゲームBの同日記録（非混入）'), findsNothing);

        // 最上部へ戻して「古い順」へ切替
        await tester.scrollUntilVisible(
          find.text('✦ MY ADVENTURE MEMORIES'),
          -400,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        await tester.ensureVisible(oldestBtn);
        await pumpWithRealIo(tester);
        await tester.tap(oldestBtn);
        await pumpWithRealIo(tester);

        // 2. 古い順: Semantics 反転・2026/11/20 見出し先頭（1 / 4）・最終記録日 2026/11/22 不変
        expect(
          tester.getSemantics(newestBtn),
          matchesSemantics(
            label: '新しい順',
            isButton: true,
            hasSelectedState: true,
            isSelected: false,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
            hasFocusAction: true,
            hasTapAction: true,
          ),
        );
        expect(
          tester.getSemantics(oldestBtn),
          matchesSemantics(
            label: '古い順',
            isButton: true,
            hasSelectedState: true,
            isSelected: true,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
            hasFocusAction: true,
            hasTapAction: true,
          ),
        );
        expect(
          albumController
              .dateGroupsForGame(gameA.id)
              .map((g) => g.dateKey)
              .toList(),
          [olderKey, targetKey],
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_last_played_on')),
          -200,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('album_last_played_on')))
              .data,
          '2026/11/22',
        );
        // 2026/11/20 見出しを画面上部へ合わせ、直後に続く 2026/11/22 見出しとの Y座標相対配置（older < target）を同一画面内で直接検証（CR-TMGR-105-02）
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_date_section_$olderKey')),
          150,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(
          find.byKey(const Key('album_date_section_$olderKey')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('album_date_section_$targetKey')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_page_number_e-older')),
              )
              .data,
          '1 / 4',
        );
        expect(
          tester
              .getTopLeft(find.byKey(const Key('album_date_section_$olderKey')))
              .dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(const Key('album_date_section_$targetKey')),
                )
                .dy,
          ),
        );
        // 古い順では 2026/11/22 の先頭カードは最古作成の e-t-1（同日 1 / 3、全体 2 / 4）
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-t-1')),
          250,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-t-1')),
              )
              .data,
          '同日 1 / 3',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_page_number_e-t-1')),
              )
              .data,
          '2 / 4',
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-t-3')),
          250,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-t-3')),
              )
              .data,
          '同日 3 / 3',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_page_number_e-t-3')),
              )
              .data,
          '4 / 4',
        );

        // 3. 「新しい順」へ戻し、SC-07 から固定日付 2026/11/22 の4件目を追加 → 即時 5件・2日・この日 4件・同日 1/4〜4/4
        await tester.scrollUntilVisible(
          find.text('✦ MY ADVENTURE MEMORIES'),
          -400,
          scrollable: scrollable,
        );
        await pumpWithRealIo(tester);
        await tester.ensureVisible(newestBtn);
        await pumpWithRealIo(tester);
        await tester.tap(newestBtn);
        await pumpWithRealIo(tester);
        expect(
          albumController.timelineOrderForGame(gameA.id),
          AlbumTimelineOrder.newestFirst,
        );
        expect(store.entries.length, 5); // gameA 4件 + gameB 1件 不変

        final addBtn = find.byKey(const Key('album_add_record_button'));
        await tester.scrollUntilVisible(addBtn, -200, scrollable: scrollable);
        await pumpWithRealIo(tester);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        expect(find.text('SC-06'), findsOneWidget);
        // 実行時刻・日付跨ぎに依存しないよう DatePicker テキスト入力で 2026/11/22 を明示指定（CR-TMGR-105-02）
        await tester.tap(find.byKey(const Key('adventure_date_field')));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).last, '11/22/2026');
        await tester.pumpAndSettle();
        await tester.tap(find.text('決定'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('adventure_comment_field')),
          '同日4件目の追加記録',
        );
        final saveBtn = find.byKey(const Key('adventure_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await pumpWithRealIo(tester);

        expect(find.text('SC-07'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('✦ MY ADVENTURE MEMORIES'),
          -400,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);
        expect(find.text('5件'), findsOneWidget);
        expect(find.text('2日'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_date_section_$targetKey')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_date_section_count_$targetKey')),
              )
              .data,
          'この日 4件',
        );
        await tester.scrollUntilVisible(
          find.text('同日4件目の追加記録'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);
        expect(find.text('同日4件目の追加記録'), findsOneWidget);
        expect(find.text('同日 1 / 4'), findsOneWidget);
        // 既存3件も欠落せず同日 2 / 4 〜 4 / 4 で残っていること
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-t-1')),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-t-1')),
              )
              .data,
          '同日 4 / 4',
        );
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
      'WT-A09: FR-A02 空状態・エラー・未存在ゲーム時の並び順切替/日付見出し非表示と欠損画像同日共存・キャッシュ保持エラー時の切替復旧',
      (tester) async {
        final gameEmpty = Game.create(id: 'game-empty', title: '記録0件ゲーム');
        await store.saveGame(gameEmpty);

        // 1. 記録0件空状態では日付見出し・並び順切替バーが非表示
        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumScreen(
              game: gameEmpty,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('album_empty_state')), findsOneWidget);
        expect(find.byKey(const Key('album_timeline_order_bar')), findsNothing);
        expect(find.text('0日'), findsOneWidget);

        // 2. 初回エラー（キャッシュ空）では並び順切替バー・日付見出し非表示
        final gameErr = Game.create(id: 'game-err', title: '同日欠損検証ゲーム');
        await store.saveGame(gameErr);
        final srcFile = File(p.join(tempDir.path, 'ok_same_day.png'));
        srcFile.writeAsBytesSync(_pngBytes1);
        final validMedia = await tester.runAsync(
          () => mediaStorage.importImage(
            mediaId: 'ok-same-img',
            entryId: 'e-same-ok',
            sourcePath: srcFile.path,
            sortOrder: 0,
          ),
        );
        final missingMedia = MediaAsset.create(
          id: 'missing-same-img',
          entryId: 'e-same-miss',
          originalPath: 'media/original/missing_same_day.png',
          mimeType: 'image/png',
          fileSizeBytes: 50,
          sortOrder: 0,
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-same-ok',
            gameId: gameErr.id,
            playedOn: DateTime(2026, 11, 22),
            comment: '同日の正常画像記録',
            mediaAssets: [validMedia!],
            now: DateTime(2026, 11, 22, 10, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-same-miss',
            gameId: gameErr.id,
            playedOn: DateTime(2026, 11, 22),
            comment: '同日の欠損画像記録',
            mediaAssets: [missingMedia],
            now: DateTime(2026, 11, 22, 18, 0),
          ),
        );

        store.failOnGetAlbum = true;
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('err_album_app'),
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumScreen(
              game: gameErr,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('album_error_state')), findsOneWidget);
        expect(find.byKey(const Key('album_timeline_order_bar')), findsNothing);
        expect(
          find.byKey(const Key('album_date_section_2026-11-22')),
          findsNothing,
        );

        // 3. 再試行復旧後: 欠損画像記録と正常画像記録が同一日付見出し配下に両方共存
        store.failOnGetAlbum = false;
        await tester.tap(find.byKey(const Key('album_retry_button')));
        await pumpWithRealIo(tester);

        expect(
          find.byKey(const Key('album_date_section_2026-11-22')),
          findsOneWidget,
        );
        expect(find.text('この日 2件'), findsOneWidget);
        expect(
          find.byKey(const Key('album_entry_media_missing_missing-same-img')),
          findsOneWidget,
        );
        expect(find.text('同日の欠損画像記録'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-same-ok')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);
        expect(
          find.byKey(const Key('album_entry_media_image_ok-same-img')),
          findsOneWidget,
        );
        expect(find.text('同日の正常画像記録'), findsOneWidget);

        // 4. 表示中の再読込失敗: エラーバナーが出ても日付見出し・並び順切替が安全に動作し復旧できる
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_timeline_order_bar')),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        store.failOnGetAlbum = true;
        await albumController.loadAlbumForGame(gameErr.id);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('album_error_banner')), findsOneWidget);
        expect(
          find.byKey(const Key('album_date_section_2026-11-22')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('album_order_oldest_button')));
        await pumpWithRealIo(tester);
        expect(
          albumController.timelineOrderForGame(gameErr.id),
          AlbumTimelineOrder.oldestFirst,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-same-ok')),
              )
              .data,
          '同日 1 / 2',
        );

        // エラーバナーから再試行タップでバナー解消・選択済み oldestFirst と日付グループ維持を検証（CR-TMGR-105-03）
        store.failOnGetAlbum = false;
        await tester.scrollUntilVisible(
          find.text('✦ MY ADVENTURE MEMORIES'),
          -400,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);
        final bannerRetryBtn = find.byKey(const Key('album_retry_button'));
        await tester.ensureVisible(bannerRetryBtn);
        await pumpWithRealIo(tester);
        await tester.tap(bannerRetryBtn);
        await pumpWithRealIo(tester);
        expect(find.byKey(const Key('album_error_banner')), findsNothing);
        expect(
          albumController.timelineOrderForGame(gameErr.id),
          AlbumTimelineOrder.oldestFirst,
        );
        expect(
          find.byKey(const Key('album_date_section_2026-11-22')),
          findsOneWidget,
        );

        // 5. 対象ゲーム削除済み／未存在では並び順切替バー・日付見出し非表示
        await store.deleteGame(gameErr.id);
        await albumController.loadAlbumForGame(gameErr.id);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('album_game_not_found_state')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('album_timeline_order_bar')), findsNothing);
        expect(
          find.byKey(const Key('album_date_section_2026-11-22')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'WT-A10: FR-A02 実幅360dp＋文字拡大1.6xでの日付見出し・同日複数カード・並び順切替バー耐性と同日30件遅延描画',
      (tester) async {
        final srcFile = File(p.join(tempDir.path, 'scale_src.png'));
        srcFile.writeAsBytesSync(_pngBytes1);
        final sharedAsset = await tester.runAsync(
          () => mediaStorage.importImage(
            mediaId: 'scale-shared-img',
            entryId: 'e-s-0',
            sourcePath: srcFile.path,
            sortOrder: 0,
          ),
        );

        // 1. 実幅 360dp ＋ TextScaler.linear(1.6) で同日3件（複数写真・長文タイトル）を表示してもオーバーフローゼロ
        final gameNarrow = Game.create(
          id: 'game-narrow',
          title: 'とても長いタイトルの古書冒険クロニクル完全版',
          platform: 'Nintendo Switch',
        );
        await store.saveGame(gameNarrow);
        for (var i = 0; i < 3; i++) {
          final id = 'e-n-$i';
          await store.saveEntry(
            AdventureEntry.create(
              id: id,
              gameId: gameNarrow.id,
              playedOn: DateTime(2026, 11, 22),
              comment: '狭幅＋拡大表示テスト #$i',
              mediaAssets: [
                MediaAsset.create(
                  id: 'm-n-$i-0',
                  entryId: id,
                  originalPath: sharedAsset!.originalPath,
                  mimeType: 'image/png',
                  fileSizeBytes: sharedAsset.fileSizeBytes,
                  sortOrder: 0,
                ),
                MediaAsset.create(
                  id: 'm-n-$i-1',
                  entryId: id,
                  originalPath: sharedAsset.originalPath,
                  mimeType: 'image/png',
                  fileSizeBytes: sharedAsset.fileSizeBytes,
                  sortOrder: 1,
                ),
              ],
              now: DateTime(2026, 11, 22, 10 + i, 0),
            ),
          );
        }

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AntiqueBookTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            ),
            home: AdventureAlbumScreen(
              game: gameNarrow,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await pumpWithRealIo(tester);

        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(AdventureAlbumScreen)).width,
          lessThanOrEqualTo(360),
        );
        expect(
          tester
              .getSize(find.byKey(const Key('album_timeline_order_bar')))
              .width,
          lessThanOrEqualTo(360),
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_date_section_2026-11-22')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);
        expect(
          tester
              .getSize(find.byKey(const Key('album_date_section_2026-11-22')))
              .width,
          lessThanOrEqualTo(360),
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-n-2')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);
        expect(
          tester.getSize(find.byKey(const Key('album_entry_card_e-n-2'))).width,
          lessThanOrEqualTo(360),
        );
        expect(find.text('同日 1 / 3'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 2. 同一日付に写真付き記録30件が集中しても SliverList.builder で遅延描画されること
        tester.view.reset();
        final gameSameDayMany = Game.create(
          id: 'game-same-many',
          title: '同日大量記録ゲーム',
        );
        await store.saveGame(gameSameDayMany);
        for (var i = 0; i < 30; i++) {
          final id = 'e-sd-${i.toString().padLeft(2, '0')}';
          await store.saveEntry(
            AdventureEntry.create(
              id: id,
              gameId: gameSameDayMany.id,
              playedOn: DateTime(2026, 11, 22),
              comment: '同日大量ページ #$i',
              mediaAssets: [
                MediaAsset.create(
                  id: 'm-sd-$i',
                  entryId: id,
                  originalPath: sharedAsset!.originalPath,
                  mimeType: 'image/png',
                  fileSizeBytes: sharedAsset.fileSizeBytes,
                  sortOrder: 0,
                ),
              ],
              now: DateTime(2026, 11, 22, 0, 0).add(Duration(minutes: i)),
            ),
          );
        }

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('same_day_many_app'),
            theme: AntiqueBookTheme.lightTheme,
            home: AdventureAlbumScreen(
              game: gameSameDayMany,
              controller: albumController,
              adventureRecordController: recordController,
            ),
          ),
        );
        await pumpWithRealIo(tester);

        expect(find.text('30件'), findsOneWidget);
        expect(find.text('1日'), findsOneWidget);
        expect(find.text('この日 30件'), findsOneWidget);
        final mountedThumbs = find
            .byType(AlbumMediaThumbnail)
            .evaluate()
            .length;
        expect(mountedThumbs, greaterThan(0));
        expect(mountedThumbs, lessThan(15));
        expect(find.byKey(const Key('album_entry_card_e-sd-00')), findsNothing);

        await tester.scrollUntilVisible(
          find.byKey(const Key('album_entry_card_e-sd-00')),
          600,
          maxScrolls: 60,
          scrollable: find.byType(Scrollable).first,
        );
        await pumpWithRealIo(tester);

        expect(
          find.byKey(const Key('album_entry_card_e-sd-00')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('album_entry_same_day_order_e-sd-00')),
              )
              .data,
          '同日 30 / 30',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'WT-A11: SC-07 で全8組み合わせ(5レイアウトモード)・複数写真順序バッジ＆semanticLabel・最小長1文字/サロゲートペア・省略時非表示が破綻なく表示される',
      (tester) async {
        final src1 = File(p.join(tempDir.path, 'wta11_1.png'))
          ..writeAsBytesSync(_pngBytes1);
        final src2 = File(p.join(tempDir.path, 'wta11_2.png'))
          ..writeAsBytesSync(_pngBytes1);
        final asset1 = await tester.runAsync(
          () => mediaStorage.importImage(
            entryId: 'seed-11',
            mediaId: 'm-11-seed-1',
            sourcePath: src1.path,
            sortOrder: 0,
          ),
        );
        final asset2 = await tester.runAsync(
          () => mediaStorage.importImage(
            entryId: 'seed-11',
            mediaId: 'm-11-seed-2',
            sourcePath: src2.path,
            sortOrder: 1,
          ),
        );

        final game = Game.create(
          id: 'game-a03-all8',
          title: '遺跡のエコーズ',
          platform: 'Switch',
        );
        await store.saveGame(game);

        // 全 8 組み合わせを固定日付（新しい順で上から順に並ぶよう設定）で登録
        // (1) 複数写真 + 改行・絵文字・サロゲートペア感想 + 次回メモ (photoAndComment)
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-1',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 28),
            comment: '森の奥で見つけた橋 🗺️\n古文書に𠮟の一文字があった',
            nextTimeMemo: '次は東の塔を探索する',
            mediaAssets: [
              MediaAsset.create(
                id: 'm-e1-0',
                entryId: 'e-1',
                originalPath: asset1!.originalPath,
                mimeType: 'image/png',
                fileSizeBytes: asset1.fileSizeBytes,
                sortOrder: 0,
              ),
              MediaAsset.create(
                id: 'm-e1-1',
                entryId: 'e-1',
                originalPath: asset2!.originalPath,
                mimeType: 'image/png',
                fileSizeBytes: asset2.fileSizeBytes,
                sortOrder: 1,
              ),
            ],
            now: DateTime.utc(2026, 11, 28, 10, 0),
          ),
        );

        // (2) 単一写真 + 感想 + 次回メモなし (photoAndComment / album.webp 主軸)
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-2',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 27),
            comment: '光が差し込んで思わずスクリーンショットを撮った',
            mediaAssets: [
              MediaAsset.create(
                id: 'm-e2-0',
                entryId: 'e-2',
                originalPath: asset1.originalPath,
                mimeType: 'image/png',
                fileSizeBytes: asset1.fileSizeBytes,
                sortOrder: 0,
              ),
            ],
            now: DateTime.utc(2026, 11, 27, 10, 0),
          ),
        );

        // (3) 単一写真のみ・感想なし・次回メモなし (photoOnly)
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-3',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 26),
            mediaAssets: [
              MediaAsset.create(
                id: 'm-e3-0',
                entryId: 'e-3',
                originalPath: asset2.originalPath,
                mimeType: 'image/png',
                fileSizeBytes: asset2.fileSizeBytes,
                sortOrder: 0,
              ),
            ],
            now: DateTime.utc(2026, 11, 26, 10, 0),
          ),
        );

        // (4) 単一写真 + 次回メモのみ・感想なし (photoOnly)
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-4',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 25),
            nextTimeMemo: '写真だけの回。次は回復薬を補充する',
            mediaAssets: [
              MediaAsset.create(
                id: 'm-e4-0',
                entryId: 'e-4',
                originalPath: asset1.originalPath,
                mimeType: 'image/png',
                fileSizeBytes: asset1.fileSizeBytes,
                sortOrder: 0,
              ),
            ],
            now: DateTime.utc(2026, 11, 25, 10, 0),
          ),
        );

        // (5) 写真なし + 最小長 1 文字感想 + 次回メモなし (commentOnly)
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-5',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 24),
            comment: '良',
            now: DateTime.utc(2026, 11, 24, 10, 0),
          ),
        );

        // (6) 写真なし + 改行感想 + 次回メモあり (commentOnly)
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-6',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 23),
            comment: '写真なし1行目\n写真なし2行目',
            nextTimeMemo: '次は町の宿屋から再開',
            now: DateTime.utc(2026, 11, 23, 10, 0),
          ),
        );

        // (7) 写真なし・感想なし + 次回メモのみ (nextMemoOnly)
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-7',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 22),
            nextTimeMemo: 'メモだけの記録：ボス前のセーブポイント',
            now: DateTime.utc(2026, 11, 22, 10, 0),
          ),
        );

        // (8) 写真なし・感想なし・次回メモなし (dateOnly)
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-8',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 21),
            now: DateTime.utc(2026, 11, 21, 10, 0),
          ),
        );

        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AntiqueBookTheme.lightTheme,
              home: AdventureAlbumScreen(
                game: game,
                controller: albumController,
                adventureRecordController: recordController,
              ),
            ),
          );
          await pumpWithRealIo(tester);

          final mainScrollable = find.byType(Scrollable).first;

          // (1) 複数写真 + 感想(改行/絵文字/サロゲートペア) + 次回メモ
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-1')),
            200,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_gallery_e-1')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_media_image_m-e1-0')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(
                  find.byKey(const Key('album_entry_media_index_m-e1-0')),
                )
                .data,
            '1 / 2',
          );
          expect(
            find.byKey(const Key('album_entry_media_image_m-e1-1')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(
                  find.byKey(const Key('album_entry_media_index_m-e1-1')),
                )
                .data,
            '2 / 2',
          );
          expect(
            find.byKey(const Key('album_entry_comment_divider_e-1')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('album_entry_comment_e-1')))
                .data,
            '森の奥で見つけた橋 🗺️\n古文書に𠮟の一文字があった',
          );
          expect(
            find.byKey(const Key('album_entry_next_memo_section_e-1')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_date_only_e-1')),
            findsNothing,
          );
          // Semantics: 写真ラベルと感想本文が両立していること
          expect(find.bySemanticsLabel('写真 1 / 2'), findsOneWidget);
          expect(find.bySemanticsLabel('写真 2 / 2'), findsOneWidget);
          expect(
            find.bySemanticsLabel('森の奥で見つけた橋 🗺️\n古文書に𠮟の一文字があった'),
            findsOneWidget,
          );

          // (2) 単一写真 + 感想 + 次回メモなし（紙テープ装飾あり・次回メモ枠なし）
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-2')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_gallery_e-2')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_photo_tape_e-2')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_media_image_m-e2-0')),
            findsOneWidget,
          );
          expect(find.bySemanticsLabel('写真 1枚'), findsWidgets);
          expect(
            find.byKey(const Key('album_entry_comment_divider_e-2')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_comment_e-2')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_next_memo_section_e-2')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_date_only_e-2')),
            findsNothing,
          );

          // (3) 単一写真のみ・感想なし・次回メモなし (photoOnly)
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-3')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_gallery_e-3')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_comment_divider_e-3')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_comment_e-3')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_next_memo_section_e-3')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_date_only_e-3')),
            findsNothing,
          );

          // (4) 単一写真 + 次回メモのみ・感想なし (photoOnly)
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-4')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_gallery_e-4')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_comment_divider_e-4')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_comment_e-4')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_next_memo_section_e-4')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_date_only_e-4')),
            findsNothing,
          );

          // (5) 写真なし + 最小長 1 文字感想 + 次回メモなし (commentOnly)
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-5')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_gallery_e-5')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_comment_divider_e-5')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('album_entry_comment_e-5')))
                .data,
            '良',
          );
          expect(
            find.byKey(const Key('album_entry_next_memo_section_e-5')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_date_only_e-5')),
            findsNothing,
          );

          // (6) 写真なし + 改行感想 + 次回メモあり (commentOnly)
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-6')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_gallery_e-6')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_comment_divider_e-6')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('album_entry_comment_e-6')))
                .data,
            '写真なし1行目\n写真なし2行目',
          );
          expect(
            find.byKey(const Key('album_entry_next_memo_section_e-6')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_date_only_e-6')),
            findsNothing,
          );

          // (7) 写真なし・感想なし + 次回メモのみ (nextMemoOnly)
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-7')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_gallery_e-7')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_comment_divider_e-7')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_comment_e-7')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_next_memo_section_e-7')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('album_entry_date_only_e-7')),
            findsNothing,
          );

          // (8) 写真なし・感想なし・次回メモなし (dateOnly)
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-8')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_gallery_e-8')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_comment_divider_e-8')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_comment_e-8')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_next_memo_section_e-8')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('album_entry_date_only_e-8')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'WT-A12: 狭幅320dp/360dp×文字拡大1.6x/2.0xでAppBar・情報バー・単一フル幅欠損・複数欠損/破損タイル・長文連続文字がオーバーフローおよびバッジ重畳しない',
      (tester) async {
        final validSrc = File(p.join(tempDir.path, 'wta12_valid.png'))
          ..writeAsBytesSync(_pngBytes1);
        final validAsset = await tester.runAsync(
          () => mediaStorage.importImage(
            entryId: 'seed-12',
            mediaId: 'm-12-valid',
            sourcePath: validSrc.path,
            sortOrder: 0,
          ),
        );
        // 破損バイト列を管理領域へ配置（拡張子 png だが中身は不正バイト）
        final corruptSrc = File(p.join(tempDir.path, 'wta12_corrupt.png'))
          ..writeAsBytesSync(_pngBytes1);
        final corruptAsset = await tester.runAsync(
          () => mediaStorage.importImage(
            entryId: 'seed-12',
            mediaId: 'm-12-corrupt',
            sourcePath: corruptSrc.path,
            sortOrder: 2,
          ),
        );
        final corruptPath = await tester.runAsync(
          () => mediaStorage.resolveManagedFilePath(corruptAsset!.originalPath),
        );
        await tester.runAsync(
          () => File(corruptPath!).writeAsBytes(<int>[1, 2, 3, 4, 5]),
        );

        final game = Game.create(
          id: 'game-a03-stress',
          title: 'とても長いタイトルの古書冒険クロニクル完全版デラックスエディション日本語六十文字超タイトルテスト用のゲーム名です',
          platform: 'Nintendo Switch',
        );
        await store.saveGame(game);

        // 1. 単一欠損画像 + 連続英数字120文字＆サロゲートペア＆改行長文感想
        final longToken = 'A' * 120;
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-single-miss',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 25),
            comment: '単一欠損でも感想継続 𠮟\n$longToken\n最終行まで折り返し表示',
            mediaAssets: [
              MediaAsset.create(
                id: 'm-single-miss',
                entryId: 'e-single-miss',
                originalPath: 'media/original/not-exist-single.png',
                mimeType: 'image/png',
                fileSizeBytes: 512,
                sortOrder: 0,
              ),
            ],
            now: DateTime.utc(2026, 11, 25, 10, 0),
          ),
        );

        // 2. 複数画像（欠損1枚 + 正常1枚 + 破損バイト列1枚）+ 感想
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-multi-mix',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 24),
            comment: '複数画像混在でも本文維持',
            mediaAssets: [
              MediaAsset.create(
                id: 'm-mix-0-miss',
                entryId: 'e-multi-mix',
                originalPath: 'media/original/not-exist-multi.png',
                mimeType: 'image/png',
                fileSizeBytes: 256,
                sortOrder: 0,
              ),
              MediaAsset.create(
                id: 'm-mix-1-ok',
                entryId: 'e-multi-mix',
                originalPath: validAsset!.originalPath,
                mimeType: 'image/png',
                fileSizeBytes: validAsset.fileSizeBytes,
                sortOrder: 1,
              ),
              MediaAsset.create(
                id: 'm-mix-2-corrupt',
                entryId: 'e-multi-mix',
                originalPath: corruptAsset!.originalPath,
                mimeType: 'image/png',
                fileSizeBytes: corruptAsset.fileSizeBytes,
                sortOrder: 2,
              ),
            ],
            now: DateTime.utc(2026, 11, 24, 10, 0),
          ),
        );

        // 3. 写真なし・感想のみ / 写真のみ / 日付のみも同居
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-text-only',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 23),
            comment: '狭幅テキストのみ記録',
            now: DateTime.utc(2026, 11, 23, 10, 0),
          ),
        );
        await store.saveEntry(
          AdventureEntry.create(
            id: 'e-date-only',
            gameId: game.id,
            playedOn: DateTime(2026, 11, 22),
            now: DateTime.utc(2026, 11, 22, 10, 0),
          ),
        );

        addTearDown(tester.view.reset);

        for (final combo in const <(double, double)>[
          (360, 1.6),
          (320, 1.6),
          (320, 2.0),
        ]) {
          final width = combo.$1;
          final scale = combo.$2;
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey('stress_${width}_$scale'),
              theme: AntiqueBookTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: AdventureAlbumScreen(
                game: game,
                controller: albumController,
                adventureRecordController: recordController,
                openedFromAlbumList: true,
              ),
            ),
          );
          await pumpWithRealIo(tester);

          // AppBar・情報バー（「一覧へ戻る」含む）を含め初期表示でオーバーフロー 0 件
          expect(tester.takeException(), isNull);
          expect(
            find.byKey(const Key('album_back_to_list_button')),
            findsOneWidget,
          );

          final mainScrollable = find.byType(Scrollable).first;

          // 単一欠損画像カードへスクロールし、フル幅維持と感想表示を検証
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-single-miss')),
            200,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_missing_m-single-miss')),
            findsOneWidget,
          );
          final galleryRect = tester.getRect(
            find.byKey(const Key('album_entry_media_gallery_e-single-miss')),
          );
          final missingRect = tester.getRect(
            find.byKey(const Key('album_entry_media_missing_m-single-miss')),
          );
          expect(
            missingRect.width,
            greaterThanOrEqualTo(galleryRect.width - 20),
          );
          expect(
            find.byKey(const Key('album_entry_comment_e-single-miss')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          // 複数混在カードへスクロールし、欠損タイル本文と右下順序バッジの非重畳・正常画像表示を確認
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-multi-mix')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_missing_m-mix-0-miss')),
            findsOneWidget,
          );
          final missingContentRect = tester.getRect(
            find.byKey(
              const Key('album_entry_media_missing_content_m-mix-0-miss'),
            ),
          );
          final indexBadgeRect = tester.getRect(
            find.byKey(const Key('album_entry_media_index_m-mix-0-miss')),
          );
          expect(
            missingContentRect.bottom,
            lessThanOrEqualTo(indexBadgeRect.top),
          );

          // 横スクロールして 2枚目（正常）と 3枚目（破損バイト列）まで例外なく表示
          final horizontalScrollable = find.descendant(
            of: find.byKey(const Key('album_entry_media_gallery_e-multi-mix')),
            matching: find.byType(Scrollable),
          );
          await tester.drag(horizontalScrollable, const Offset(-180, 0));
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_image_m-mix-1-ok')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          await tester.drag(horizontalScrollable, const Offset(-220, 0));
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_media_missing_m-mix-2-corrupt')),
            findsOneWidget,
          );
          final corruptContentRect = tester.getRect(
            find.byKey(
              const Key('album_entry_media_missing_content_m-mix-2-corrupt'),
            ),
          );
          final corruptBadgeRect = tester.getRect(
            find.byKey(const Key('album_entry_media_index_m-mix-2-corrupt')),
          );
          expect(
            corruptContentRect.bottom,
            lessThanOrEqualTo(corruptBadgeRect.top),
          );
          expect(
            find.byKey(const Key('album_entry_comment_e-multi-mix')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          // 末尾の日付のみカードまでスクロールしてオーバーフローゼロ
          await tester.scrollUntilVisible(
            find.byKey(const Key('album_entry_card_e-date-only')),
            240,
            scrollable: mainScrollable,
          );
          await pumpWithRealIo(tester);
          expect(
            find.byKey(const Key('album_entry_date_only_e-date-only')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
