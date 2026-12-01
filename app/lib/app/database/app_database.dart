import 'package:sqflite/sqflite.dart';

/// 端末のアプリ専用SQLiteデータベース（games.db）のスキーマと接続を管理する。
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? databasePath})
    : _factory = factory ?? databaseFactory,
      _databasePath = databasePath;

  /// 現在のスキーマバージョン（v1: games, v2: adventure_entries追加）
  static const int schemaVersion = 2;

  final DatabaseFactory _factory;
  final String? _databasePath;
  Database? _cachedDb;
  Future<Database>? _opening;

  Future<Database> open() {
    final cached = _cachedDb;
    if (cached != null && cached.isOpen) {
      return Future<Database>.value(cached);
    }
    return _openAsync();
  }

  Future<Database> _openAsync() async {
    final opening = _opening ??= _openInternal();
    try {
      final db = await opening;
      _cachedDb = db;
      return db;
    } catch (_) {
      if (identical(_opening, opening)) _opening = null;
      rethrow;
    }
  }

  Future<Database> _openInternal() async {
    final path =
        _databasePath ?? '${await _factory.getDatabasesPath()}/games.db';
    return _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: (db, _) async {
          await _createGamesTable(db);
          await _createAdventureEntriesTable(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await _createAdventureEntriesTable(db);
          }
        },
      ),
    );
  }

  static Future<void> _createGamesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS games (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL CHECK (length(trim(title)) > 0),
        platform TEXT,
        play_status TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_games_created_at ON games(created_at DESC)',
    );
  }

  static Future<void> _createAdventureEntriesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS adventure_entries (
        id TEXT PRIMARY KEY NOT NULL,
        game_id TEXT NOT NULL CHECK (length(trim(game_id)) > 0),
        played_on TEXT NOT NULL CHECK (length(trim(played_on)) > 0),
        comment TEXT,
        next_time_memo TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_adventure_entries_game_played
      ON adventure_entries(game_id, played_on DESC, created_at DESC, id ASC)
    ''');
  }

  Future<void> close() async {
    final opening = _opening;
    _cachedDb = null;
    _opening = null;
    if (opening != null) {
      await (await opening).close();
    }
  }
}
