import 'dart:async';
import 'dart:io';

import 'package:app/features/adventure_album/domain/adventure_album_repository.dart';
import 'package:app/features/adventure_album/domain/album_date_group.dart';
import 'package:app/features/adventure_album/domain/game_album_summary.dart';
import 'package:app/features/adventure_album/presentation/adventure_album_controller.dart';
import 'package:app/features/adventure_record/data/local_media_storage_service.dart';
import 'package:app/features/adventure_record/domain/adventure_entry.dart';
import 'package:app/features/adventure_record/domain/media_asset.dart';
import 'package:app/features/adventure_record/domain/media_storage_service.dart';
import 'package:app/features/game_library/domain/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const List<int> _validPngBytes = [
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

class _ControllableAlbumRepository implements AdventureAlbumRepository {
  Future<List<GameAlbumSummary>> Function()? onGetSummaries;
  Future<Game?> Function(String gameId)? onGetGameById;
  Future<List<AdventureEntry>> Function(String gameId)? onGetEntries;

  @override
  Future<List<GameAlbumSummary>> getGameAlbumSummaries() =>
      onGetSummaries != null ? onGetSummaries!() : Future.value(const []);

  @override
  Future<Game?> getGameById(String gameId) =>
      onGetGameById != null ? onGetGameById!(gameId) : Future.value(null);

  @override
  Future<List<AdventureEntry>> getAlbumEntriesByGameId(String gameId) =>
      onGetEntries != null ? onGetEntries!(gameId) : Future.value(const []);
}

class _ThrowingMediaStorageService implements MediaStorageService {
  @override
  Future<void> deleteManagedFiles(Iterable<String> relativePaths) async {}

