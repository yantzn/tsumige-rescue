import 'package:sqflite/sqflite.dart';

import '../../../app/database/app_database.dart';
import '../../adventure_record/domain/adventure_entry.dart';
import '../../adventure_record/domain/media_asset.dart';
import '../../game_library/domain/game.dart';
import '../domain/adventure_album_repository.dart';
import '../domain/game_album_summary.dart';

/// SQLite（games / adventure_entries / media_assets）から
/// ゲーム別アルバム一覧と対象ゲームの冒険記録を読み取り専用で取得する実装。
class LocalAdventureAlbumRepository implements AdventureAlbumRepository {
  LocalAdventureAlbumRepository({
    AppDatabase? database,
    DatabaseFactory? factory,
    String? databasePath,
  }) : _database =
           database ??
           AppDatabase(factory: factory, databasePath: databasePath),
       _ownsDatabase = database == null;

  final AppDatabase _database;
  final bool _ownsDatabase;

  Future<Database> get _db => _database.open();

  @override
  Future<List<GameAlbumSummary>> getGameAlbumSummaries() async {
    final db = await _db;
    final gameRows = await db.query(
      'games',
      orderBy: 'created_at DESC, id ASC',
    );
    if (gameRows.isEmpty) {
      return const [];
    }

    final aggregateRows = await db.rawQuery('''
      SELECT
        game_id,
        COUNT(*) AS entry_count,
        MAX(played_on) AS latest_played_on
      FROM adventure_entries
      GROUP BY game_id
    ''');

    final countByGameId = <String, int>{};
    final latestDateByGameId = <String, DateTime>{};
    for (final row in aggregateRows) {
      final gameId = row['game_id'] as String?;
      if (gameId == null || gameId.isEmpty) continue;
      final rawCount = row['entry_count'];
      final count = rawCount is int
          ? rawCount
          : int.tryParse(rawCount?.toString() ?? '0') ?? 0;
      countByGameId[gameId] = count;

      final latestRaw = row['latest_played_on'] as String?;
      if (latestRaw != null && latestRaw.trim().isNotEmpty) {
        latestDateByGameId[gameId] = AdventureEntry.parseIsoDate(latestRaw);
      }
    }

    final coverMediaRows = await db.rawQuery('''
      SELECT
        e.game_id AS album_game_id,
        m.id,
        m.entry_id,
        m.original_path,
        m.thumbnail_path,
        m.mime_type,
        m.file_size_bytes,
        m.width,
        m.height,
        m.sort_order,
        m.created_at
      FROM media_assets m
      INNER JOIN adventure_entries e ON e.id = m.entry_id
      ORDER BY
        e.played_on DESC,
        e.created_at DESC,
        e.id ASC,
        m.sort_order ASC,
        m.id ASC
    ''');

    final coverByGameId = <String, MediaAsset>{};
    for (final row in coverMediaRows) {
      final gameId = row['album_game_id'] as String?;
      if (gameId == null || gameId.isEmpty) continue;
      coverByGameId.putIfAbsent(gameId, () => MediaAsset.fromMap(row));
    }

    return gameRows.map((row) {
      final game = Game.fromMap(row);
      return GameAlbumSummary(
        game: game,
        entryCount: countByGameId[game.id] ?? 0,
        latestPlayedOn: latestDateByGameId[game.id],
        coverMediaAsset: coverByGameId[game.id],
      );
    }).toList();
  }

  @override
  Future<Game?> getGameById(String gameId) async {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) {
      throw ArgumentError('対象ゲームIDは必須です');
    }
    final db = await _db;
    final rows = await db.query(
      'games',
      where: 'id = ?',
      whereArgs: [normalizedId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Game.fromMap(rows.first);
  }

  @override
  Future<List<AdventureEntry>> getAlbumEntriesByGameId(String gameId) async {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) {
      throw ArgumentError('対象ゲームIDは必須です');
    }
    final db = await _db;
    final entryRows = await db.query(
      'adventure_entries',
      where: 'game_id = ?',
      whereArgs: [normalizedId],
      orderBy: 'played_on DESC, created_at DESC, id ASC',
    );
    if (entryRows.isEmpty) {
      return const [];
    }

    final mediaRows = await db.rawQuery(
      '''
      SELECT
        m.id,
        m.entry_id,
        m.original_path,
        m.thumbnail_path,
        m.mime_type,
        m.file_size_bytes,
        m.width,
        m.height,
        m.sort_order,
        m.created_at
      FROM media_assets m
      INNER JOIN adventure_entries e ON e.id = m.entry_id
      WHERE e.game_id = ?
      ORDER BY m.entry_id ASC, m.sort_order ASC, m.id ASC
      ''',
      [normalizedId],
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

  Future<void> close() async {
    if (_ownsDatabase) {
      await _database.close();
    }
  }
}
