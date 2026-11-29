import 'dart:convert';
import 'dart:io';
import '../domain/game.dart';
import '../domain/game_repository.dart';

/// ローカル永続化ゲームリポジトリ
/// ファイル指定時はローカルストレージへ永続化し、未指定時はインメモリで動作する
class LocalGameRepository implements GameRepository {
  LocalGameRepository({File? storageFile}) : _storageFile = storageFile;

  final File? _storageFile;
  final Map<String, Game> _cache = {};
  bool _isInitialized = false;

  Future<void> _ensureInitialized() async {
    if (_isInitialized) return;
    if (_storageFile != null && await _storageFile.exists()) {
      try {
        final content = await _storageFile.readAsString();
        if (content.trim().isNotEmpty) {
          final List<dynamic> list = json.decode(content) as List<dynamic>;
          for (final item in list) {
            final game = Game.fromMap(item as Map<String, dynamic>);
            _cache[game.id] = game;
          }
        }
      } catch (e) {
        // 読み込み失敗時は既存キャッシュを維持し、ファイル破損時もクラッシュを避ける
      }
    }
    _isInitialized = true;
  }

  Future<void> _persist() async {
    if (_storageFile == null) return;
    final list = _cache.values.map((game) => game.toMap()).toList();
    final jsonString = json.encode(list);
    await _storageFile.writeAsString(jsonString, flush: true);
  }

  @override
  Future<List<Game>> getGames() async {
    await _ensureInitialized();
    final games = _cache.values.toList();
    // 作成日時の降順
    games.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return games;
  }

  @override
  Future<Game?> getGameById(String id) async {
    await _ensureInitialized();
    return _cache[id];
  }

  @override
  Future<void> saveGame(Game game) async {
    await _ensureInitialized();
    _cache[game.id] = game;
    await _persist();
  }
}
