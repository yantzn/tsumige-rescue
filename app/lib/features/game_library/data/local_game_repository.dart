import 'package:sqflite/sqflite.dart';

import '../domain/game.dart';
import '../domain/game_repository.dart';

/// 端末のアプリ専用SQLite領域に登録データを保存する。
class LocalGameRepository implements GameRepository {
  LocalGameRepository({DatabaseFactory? factory, String? databasePath})
    : _factory = factory ?? databaseFactory,
      _databasePath = databasePath;

  final DatabaseFactory _factory;
  final String? _databasePath;
  Future<Database>? _opening;

  Future<Database> _open() async {
    final path =
        _databasePath ?? '${await _factory.getDatabasesPath()}/games.db';
    return _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE games (
              id TEXT PRIMARY KEY NOT NULL,
              title TEXT NOT NULL CHECK (length(trim(title)) > 0),
              platform TEXT,
              play_status TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_games_created_at ON games(created_at DESC)',
          );
        },
      ),
    );
  }

  Future<Database> get _database async {
    final opening = _opening ??= _open();
    try {
      return await opening;
    } catch (_) {
      if (identical(_opening, opening)) _opening = null;
      rethrow;
    }
  }

  @override
  Future<List<Game>> getGames() async {
    final db = await _database;
    final rows = await db.query('games', orderBy: 'created_at DESC');
    return rows.map(Game.fromMap).toList();
  }

  @override
  Future<Game?> getGameById(String id) async {
    final db = await _database;
    final rows = await db.query('games', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Game.fromMap(rows.single);
  }

  @override
  Future<void> saveGame(Game game) async {
    final db = await _database;
    await db.transaction((transaction) async {
      await transaction.insert('games', game.toMap());
    });
  }

  @override
  Future<void> updateGame(Game game) async {
    final db = await _database;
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
    final db = await _database;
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
    final opening = _opening;
    if (opening != null) await (await opening).close();
    _opening = null;
  }
}
