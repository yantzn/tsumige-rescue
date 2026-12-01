import 'package:sqflite/sqflite.dart';

import '../../../app/database/app_database.dart';
import '../domain/game.dart';
import '../domain/game_repository.dart';

/// 端末のアプリ専用SQLite領域に登録データを保存する。
class LocalGameRepository implements GameRepository {
  LocalGameRepository({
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
  Future<List<Game>> getGames() async {
    final db = await _db;
    final rows = await db.query('games', orderBy: 'created_at DESC');
    return rows.map(Game.fromMap).toList();
  }

  @override
  Future<Game?> getGameById(String id) async {
    final db = await _db;
    final rows = await db.query('games', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Game.fromMap(rows.single);
  }

  @override
  Future<void> saveGame(Game game) async {
    final db = await _db;
    await db.transaction((transaction) async {
      await transaction.insert('games', game.toMap());
    });
  }

  @override
  Future<void> updateGame(Game game) async {
    final db = await _db;
    await db.transaction((transaction) async {
      final updatedCount = await transaction.update(
        'games',
        {
          'title': game.title,
          'platform': game.platform,
          'play_status': game.playStatus.name,
          'updated_at': game.updatedAt.millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [game.id],
      );
      if (updatedCount == 0) {
        throw StateError('更新対象のゲームが見つかりません: ${game.id}');
      }
    });
  }

  @override
  Future<void> deleteGame(String id) async {
    final db = await _db;
    await db.transaction((transaction) async {
      final deletedCount = await transaction.delete(
        'games',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deletedCount == 0) {
        throw StateError('削除対象のゲームが見つかりません: $id');
      }
    });
  }

  Future<void> close() async {
    if (_ownsDatabase) {
      await _database.close();
    }
  }
}
