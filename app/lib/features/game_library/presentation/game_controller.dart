import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../domain/game.dart';
import '../domain/game_related_record_gateway.dart';
import '../domain/game_repository.dart';

/// ゲーム棚・登録・詳細の画面状態管理
class GameController extends ChangeNotifier {
  GameController({
    required GameRepository repository,
    GameRelatedRecordGateway? relatedRecordGateway,
  }) : _repository = repository,
       _relatedRecordGateway =
           relatedRecordGateway ?? const NoopGameRelatedRecordGateway();

  final GameRepository _repository;
  final GameRelatedRecordGateway _relatedRecordGateway;

  List<Game> _games = [];
  String _searchQuery = '';
  bool _isLoading = false;
  String? _errorMessage;
  String? _loadErrorMessage;

  List<Game> get games => _games;
  String get searchQuery => _searchQuery;
  bool get isSearching => _searchQuery.trim().isNotEmpty;
  List<Game> get filteredGames {
    if (!isSearching) {
      return List<Game>.unmodifiable(_games);
    }
    return List<Game>.unmodifiable(
      _games.where((game) => game.matchesTitleQuery(_searchQuery)),
    );
  }

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get loadErrorMessage => _loadErrorMessage;

  /// タイトル検索クエリを更新する
  void updateSearchQuery(String query) {
    if (_searchQuery == query) {
      return;
    }
    _searchQuery = query;
    notifyListeners();
  }

  /// タイトル検索クエリを解除して全件一覧へ戻す
  void clearSearchQuery() {
    if (_searchQuery.isEmpty) {
      return;
    }
    _searchQuery = '';
    notifyListeners();
  }

  /// 一覧から指定IDのゲームを取得する
  Game? findGameById(String id) {
    for (final game in _games) {
      if (game.id == id) {
        return game;
      }
    }
    return null;
  }

  /// ゲーム一覧を読み込む
  Future<void> loadGames() async {
    _isLoading = true;
    _errorMessage = null;
    _loadErrorMessage = null;
    notifyListeners();

    try {
      _games = await _repository.getGames();
    } catch (e) {
      _loadErrorMessage = 'ゲーム一覧の取得に失敗しました';
      _errorMessage = _loadErrorMessage;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// ゲームを手動登録する
  Future<Game?> registerGame({
    required String title,
    String? platform,
    PlayStatus playStatus = PlayStatus.notStarted,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      _errorMessage = 'タイトルを入力してください';
      notifyListeners();
      return null;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final id = const Uuid().v4();
      final newGame = Game.create(
        id: id,
        title: trimmedTitle,
        platform: platform,
        playStatus: playStatus,
      );

      await _repository.saveGame(newGame);
      _games = await _repository.getGames();
      _loadErrorMessage = null;
      return newGame;
    } catch (e) {
      _errorMessage = 'ゲームの保存に失敗しました';
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 既存ゲーム情報を更新する
  Future<Game?> updateGame({
    required Game original,
    required String title,
    String? platform,
    required PlayStatus playStatus,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      _errorMessage = 'タイトルを入力してください';
      notifyListeners();
      return null;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final updatedGame = original.copyWithUpdate(
        title: trimmedTitle,
        platform: platform,
        playStatus: playStatus,
      );

      await _repository.updateGame(updatedGame);
      _games = await _repository.getGames();
      _loadErrorMessage = null;
      return updatedGame;
    } catch (e) {
      _errorMessage = 'ゲームの更新に失敗しました';
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 削除確認前に対象ゲームの関連記録件数を取得する
  Future<int?> getRelatedRecordCount(String gameId) async {
    _errorMessage = null;
    try {
      return await _relatedRecordGateway.countRelatedRecords(gameId);
    } catch (_) {
      _errorMessage = '関連記録の確認に失敗しました';
      notifyListeners();
      return null;
    }
  }

  /// 対象ゲームと関連記録を段階的に削除する（ON DELETE CASCADE 不使用）
  Future<bool> deleteGame(String id) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final existing = await _repository.getGameById(id);
      if (existing == null) {
        throw StateError('削除対象のゲームが見つかりません: $id');
      }

      await _relatedRecordGateway.deleteRelatedRecords(id);
      await _repository.deleteGame(id);
      _games = await _repository.getGames();
      _loadErrorMessage = null;
      return true;
    } catch (_) {
      _errorMessage = 'ゲームの削除に失敗しました';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