  @override
  Future<MediaAsset> importImage({
    required String mediaId,
    required String entryId,
    required String sourcePath,
    required int sortOrder,
    DateTime? now,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<String?> resolveManagedFilePath(String relativePath) {
    throw StateError('模擬ファイルシステム例外');
  }

  @override
  Future<void> validateCandidateFile(String sourcePath) async {}
}

void main() {
  group('AdventureAlbumController Unit Tests (FR-A01)', () {
    final game1 = Game.create(
      id: 'g1',
      title: '遺跡のエコーズ',
      platform: 'Switch',
      playStatus: PlayStatus.playing,
      createdAt: DateTime(2026, 12, 1, 10, 0),
    );
    final game2 = Game.create(
      id: 'g2',
      title: '潮の町と塔の物語',
      platform: 'PS5',
      playStatus: PlayStatus.paused,
      createdAt: DateTime(2026, 12, 2, 10, 0),
    );
    final entry1 = AdventureEntry.create(
      id: 'e1',
      gameId: 'g1',
      playedOn: DateTime(2026, 12, 10),
      comment: '最初の記録',
      now: DateTime(2026, 12, 10, 10, 0),
    );
    final entry2 = AdventureEntry.create(
      id: 'e2',
      gameId: 'g1',
      playedOn: DateTime(2026, 12, 11),
      comment: '最新の記録',
      now: DateTime(2026, 12, 11, 10, 0),
    );

    test(
      'UT-A05: 状態管理・エラー時キャッシュ保持・削除済み判定・gameId.trim正規化・世代競合抑止・clearCacheForGame',
      () async {
        final repo = _ControllableAlbumRepository();
        final controller = AdventureAlbumController(repository: repo);

        // 初期状態
        expect(controller.hasLoadedSummaries, isFalse);
        expect(controller.hasLoadedAlbum('g1'), isFalse);

        // 1. SC-18 正常読み込み → 失敗時キャッシュ保持 → 復旧
        repo.onGetSummaries = () async => [
          GameAlbumSummary(
            game: game1,
            entryCount: 1,
            latestPlayedOn: DateTime(2026, 12, 10),
          ),
        ];
        await controller.loadAlbumSummaries();
        expect(controller.hasLoadedSummaries, isTrue);
        expect(controller.summaries.length, 1);
        expect(controller.summariesErrorMessage, isNull);

        repo.onGetSummaries = () async => throw Exception('SQLITE_BUSY detail');
        await controller.loadAlbumSummaries();
        expect(controller.hasLoadedSummaries, isTrue);
        expect(controller.summaries.length, 1); // キャッシュ保持
        expect(controller.summariesErrorMessage, 'アルバム一覧の取得に失敗しました');
        expect(
          controller.summariesErrorMessage,
          isNot(contains('SQLITE_BUSY')),
        );

        // 1b. SC-18 障害解消後の再試行復旧と世代競合抑止（CR-TMGR-103-02）
        repo.onGetSummaries = () async => [
          GameAlbumSummary(
            game: game1,
            entryCount: 2,
            latestPlayedOn: DateTime(2026, 12, 11),
          ),
          GameAlbumSummary(game: game2, entryCount: 0),
        ];
        await controller.loadAlbumSummaries();
        expect(controller.summariesErrorMessage, isNull);
        expect(controller.summaries.length, 2);

        final sumReq1 = Completer<List<GameAlbumSummary>>();
        final sumReq2 = Completer<List<GameAlbumSummary>>();
        var sumCallCount = 0;
        repo.onGetSummaries = () {
          sumCallCount++;
          return sumCallCount == 1 ? sumReq1.future : sumReq2.future;
        };
        final sumFuture1 = controller.loadAlbumSummaries();
        final sumFuture2 = controller.loadAlbumSummaries();
        expect(sumCallCount, 2);
        expect(controller.isLoadingSummaries, isTrue);

        // 新世代が先行完了し、旧世代の遅延成功応答は破棄される
        sumReq2.complete([GameAlbumSummary(game: game2, entryCount: 0)]);
        await sumFuture2;
        expect(controller.isLoadingSummaries, isFalse);
        expect(controller.summaries.map((s) => s.game.id).toList(), ['g2']);

        sumReq1.complete([GameAlbumSummary(game: game1, entryCount: 1)]);
        await sumFuture1;
        expect(controller.summaries.map((s) => s.game.id).toList(), ['g2']);
        expect(controller.summariesErrorMessage, isNull);

        // 旧世代の失敗が進行中の新世代の loading / error を壊さない
        final sumFail1 = Completer<List<GameAlbumSummary>>();
        final sumPending2 = Completer<List<GameAlbumSummary>>();
        var sumCallCount2 = 0;
        repo.onGetSummaries = () {
          sumCallCount2++;
          return sumCallCount2 == 1 ? sumFail1.future : sumPending2.future;
        };
        final sumFailFuture1 = controller.loadAlbumSummaries();
        final sumPendingFuture2 = controller.loadAlbumSummaries();
        expect(controller.isLoadingSummaries, isTrue);

        sumFail1.completeError(Exception('古い一覧失敗'));
        await sumFailFuture1;
        expect(controller.isLoadingSummaries, isTrue);
        expect(controller.summariesErrorMessage, isNull);

        sumPending2.complete([
          GameAlbumSummary(
            game: game1,
            entryCount: 1,
            latestPlayedOn: DateTime(2026, 12, 10),
          ),
        ]);
        await sumPendingFuture2;
        expect(controller.isLoadingSummaries, isFalse);
        expect(controller.summariesErrorMessage, isNull);
        expect(controller.summaries.map((s) => s.game.id).toList(), ['g1']);

        // 2. SC-07 正常読み込み（前後空白付き gameId の正規化一致）→ 再読込失敗時キャッシュ保持
        repo.onGetGameById = (id) async => id == 'g1' ? game1 : null;
        repo.onGetEntries = (id) async => [entry1];
        await controller.loadAlbumForGame('  g1  ');
        expect(controller.hasLoadedAlbum('g1'), isTrue);
        expect(controller.isGameNotFound('g1'), isFalse);
        expect(controller.gameForAlbum(' g1 ')?.id, 'g1');
        expect(controller.entriesForGame('g1').map((e) => e.id).toList(), [
          'e1',
        ]);

        repo.onGetEntries = (id) async => throw Exception('INTERNAL_STACK');
        await controller.loadAlbumForGame('g1');
        expect(controller.entriesForGame('g1').map((e) => e.id).toList(), [
          'e1',
        ]);
        expect(controller.gameForAlbum('g1')?.id, 'g1');
        expect(controller.albumErrorForGame('g1'), '冒険アルバムの取得に失敗しました');
        expect(
          controller.albumErrorForGame('g1'),
          isNot(contains('INTERNAL_STACK')),
        );

        // 3. 削除済み／未存在ゲーム・空/空白のみ gameId
        expect(controller.isGameNotFound('   '), isTrue);
        expect(controller.hasLoadedAlbum('   '), isTrue);
        await controller.loadAlbumForGame('   ');
        expect(controller.entriesForGame('   '), isEmpty);

        repo.onGetGameById = (id) async => null;
        await controller.loadAlbumForGame('g1');
        expect(controller.isGameNotFound('g1'), isTrue);
        expect(controller.gameForAlbum('g1'), isNull);
        expect(controller.entriesForGame('g1'), isEmpty);
        expect(controller.albumErrorForGame('g1'), isNull);

        // 4. 世代競合抑止（SC-07: 旧世代の遅延正常応答・遅延失敗応答とも最新世代を上書きしない）
        final req1Completer = Completer<List<AdventureEntry>>();
        final req2Completer = Completer<List<AdventureEntry>>();
        var callCount = 0;
        repo.onGetGameById = (id) async => game1;
        repo.onGetEntries = (id) {
          callCount++;
          return callCount == 1 ? req1Completer.future : req2Completer.future;
        };

        final future1 = controller.loadAlbumForGame('g1');
        // future1 が getGameById を通過して getAlbumEntriesByGameId（req1）で待機するまで進める
        await Future<void>.delayed(Duration.zero);
        final future2 = controller.loadAlbumForGame('g1');
        await Future<void>.delayed(Duration.zero);
        expect(callCount, 2);
        expect(controller.isLoadingAlbum('g1'), isTrue);

        // req2 が先に完了
        req2Completer.complete([entry2]);
        await future2;
        expect(controller.isLoadingAlbum('g1'), isFalse);
        expect(controller.entriesForGame('g1').map((e) => e.id).toList(), [
          'e2',
        ]);

        // req1 が後から古いデータで完了しても上書きされない
        req1Completer.complete([entry1]);
        await future1;
        expect(controller.entriesForGame('g1').map((e) => e.id).toList(), [
          'e2',
        ]);
        expect(controller.albumErrorForGame('g1'), isNull);

        // 旧世代が進行中の新世代をエラー・ローディング解除で上書きしないこと
        final failReq1 = Completer<List<AdventureEntry>>();
        final pendingReq2 = Completer<List<AdventureEntry>>();
        var callCount2 = 0;
        repo.onGetEntries = (id) {
          callCount2++;
          return callCount2 == 1 ? failReq1.future : pendingReq2.future;
        };
        final failFuture1 = controller.loadAlbumForGame('g1');
        await Future<void>.delayed(Duration.zero);
        final pendingFuture2 = controller.loadAlbumForGame('g1');
        await Future<void>.delayed(Duration.zero);
        expect(callCount2, 2);
        expect(controller.isLoadingAlbum('g1'), isTrue);

        // 旧世代が失敗しても新世代の loading / error は壊されない
        failReq1.completeError(Exception('古い失敗'));
        await failFuture1;
        expect(controller.isLoadingAlbum('g1'), isTrue);
        expect(controller.albumErrorForGame('g1'), isNull);

        pendingReq2.complete([entry2]);
        await pendingFuture2;
        expect(controller.isLoadingAlbum('g1'), isFalse);
        expect(controller.albumErrorForGame('g1'), isNull);

        // 5. clearCacheForGame は対象ゲームのみ除去し他ゲームキャッシュを維持
        repo.onGetGameById = (id) async => id == 'g2' ? game2 : game1;
        repo.onGetEntries = (id) async => const [];
        await controller.loadAlbumForGame('g2');
        repo.onGetSummaries = () async => [
          GameAlbumSummary(game: game1, entryCount: 1),
          GameAlbumSummary(game: game2, entryCount: 0),
        ];
        await controller.loadAlbumSummaries();

        controller.clearCacheForGame(' g1 ');
        expect(controller.gameForAlbum('g1'), isNull);
        expect(controller.entriesForGame('g1'), isEmpty);
        expect(controller.hasLoadedAlbum('g1'), isFalse);
        expect(controller.gameForAlbum('g2')?.id, 'g2');
        expect(controller.summaries.map((s) => s.game.id).toList(), ['g2']);
      },
    );

    test('UT-A06: resolveMediaFilePath で正当パス解決・パストラバーサル遮断・例外防御を検証する', () async {
      final tempDir = Directory.systemTemp.createTempSync('tmgr103_media_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final sourceFile = File(p.join(tempDir.path, 'source.png'));
      sourceFile.writeAsBytesSync(_validPngBytes);

      final storageRoot = Directory(p.join(tempDir.path, 'managed'))
        ..createSync(recursive: true);
      final storage = LocalMediaStorageService(
        rootDirectoryProvider: () async => storageRoot,
      );
      final imported = await storage.importImage(
        mediaId: 'm-valid-1',
        entryId: 'e-1',
        sourcePath: sourceFile.path,
        sortOrder: 0,
      );

      final repo = _ControllableAlbumRepository();
      final controller = AdventureAlbumController(
        repository: repo,
        mediaStorageService: storage,
      );

      // 正当な管理コピー相対パスは解決される
      final resolved = await controller.resolveMediaFilePath(
        imported.originalPath,
      );
      expect(resolved, isNotNull);
      expect(File(resolved!).existsSync(), isTrue);

      // 欠損ファイル・パストラバーサル・絶対パス・バックスラッシュはいずれも null
      expect(
        await controller.resolveMediaFilePath('media/original/not_exists.png'),
        isNull,
      );
      expect(await controller.resolveMediaFilePath('../secret.png'), isNull);
      expect(await controller.resolveMediaFilePath('/etc/passwd'), isNull);
      expect(
        await controller.resolveMediaFilePath(r'media\original\m-valid-1.png'),
        isNull,
      );

      // シンボリックリンクによる管理領域外脱出も遮断する（SR-TMGR-103-02）
      final outsideSecret = File(p.join(tempDir.path, 'outside_secret.png'));
      outsideSecret.writeAsBytesSync(_validPngBytes);
      final evilLink = Link(
        p.join(storageRoot.path, 'media', 'original', 'evil_link.png'),
      );
      var symlinkCreated = false;
      try {
        evilLink.createSync(outsideSecret.path);
        symlinkCreated = true;
      } on FileSystemException {
        // 非特権 Windows 環境など OS がシンボリックリンク作成を許可しない場合はスキップ
      }
      if (symlinkCreated) {
        expect(
          await controller.resolveMediaFilePath('media/original/evil_link.png'),
          isNull,
        );
      }

      // MediaStorageService 例外時も null を返してクラッシュしない
      final throwingController = AdventureAlbumController(
        repository: repo,
        mediaStorageService: _ThrowingMediaStorageService(),
      );
      expect(
        await throwingController.resolveMediaFilePath(imported.originalPath),
        isNull,
      );
    });

    test(
      'UT-A08: FR-A02 日付別グループ派生キャッシュ・時系列順切替・最新記録日不変性・エラー時保持・clearCacheForGame',
      () async {
        final repo = _ControllableAlbumRepository();
        final controller = AdventureAlbumController(repository: repo);

        final eOld = AdventureEntry.create(
          id: 'e-old',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 20),
          comment: '古い日の記録',
          now: DateTime.utc(2026, 11, 20, 9, 0),
        );
        final eSame1 = AdventureEntry.create(
          id: 'e-same-1',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 22),
          comment: '同日1件目',
          now: DateTime.utc(2026, 11, 22, 9, 0),
        );
        final eSame2 = AdventureEntry.create(
          id: 'e-same-2',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 22),
          comment: '同日2件目',
          now: DateTime.utc(2026, 11, 22, 18, 0),
        );
        final eGame2 = AdventureEntry.create(
          id: 'e-g2-1',
          gameId: 'g2',
          playedOn: DateTime(2026, 11, 22),
          comment: 'ゲーム2の同日記録',
          now: DateTime.utc(2026, 11, 22, 12, 0),
        );

        var entryFetchCount = 0;
        repo.onGetGameById = (id) async =>
            id == 'g1' ? game1 : (id == 'g2' ? game2 : null);
        repo.onGetEntries = (id) async {
          entryFetchCount++;
          if (id == 'g1') {
            return [eSame2, eSame1, eOld];
          }
          if (id == 'g2') {
            return [eGame2];
          }
          return const [];
        };

        // 1. 初期読み込み: 既定 newestFirst、日付降順・無欠落・最新日
        await controller.loadAlbumForGame('g1');
        await controller.loadAlbumForGame('g2');
        expect(entryFetchCount, 2);

        expect(
          controller.timelineOrderForGame('g1'),
          AlbumTimelineOrder.newestFirst,
        );
        expect(
          controller.dateGroupsForGame('g1').map((g) => g.dateKey).toList(),
          ['2026-11-22', '2026-11-20'],
        );
        expect(
          controller
              .dateGroupsForGame('g1')
              .first
              .entries
              .map((e) => e.id)
              .toList(),
          ['e-same-2', 'e-same-1'],
        );
        expect(controller.latestPlayedOnForGame('g1'), DateTime(2026, 11, 22));

        // 2. setTimelineOrder: DB再読込せず昇順切替・最新記録日不変・他ゲーム非影響
        var notifications = 0;
        controller.addListener(() => notifications++);

        controller.setTimelineOrder(' g1 ', AlbumTimelineOrder.oldestFirst);
        expect(entryFetchCount, 2); // DB 再クエリなし
        expect(notifications, 1);
        expect(
          controller.timelineOrderForGame('g1'),
          AlbumTimelineOrder.oldestFirst,
        );
        expect(
          controller.dateGroupsForGame('g1').map((g) => g.dateKey).toList(),
          ['2026-11-20', '2026-11-22'],
        );
        expect(
          controller
              .dateGroupsForGame('g1')
              .last
              .entries
              .map((e) => e.id)
              .toList(),
          ['e-same-1', 'e-same-2'],
        );
        // 並び順を変えても最終記録日は最新日のまま
        expect(controller.latestPlayedOnForGame('g1'), DateTime(2026, 11, 22));
        // 別ゲーム g2 には影響しない
        expect(
          controller.timelineOrderForGame('g2'),
          AlbumTimelineOrder.newestFirst,
        );

        // 3. 同一順序の再指定・空白のみ gameId では通知しない
        controller.setTimelineOrder('g1', AlbumTimelineOrder.oldestFirst);
        controller.setTimelineOrder('   ', AlbumTimelineOrder.oldestFirst);
        expect(notifications, 1);
        expect(
          controller.timelineOrderForGame('   '),
          AlbumTimelineOrder.newestFirst,
        );
        expect(controller.dateGroupsForGame('   '), isEmpty);
        expect(controller.latestPlayedOnForGame('   '), isNull);

        // 4. oldestFirst 選択中に再読込失敗しても既存グループ・並び順・最新日を保持
        repo.onGetEntries = (id) async => throw Exception('DB一時エラー');
        await controller.loadAlbumForGame('g1');
        expect(controller.albumErrorForGame('g1'), '冒険アルバムの取得に失敗しました');
        expect(
          controller.timelineOrderForGame('g1'),
          AlbumTimelineOrder.oldestFirst,
        );
        expect(
          controller.dateGroupsForGame('g1').map((g) => g.dateKey).toList(),
          ['2026-11-20', '2026-11-22'],
        );
        expect(controller.latestPlayedOnForGame('g1'), DateTime(2026, 11, 22));

        // 5. 障害復旧後の再読込では選択中の oldestFirst を維持して最新データで再グループ化
        final eNewer = AdventureEntry.create(
          id: 'e-newer',
          gameId: 'g1',
          playedOn: DateTime(2026, 11, 25),
          comment: '日付変更後の最新記録',
          now: DateTime.utc(2026, 11, 25, 10, 0),
        );
        repo.onGetEntries = (id) async => [eNewer, eSame2, eSame1];
        await controller.loadAlbumForGame('g1');
        expect(controller.albumErrorForGame('g1'), isNull);
        expect(
          controller.timelineOrderForGame('g1'),
          AlbumTimelineOrder.oldestFirst,
        );
        expect(
          controller.dateGroupsForGame('g1').map((g) => g.dateKey).toList(),
          ['2026-11-22', '2026-11-25'],
        );
        expect(controller.latestPlayedOnForGame('g1'), DateTime(2026, 11, 25));

        // 6. clearCacheForGame は対象ゲームの派生状態のみ初期化し他ゲームへ影響しない
        controller.clearCacheForGame('g1');
        expect(controller.dateGroupsForGame('g1'), isEmpty);
        expect(controller.latestPlayedOnForGame('g1'), isNull);
        expect(
          controller.timelineOrderForGame('g1'),
          AlbumTimelineOrder.newestFirst,
        );
        expect(controller.dateGroupsForGame('g2').length, 1);
        expect(controller.latestPlayedOnForGame('g2'), DateTime(2026, 11, 22));

        // 7. 対象ゲーム未存在確定時も g2 の派生状態を安全に除去
        controller.setTimelineOrder('g2', AlbumTimelineOrder.oldestFirst);
        repo.onGetGameById = (id) async => null;
        await controller.loadAlbumForGame('g2');
        expect(controller.isGameNotFound('g2'), isTrue);
        expect(controller.dateGroupsForGame('g2'), isEmpty);
        expect(controller.latestPlayedOnForGame('g2'), isNull);
        expect(
          controller.timelineOrderForGame('g2'),
          AlbumTimelineOrder.newestFirst,
        );
      },
    );
  });
}
