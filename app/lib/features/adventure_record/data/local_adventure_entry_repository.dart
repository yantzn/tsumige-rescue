import 'package:sqflite/sqflite.dart';

import '../../../app/database/app_database.dart';
import '../../game_library/domain/game_related_record_gateway.dart';
import '../domain/adventure_entry.dart';
import '../domain/adventure_entry_repository.dart';
import '../domain/media_asset.dart';
import '../domain/media_storage_service.dart';

/// SQLite（adventure_entries / media_assets）へ冒険記録と画像参照を保存・参照する実装。
/// GameRelatedRecordGateway を兼ねて FR-G05 の段階的削除と連携する。
class LocalAdventureEntryRepository
    implements AdventureEntryRepository, GameRelatedRecordGateway {
  LocalAdventureEntryRepository({
    AppDatabase? database,
    DatabaseFactory? factory,
    String? databasePath,
    MediaStorageService? mediaStorageService,
  }) : _database =
           database ??
           AppDatabase(factory: factory, databasePath: databasePath),
       _ownsDatabase = database == null,
       _mediaStorageService = mediaStorageService;

  final AppDatabase _database;
  final bool _ownsDatabase;
  final MediaStorageService? _mediaStorageService;

  Future<Database> get _db => _database.open();

  @override
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) async {
    final db = await _db;
    final entryRows = await db.query(
      'adventure_entries',
      where: 'game_id = ?',
      whereArgs: [gameId],
      orderBy: 'played_on DESC, created_at DESC, id ASC',
    );
    if (entryRows.isEmpty) {
      return const [];
    }

    final mediaRows = await db.rawQuery(
      '''
      SELECT m.*
      FROM media_assets m
      INNER JOIN adventure_entries e ON e.id = m.entry_id
      WHERE e.game_id = ?
      ORDER BY m.entry_id ASC, m.sort_order ASC, m.id ASC
      ''',
      [gameId],
    );

    final mediaByEntryId = <String, List<MediaAsset>>{};
    for (final row in mediaRows) {
      final asset = MediaAsset.fromMap(row);
      mediaByEntryId
          .putIfAbsent(asset.entryId, () => <MediaAsset>[])
          .add(asset);
    }

    return entryRows.map((row) {
      final entryId = row['id'] as String;
      return AdventureEntry.fromMap(
        row,
        mediaAssets: mediaByEntryId[entryId] ?? const [],
      );
    }).toList();
  }

  @override
  Future<AdventureEntry?> getLatestEntryWithNextTimeMemo(String gameId) async {
    final db = await _db;
    final entryRows = await db.query(
      'adventure_entries',
      where: 'game_id = ? AND next_time_memo IS NOT NULL',
      whereArgs: [gameId],
      orderBy: 'played_on DESC, created_at DESC, id ASC',
    );
    for (final row in entryRows) {
      final candidate = AdventureEntry.fromMap(row);
      if (!candidate.hasNextTimeMemo) {
        continue;
      }
      final mediaRows = await db.query(
        'media_assets',
        where: 'entry_id = ?',
        whereArgs: [candidate.id],
        orderBy: 'sort_order ASC, id ASC',
      );
      final mediaAssets = mediaRows.map(MediaAsset.fromMap).toList();
      return candidate.copyWith(mediaAssets: mediaAssets);
    }
    return null;
  }

  @override
  Future<void> saveEntry(AdventureEntry entry) async {
    final db = await _db;
    await db.transaction((transaction) async {
      final games = await transaction.query(
        'games',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [entry.gameId],
      );
      if (games.isEmpty) {
        throw StateError('対象のゲームが見つかりません: ${entry.gameId}');
      }
      await transaction.insert('adventure_entries', entry.toMap());
      for (final asset in entry.mediaAssets) {
        if (asset.entryId != entry.id) {
          throw ArgumentError('画像の紐付け先冒険記録IDが一致しません');
        }
        await transaction.insert('media_assets', asset.toMap());
      }
    });
  }

  @override
  Future<void> updateEntry(AdventureEntry entry) async {
    final db = await _db;
    await db.transaction((transaction) async {
      final existing = await transaction.query(
        'adventure_entries',
        columns: ['id'],
        where: 'id = ? AND game_id = ?',
        whereArgs: [entry.id, entry.gameId],
      );
      if (existing.isEmpty) {
        throw StateError('対象の冒険記録が見つかりません: ${entry.id}');
      }
      await transaction.update(
        'adventure_entries',
        {
          'played_on': AdventureEntry.formatIsoDate(entry.playedOn),
          'comment': entry.comment,
          'next_time_memo': entry.nextTimeMemo,
          'updated_at': entry.updatedAt.millisecondsSinceEpoch,
        },
        where: 'id = ? AND game_id = ?',
        whereArgs: [entry.id, entry.gameId],
      );
      await transaction.delete(
        'media_assets',
        where: 'entry_id = ?',
        whereArgs: [entry.id],
      );
      for (final asset in entry.mediaAssets) {
        if (asset.entryId != entry.id) {
          throw ArgumentError('画像の紐付け先冒険記録IDが一致しません');
        }
        await transaction.insert('media_assets', asset.toMap());
      }
    });
  }

  @override
  Future<void> updateEntryDate({
    required String entryId,
    required DateTime playedOn,
    required DateTime updatedAt,
  }) async {
    final trimmedId = entryId.trim();
    if (trimmedId.isEmpty) {
      throw ArgumentError('冒険記録IDは必須です');
    }
    final db = await _db;
    final isoDate = AdventureEntry.formatIsoDate(playedOn);
    final updatedAtMs = updatedAt.millisecondsSinceEpoch;
    await db.transaction((transaction) async {
      final updatedCount = await transaction.update(
        'adventure_entries',
        {'played_on': isoDate, 'updated_at': updatedAtMs},
        where: 'id = ?',
        whereArgs: [trimmedId],
      );
      if (updatedCount == 0) {
        throw StateError('対象の冒険記録が見つかりません: $trimmedId');
      }
    });
  }

  @override
  Future<void> deleteEntry({
    required String gameId,
    required String entryId,
  }) async {
    final trimmedGameId = gameId.trim();
    final trimmedEntryId = entryId.trim();
    if (trimmedGameId.isEmpty) {
      throw ArgumentError('対象ゲームIDは必須です');
    }
    if (trimmedEntryId.isEmpty) {
      throw ArgumentError('冒険記録IDは必須です');
    }
    final db = await _db;
    final managedPathsToDelete = <String>[];
    await db.transaction((transaction) async {
      final existing = await transaction.query(
        'adventure_entries',
        columns: ['id'],
        where: 'id = ? AND game_id = ?',
        whereArgs: [trimmedEntryId, trimmedGameId],
      );
      if (existing.isEmpty) {
        throw StateError('対象の冒険記録が見つかりません: $trimmedEntryId');
      }
      final mediaRows = await transaction.query(
        'media_assets',
        columns: ['original_path', 'thumbnail_path'],
        where: 'entry_id = ?',
        whereArgs: [trimmedEntryId],
      );
      for (final row in mediaRows) {
        final originalPath = row['original_path'] as String?;
        if (originalPath != null && originalPath.isNotEmpty) {
          managedPathsToDelete.add(originalPath);
        }
        final thumbnailPath = row['thumbnail_path'] as String?;
        if (thumbnailPath != null && thumbnailPath.isNotEmpty) {
          managedPathsToDelete.add(thumbnailPath);
        }
      }
      await transaction.delete(
        'media_assets',
        where: 'entry_id = ?',
        whereArgs: [trimmedEntryId],
      );
      await transaction.delete(
        'adventure_entries',
        where: 'id = ? AND game_id = ?',
        whereArgs: [trimmedEntryId, trimmedGameId],
      );
    });

    if (managedPathsToDelete.isNotEmpty) {
      try {
        await _mediaStorageService?.deleteManagedFiles(managedPathsToDelete);
      } catch (_) {
        // DB 削除コミット済みのため、管理コピー削除例外で呼び出し元を失敗扱いにしない
      }
    }
  }

  @override
  Future<int> countEntriesByGameId(String gameId) async {
    final db = await _db;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM adventure_entries WHERE game_id = ?',
      [gameId],
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  @override
  Future<void> deleteEntriesByGameId(String gameId) async {
    final db = await _db;
    final managedPathsToDelete = <String>[];
    await db.transaction((transaction) async {
      final mediaRows = await transaction.rawQuery(
        '''
        SELECT m.original_path, m.thumbnail_path
        FROM media_assets m
        INNER JOIN adventure_entries e ON e.id = m.entry_id
        WHERE e.game_id = ?
        ''',
        [gameId],
      );
      for (final row in mediaRows) {
        final originalPath = row['original_path'] as String?;
        if (originalPath != null && originalPath.isNotEmpty) {
          managedPathsToDelete.add(originalPath);
        }
        final thumbnailPath = row['thumbnail_path'] as String?;
        if (thumbnailPath != null && thumbnailPath.isNotEmpty) {
          managedPathsToDelete.add(thumbnailPath);
        }
      }
      await transaction.rawDelete(
        '''
        DELETE FROM media_assets
        WHERE entry_id IN (
          SELECT id FROM adventure_entries WHERE game_id = ?
        )
        ''',
        [gameId],
      );
      await transaction.delete(
        'adventure_entries',
        where: 'game_id = ?',
        whereArgs: [gameId],
      );
    });

    if (managedPathsToDelete.isNotEmpty) {
      await _mediaStorageService?.deleteManagedFiles(managedPathsToDelete);
    }
  }

  @override
  Future<int> countRelatedRecords(String gameId) =>
      countEntriesByGameId(gameId);

  @override
  Future<void> deleteRelatedRecords(String gameId) =>
      deleteEntriesByGameId(gameId);

  Future<void> close() async {
    if (_ownsDatabase) {
      await _database.close();
    }
  }
}
