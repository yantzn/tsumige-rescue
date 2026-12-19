import 'dart:io';

import 'package:app/app/theme/antique_book_theme.dart';
import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/adventure_entry_repository.dart';
import 'package:app/features/adventure_record/domain/adventure_image_picker.dart';
import 'package:app/features/adventure_record/presentation/adventure_entry_form_screen.dart';
import 'package:app/features/adventure_record/presentation/adventure_record_controller.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:app/features/game_library/domain/game_repository.dart';
import 'package:app/features/game_library/presentation/game_controller.dart';
import 'package:app/features/game_library/presentation/game_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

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

class _FakeGameRepository implements GameRepository {
  final List<Game> _games = [];

  @override
  Future<void> deleteGame(String id) async =>
      _games.removeWhere((g) => g.id == id);

  @override
  Future<Game?> getGameById(String id) async {
    for (final g in _games) {
      if (g.id == id) return g;
    }
    return null;
  }

  @override
  Future<List<Game>> getGames() async => List.of(_games);

  @override
  Future<void> saveGame(Game game) async => _games.add(game);

  @override
  Future<void> updateGame(Game game) async {}
}

class _FakeAdventureRepository implements AdventureEntryRepository {
  final List<AdventureEntry> _entries = [];

  @override
  Future<int> countEntriesByGameId(String gameId) async =>
      _entries.where((e) => e.gameId == gameId).length;

  @override
  Future<void> deleteEntriesByGameId(String gameId) async =>
      _entries.removeWhere((e) => e.gameId == gameId);

  @override
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) async =>
      _entries.where((e) => e.gameId == gameId).toList();

  @override
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId) async {
    for (final entry in _entries) {
      if (entry.gameId == gameId && entry.hasNextTimeMemo) {
        return entry;
      }
    }
    return null;
  }

  @override
  Future<void> saveEntry(AdventureEntry entry) async => _entries.add(entry);

  @override
  Future<void> updateEntry(AdventureEntry entry) async {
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
    final idx = _entries.indexWhere((e) => e.id == entryId);
    if (idx < 0) {
      throw StateError('missing entry');
    }
    _entries[idx] = _entries[idx].updatePlayedOn(playedOn, now: updatedAt);
  }
}

class _StubImagePicker implements AdventureImagePicker {
  _StubImagePicker(this.results);

  final List<AdventureImagePickResult> results;
  int _index = 0;

  @override
  Future<AdventureImagePickResult> pickImages() async {
    if (_index >= results.length) {
      return AdventureImagePickResult.cancelled();
    }
    return results[_index++];
  }
}

