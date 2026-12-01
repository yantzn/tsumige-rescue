import 'package:sqflite/sqflite.dart';

import '../../../app/database/app_database.dart';
import '../../game_library/domain/game_related_record_gateway.dart';
import '../domain/adventure_entry.dart';
import '../domain/adventure_entry_repository.dart';

/// SQLite（adventure_entries）へ冒険記録を保存・参照するリポジトリ実装。
/// GameRelatedRecordGateway を兼ねて FR-G05 の段階的削除と連携する。
class LocalAdventureEntryRepository
    implements AdventureEntryRepository, GameRelatedRecordGateway {
  LocalAdventureEntryRepository({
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
  Future<List<AdventureEntry>> getEntriesByGameId(String gameId) async {
    final db = await _db;
    final rows = await db.query(
      'adventure_entries',
      where: 'game_id = ?',
      whereArgs: [gameId],
      orderBy: 'played_on DESC, created_at DESC, id ASC',
    );
    return rows.map(AdventureEntry.fromMap).toList();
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
    });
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
    await db.transaction((transaction) async {
      await transaction.delete(
        'adventure_entries',
        where: 'game_id = ?',
        whereArgs: [gameId],
      );
    });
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
