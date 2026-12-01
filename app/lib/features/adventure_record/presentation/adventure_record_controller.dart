import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/adventure_entry.dart';
import '../domain/adventure_entry_repository.dart';

/// 冒険記録の画面状態管理（ゲームID単位キャッシュ・作成・読み込み）
class AdventureRecordController extends ChangeNotifier {
  AdventureRecordController({required AdventureEntryRepository repository})
    : _repository = repository;

  final AdventureEntryRepository _repository;

  final Map<String, List<AdventureEntry>> _entriesByGameId = {};
  final Set<String> _loadingGameIds = {};
  final Map<String, String?> _loadErrorsByGameId = {};
  bool _isSaving = false;
  String? _saveErrorMessage;

  List<AdventureEntry> entriesForGame(String gameId) {
    final list = _entriesByGameId[gameId];
    return list == null ? const [] : List<AdventureEntry>.unmodifiable(list);
  }

  bool isLoadingGame(String gameId) => _loadingGameIds.contains(gameId);

  String? loadErrorForGame(String gameId) => _loadErrorsByGameId[gameId];

  bool get isSaving => _isSaving;

  String? get saveErrorMessage => _saveErrorMessage;

  /// 指定ゲームの冒険記録一覧を読み込む（失敗時は既存キャッシュを保持）
  Future<void> loadEntriesForGame(String gameId) async {
    _loadingGameIds.add(gameId);
    _loadErrorsByGameId[gameId] = null;
    notifyListeners();

    try {
      final entries = await _repository.getEntriesByGameId(gameId);
      _entriesByGameId[gameId] = entries;
      _loadErrorsByGameId[gameId] = null;
    } catch (_) {
      _loadErrorsByGameId[gameId] = '冒険記録の取得に失敗しました';
    } finally {
      _loadingGameIds.remove(gameId);
      notifyListeners();
    }
  }

  /// 指定ゲームに紐付く冒険記録を新規作成する
  Future<AdventureEntry?> createEntry({
    required String gameId,
    required DateTime playedOn,
    String? comment,
    String? nextTimeMemo,
  }) async {
    if (_isSaving) {
      return null;
    }

    final trimmedGameId = gameId.trim();
    if (trimmedGameId.isEmpty) {
      _saveErrorMessage = '対象のゲームが指定されていません';
      notifyListeners();
      return null;
    }

    _isSaving = true;
    _saveErrorMessage = null;
    notifyListeners();

    try {
      final entry = AdventureEntry.create(
        id: const Uuid().v4(),
        gameId: trimmedGameId,
        playedOn: playedOn,
        comment: comment,
        nextTimeMemo: nextTimeMemo,
      );
      await _repository.saveEntry(entry);
      try {
        final updated = await _repository.getEntriesByGameId(trimmedGameId);
        _entriesByGameId[trimmedGameId] = updated;
        _loadErrorsByGameId[trimmedGameId] = null;
      } catch (_) {
        final current = List<AdventureEntry>.from(
          _entriesByGameId[trimmedGameId] ?? const [],
        )..add(entry);
        current.sort((a, b) {
          final dateCmp = b.playedOn.compareTo(a.playedOn);
          if (dateCmp != 0) return dateCmp;
          final createdCmp = b.createdAt.compareTo(a.createdAt);
          if (createdCmp != 0) return createdCmp;
          return a.id.compareTo(b.id);
        });
        _entriesByGameId[trimmedGameId] = current;
        _loadErrorsByGameId[trimmedGameId] = '冒険記録の取得に失敗しました';
      }
      return entry;
    } on StateError {
      _saveErrorMessage = '対象のゲームが見つからないため保存できませんでした';
      return null;
    } catch (_) {
      _saveErrorMessage = '冒険記録の保存に失敗しました';
      return null;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// ゲーム削除時などに該当ゲームのメモリキャッシュを除去する
  void clearEntriesForGame(String gameId) {
    final removedEntries = _entriesByGameId.remove(gameId);
    final removedError = _loadErrorsByGameId.remove(gameId);
    if (removedEntries != null || removedError != null) {
      notifyListeners();
    }
  }
}
