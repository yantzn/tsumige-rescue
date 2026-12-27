import 'dart:async';
import 'dart:io';

import 'package:app/app/theme/antique_book_theme.dart';
import 'package:app/features/adventure_album/domain/adventure_album_repository.dart';
import 'package:app/features/adventure_album/domain/game_album_summary.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_controller.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_list_screen.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_screen.dart';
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
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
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

    testWidgets('WT-A02: SC-07 記録あり表示・別ゲーム非混入・写真/欠損画像/改行感想/次回メモ/日付のみ表示', (
      tester,
    ) async {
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
          playedOn: DateTime(2026, 12, 16),
          comment: '混入してはいけない別ゲームBの記録',
          now: DateTime(2026, 12, 16, 10, 0),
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

      expect(find.text('3件'), findsOneWidget);
      expect(find.text('2026/12/15'), findsWidgets);
      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(find.text('3 / 3'), findsOneWidget);

      // 正常画像・改行保持感想・次回メモ
      expect(
        find.byKey(const Key('album_entry_media_image_valid-img')),
        findsOneWidget,
      );
      expect(find.text('1行目の感想\n\n3行目の感想'), findsOneWidget);
      expect(find.text('次回プレイメモ（非公開）'), findsOneWidget);
      expect(find.text('次は東の塔へ行く'), findsOneWidget);

      // 欠損画像でもクラッシュせず代替表示と本文表示を維持
      expect(
        find.byKey(const Key('album_entry_media_missing_missing-img')),
        findsOneWidget,
      );
      expect(find.text('画像を読み込めませんでした'), findsOneWidget);
      expect(find.text('画像欠損でも本文は読める'), findsOneWidget);

      // 日付のみ記録
      expect(
        find.byKey(const Key('album_entry_date_only_e-a-3')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('album_entry_next_memo_section_e-a-3')),
        findsNothing,
      );

      // 別ゲームBの記録は一切混入しない
      expect(find.text('混入してはいけない別ゲームBの記録'), findsNothing);
    });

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
      'WT-A05: SC-18 読み込みエラー・遅延再試行中の空状態誤遷移防止・キャッシュ保持バナー・欠損代表写真の古書表紙代替',
      (tester) async {
        final gameA = Game.create(id: 'game-a', title: '表紙欠損ゲーム');
        await store.saveGame(gameA);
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

        // 2. 遅延再試行中: 空状態へ落ちずローディング維持 → 完了後、欠損代表写真は古書表紙代替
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
  });
}