Future<void> _settleWithRealIo(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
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
  late Directory tempDir;
  late Directory appDocsDir;
  late Directory galleryDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('tmgr94_widget_');
    appDocsDir = Directory(p.join(tempDir.path, 'app_docs'))
      ..createSync(recursive: true);
    galleryDir = Directory(p.join(tempDir.path, 'gallery'))
      ..createSync(recursive: true);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('SC-06 / SC-05 Media Widget Tests (WT-M06〜WT-M10)', () {
    testWidgets('WT-M06: 複数枚選択・プレビュー・1枚外す・保存後にSC-05で表示される', (tester) async {
      final img1 = File(p.join(galleryDir.path, 'pic1.png'))
        ..writeAsBytesSync(_pngBytes);
      final img2 = File(p.join(galleryDir.path, 'pic2.png'))
        ..writeAsBytesSync(_pngBytes);

      final game = Game.create(id: 'game-1', title: '星海の旅');
      final gameRepo = _FakeGameRepository();
      await gameRepo.saveGame(game);
      final gameCtrl = GameController(repository: gameRepo);
      await gameCtrl.loadGames();

      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final picker = _StubImagePicker([
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: img1.path,
            displayName: 'pic1.png',
          ),
          SelectedImageCandidate(
            sourcePath: img2.path,
            displayName: 'pic2.png',
          ),
        ]),
      ]);
      final entryRepo = _FakeAdventureRepository();
      final entryCtrl = AdventureRecordController(
        repository: entryRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );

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

      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);

      expect(
        find.byKey(const Key('adventure_photo_preview_0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('adventure_photo_preview_1')),
        findsOneWidget,
      );

      // 1枚目を外す
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_remove_0')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_remove_0')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('adventure_photo_preview_0')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('adventure_photo_preview_1')), findsNothing);
      expect(find.text('pic2.png'), findsOneWidget);

      // 保存
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      // SC-05 に戻り、保存された1枚の画像が表示されていること
      expect(find.text('ゲーム詳細'), findsOneWidget);
      expect(find.text('写真 1枚'), findsOneWidget);
      final savedEntry = entryCtrl.entriesForGame('game-1').single;
      expect(savedEntry.mediaAssets.length, 1);
      expect(
        find.byKey(
          Key('adventure_entry_media_image_${savedEntry.mediaAssets.first.id}'),
        ),
        findsOneWidget,
      );
      // 元画像はいずれも無傷
      expect(img1.existsSync(), isTrue);
      expect(img2.existsSync(), isTrue);
    });

    testWidgets('WT-M07: 選択取消時に既存の選択画像と入力内容が保持されエラーにならない', (tester) async {
      final img1 = File(p.join(galleryDir.path, 'pic1.png'))
        ..writeAsBytesSync(_pngBytes);
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final picker = _StubImagePicker([
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: img1.path,
            displayName: 'pic1.png',
          ),
        ]),
        AdventureImagePickResult.cancelled(),
      ]);
      final entryCtrl = AdventureRecordController(
        repository: _FakeAdventureRepository(),
        imagePicker: picker,
        mediaStorageService: storage,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: AdventureEntryFormScreen(
            game: Game.create(id: 'game-1', title: '星海の旅'),
            controller: entryCtrl,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '大事な感想',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);
      expect(find.text('pic1.png'), findsOneWidget);

      // 2回目の選択で取消
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);

      expect(
        find.byKey(const Key('adventure_photo_error_banner')),
        findsNothing,
      );
      expect(find.text('pic1.png'), findsOneWidget);
      expect(find.text('大事な感想'), findsOneWidget);
    });

    testWidgets('WT-M08: アクセス拒否時にエラー案内し入力保持・写真なし保存を継続できる', (tester) async {
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final picker = _StubImagePicker([
        AdventureImagePickResult.accessDenied(),
      ]);
      final entryRepo = _FakeAdventureRepository();
      final entryCtrl = AdventureRecordController(
        repository: entryRepo,
        imagePicker: picker,
        mediaStorageService: storage,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: AdventureEntryFormScreen(
            game: Game.create(id: 'game-1', title: '星海の旅'),
            controller: entryCtrl,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '権限拒否でも残すメモ',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);

      expect(
        find.byKey(const Key('adventure_photo_error_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('写真へのアクセスが許可されていません'), findsWidgets);
      expect(find.text('権限拒否でも残すメモ'), findsOneWidget);

      // 写真なしで保存継続できる
      await tester.ensureVisible(
        find.byKey(const Key('adventure_save_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_save_button')));
      await _settleWithRealIo(tester);

      expect(entryCtrl.entriesForGame('game-1').length, 1);
      expect(entryCtrl.entriesForGame('game-1').first.comment, '権限拒否でも残すメモ');
    });

    testWidgets('WT-M09: 読み込み失敗・非対応画像時にエラー通知し入力と既存選択を保持する', (tester) async {
      final badFile = File(p.join(galleryDir.path, 'bad.jpg'))
        ..writeAsStringSync('not an image');
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final picker = _StubImagePicker([
        AdventureImagePickResult.selected([
          SelectedImageCandidate(
            sourcePath: badFile.path,
            displayName: 'bad.jpg',
          ),
        ]),
      ]);
      final entryCtrl = AdventureRecordController(
        repository: _FakeAdventureRepository(),
        imagePicker: picker,
        mediaStorageService: storage,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AntiqueBookTheme.lightTheme,
          home: AdventureEntryFormScreen(
            game: Game.create(id: 'game-1', title: '星海の旅'),
            controller: entryCtrl,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('adventure_comment_field')),
        '消えてほしくない入力',
      );
      await tester.ensureVisible(
        find.byKey(const Key('adventure_photo_pick_button')),
      );
      await tester.tap(find.byKey(const Key('adventure_photo_pick_button')));
      await _settleWithRealIo(tester);

      expect(
        find.byKey(const Key('adventure_photo_error_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('対応していない画像形式'), findsWidgets);
      expect(find.text('消えてほしくない入力'), findsOneWidget);
      expect(
        find.byKey(const Key('adventure_photo_empty_state')),
        findsOneWidget,
      );
      expect(badFile.existsSync(), isTrue);
    });

    testWidgets('WT-M10: 保存済み画像ファイル欠損時もクラッシュせず代替表示と本文を表示する', (tester) async {
      final img = File(p.join(galleryDir.path, 'temp.png'))
        ..writeAsBytesSync(_pngBytes);
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => appDocsDir,
      );
      final entryRepo = _FakeAdventureRepository();
      final entryCtrl = AdventureRecordController(
        repository: entryRepo,
        mediaStorageService: storage,
      );

      final created = await tester.runAsync(
        () => entryCtrl.createEntry(
          gameId: 'game-1',
          playedOn: DateTime(2026, 12, 1),
          comment: '欠損耐性テスト',
          selectedImages: [
            SelectedImageCandidate(
              sourcePath: img.path,
              displayName: 'temp.png',
            ),
          ],
        ),
      );
      expect(created, isNotNull);

      // 管理コピーのみ意図的に削除してファイル欠損を再現
      final managedPath = await tester.runAsync(
        () => storage.resolveManagedFilePath(
          created!.mediaAssets.first.originalPath,
        ),
      );
      expect(managedPath, isNotNull);
      File(managedPath!).deleteSync();

      final game = Game.create(id: 'game-1', title: '星海の旅');
      final gameRepo = _FakeGameRepository();
      await gameRepo.saveGame(game);
      final gameCtrl = GameController(repository: gameRepo);
      await gameCtrl.loadGames();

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
      await _settleWithRealIo(tester);

      expect(
        find.byKey(
          Key('adventure_entry_media_missing_${created!.mediaAssets.first.id}'),
        ),
        findsOneWidget,
      );
      expect(find.text('画像を読み込めませんでした'), findsOneWidget);
      expect(find.text('欠損耐性テスト'), findsOneWidget);
    });
  });
}
