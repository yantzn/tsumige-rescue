import 'package:flutter/foundation.dart';

import '../../adventure_record/domain/adventure_entry.dart';
import '../../adventure_record/domain/media_storage_service.dart';
import '../../game_library/domain/game.dart';
import '../domain/adventure_album_repository.dart';
import '../domain/game_album_summary.dart';

/// ゲーム別冒険アルバム（SC-07）およびアルバム一覧（SC-18）の画面状態管理。
/// 読み取り専用でゲームID単位キャッシュ・世代競合抑止・パス解決委譲を行う。
class AdventureAlbumController extends ChangeNotifier {
  AdventureAlbumController({
    required AdventureAlbumRepository repository,
    MediaStorageService? mediaStorageService,
  }) : _repository = repository,
       _mediaStorageService = mediaStorageService;

  final AdventureAlbumRepository _repository;
  final MediaStorageService? _mediaStorageService;

  List<GameAlbumSummary> _summaries = const [];
  bool _isLoadingSummaries = false;
  bool _hasLoadedSummaries = false;
  String? _summariesErrorMessage;
  int _summaryLoadGeneration = 0;

  final Map<String, Game> _gamesById = {};
  final Map<String, List<AdventureEntry>> _entriesByGameId = {};
  final Set<String> _loadingGameIds = {};
  final Set<String> _loadedGameIds = {};
  final Set<String> _notFoundGameIds = {};
  final Map<String, String?> _albumErrorsByGameId = {};
  final Map<String, int> _albumLoadGenerationByGameId = {};

  List<GameAlbumSummary> get summaries =>
      List<GameAlbumSummary>.unmodifiable(_summaries);

  bool get isLoadingSummaries => _isLoadingSummaries;

  bool get hasLoadedSummaries => _hasLoadedSummaries;

  String? get summariesErrorMessage => _summariesErrorMessage;

  Game? gameForAlbum(String gameId) {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) return null;
    return _gamesById[normalizedId];
  }

  List<AdventureEntry> entriesForGame(String gameId) {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) return const [];
    final list = _entriesByGameId[normalizedId];
    return list == null ? const [] : List<AdventureEntry>.unmodifiable(list);
  }

  bool isLoadingAlbum(String gameId) {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) return false;
    return _loadingGameIds.contains(normalizedId);
  }

  bool hasLoadedAlbum(String gameId) {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) return true;
    return _loadedGameIds.contains(normalizedId);
  }

  bool isGameNotFound(String gameId) {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) return true;
    return _notFoundGameIds.contains(normalizedId);
  }

  String? albumErrorForGame(String gameId) {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) return null;
    return _albumErrorsByGameId[normalizedId];
  }

  /// SC-18 ゲーム別アルバム一覧を読み込む（失敗時は既存キャッシュを保持し、旧世代応答を破棄）
  Future<void> loadAlbumSummaries() async {
    final generation = ++_summaryLoadGeneration;
    _isLoadingSummaries = true;
    _summariesErrorMessage = null;
    notifyListeners();

    try {
      final result = await _repository.getGameAlbumSummaries();
      if (generation != _summaryLoadGeneration) {
        return;
      }
      _summaries = result;
      _summariesErrorMessage = null;
      _hasLoadedSummaries = true;
    } catch (_) {
      if (generation != _summaryLoadGeneration) {
        return;
      }
      _summariesErrorMessage = 'アルバム一覧の取得に失敗しました';
      _hasLoadedSummaries = true;
    } finally {
      if (generation == _summaryLoadGeneration) {
        _isLoadingSummaries = false;
        notifyListeners();
      }
    }
  }

  /// SC-07 指定ゲームの冒険アルバムを読み込む（存在確認＋対象ゲーム記録取得、失敗時キャッシュ保持、旧世代破棄）
  Future<void> loadAlbumForGame(String gameId) async {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) {
      notifyListeners();
      return;
    }

    final generation = (_albumLoadGenerationByGameId[normalizedId] ?? 0) + 1;
    _albumLoadGenerationByGameId[normalizedId] = generation;
    _loadingGameIds.add(normalizedId);
    _albumErrorsByGameId[normalizedId] = null;
    notifyListeners();

    try {
      final game = await _repository.getGameById(normalizedId);
      if (generation != _albumLoadGenerationByGameId[normalizedId]) {
        return;
      }
      if (game == null) {
        _notFoundGameIds.add(normalizedId);
        _gamesById.remove(normalizedId);
        _entriesByGameId.remove(normalizedId);
        _albumErrorsByGameId[normalizedId] = null;
        _loadedGameIds.add(normalizedId);
        return;
      }

      final entries = await _repository.getAlbumEntriesByGameId(normalizedId);
      if (generation != _albumLoadGenerationByGameId[normalizedId]) {
        return;
      }
      _notFoundGameIds.remove(normalizedId);
      _gamesById[normalizedId] = game;
      _entriesByGameId[normalizedId] = entries;
      _albumErrorsByGameId[normalizedId] = null;
      _loadedGameIds.add(normalizedId);
    } catch (_) {
      if (generation != _albumLoadGenerationByGameId[normalizedId]) {
        return;
      }
      _albumErrorsByGameId[normalizedId] = '冒険アルバムの取得に失敗しました';
      _loadedGameIds.add(normalizedId);
    } finally {
      if (generation == _albumLoadGenerationByGameId[normalizedId]) {
        _loadingGameIds.remove(normalizedId);
        notifyListeners();
      }
    }
  }

  /// アプリ管理領域内の相対パスを表示用の安全な絶対ファイルパスへ解決する
  Future<String?> resolveMediaFilePath(String relativePath) async {
    final storage = _mediaStorageService;
    if (storage == null) {
      return null;
    }
    try {
      return await storage.resolveManagedFilePath(relativePath);
    } catch (_) {
      return null;
    }
  }

  /// ゲーム削除時などに該当ゲームのキャッシュ・一覧要素を安全に除去する
  void clearCacheForGame(String gameId) {
    final normalizedId = gameId.trim();
    if (normalizedId.isEmpty) {
      return;
    }
    _albumLoadGenerationByGameId[normalizedId] =
        (_albumLoadGenerationByGameId[normalizedId] ?? 0) + 1;
    final removedGame = _gamesById.remove(normalizedId);
    final removedEntries = _entriesByGameId.remove(normalizedId);
    final removedLoading = _loadingGameIds.remove(normalizedId);
    final removedLoaded = _loadedGameIds.remove(normalizedId);
    final removedNotFound = _notFoundGameIds.remove(normalizedId);
    final removedError = _albumErrorsByGameId.remove(normalizedId);

    final filteredSummaries = _summaries
        .where((summary) => summary.game.id != normalizedId)
        .toList();
    final removedFromSummaries = filteredSummaries.length != _summaries.length;
    if (removedFromSummaries) {
      _summaries = filteredSummaries;
    }

    if (removedGame != null ||
        removedEntries != null ||
        removedLoading ||
        removedLoaded ||
        removedNotFound ||
        removedError != null ||
        removedFromSummaries) {
      notifyListeners();
    }
  }
}
