import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/adventure_entry.dart';
import '../domain/adventure_entry_repository.dart';
import '../domain/adventure_image_picker.dart';
import '../domain/media_asset.dart';
import '../domain/media_storage_service.dart';

/// 冒険記録の画面状態管理（ゲームID単位キャッシュ・作成・読み込み・画像選択・管理コピー補償）
class AdventureRecordController extends ChangeNotifier {
  AdventureRecordController({
    required AdventureEntryRepository repository,
    AdventureImagePicker? imagePicker,
    MediaStorageService? mediaStorageService,
  }) : _repository = repository,
       _imagePicker = imagePicker,
       _mediaStorageService = mediaStorageService;

  final AdventureEntryRepository _repository;
  final AdventureImagePicker? _imagePicker;
  final MediaStorageService? _mediaStorageService;

  final Map<String, List<AdventureEntry>> _entriesByGameId = {};
  final Set<String> _loadingGameIds = {};
  final Map<String, String?> _loadErrorsByGameId = {};
  bool _isSaving = false;
  String? _saveErrorMessage;

  List<AdventureEntry> entriesForGame(String gameId) {
    final list = _entriesByGameId[gameId];
    return list == null ? const [] : List<AdventureEntry>.unmodifiable(list);
  }

  /// 基本再開カード参照用: 指定ゲームのキャッシュ済み冒険記録から
  /// 有効な次回プレイメモを持つ直近の記録を返す。未登録時は null を返す。
  AdventureEntry? latestNextTimeMemoEntryForGame(String gameId) {
    final list = _entriesByGameId[gameId];
    if (list == null) {
      return null;
    }
    for (final entry in list) {
      if (entry.hasNextTimeMemo) {
        return entry;
      }
    }
    return null;
  }

  bool isLoadingGame(String gameId) => _loadingGameIds.contains(gameId);

  String? loadErrorForGame(String gameId) => _loadErrorsByGameId[gameId];

  bool get isSaving => _isSaving;

  String? get saveErrorMessage => _saveErrorMessage;

  bool get supportsImageSelection =>
      _imagePicker != null && _mediaStorageService != null;

  /// 端末から画像を選択し、事前検証を通過した候補を返す（元画像・既存状態は変更しない）
  Future<AdventureImagePickResult> pickImages() async {
    final picker = _imagePicker;
    final storage = _mediaStorageService;
    if (picker == null || storage == null) {
      return AdventureImagePickResult.readFailed('画像選択機能が利用できません。');
    }

    final rawResult = await picker.pickImages();
    if (rawResult.status != AdventureImagePickStatus.selected) {
      return rawResult;
    }

    final validCandidates = <SelectedImageCandidate>[];
    String? firstFailureMessage;
    var failedCount = 0;

    for (final candidate in rawResult.candidates) {
      try {
        await storage.validateCandidateFile(candidate.sourcePath);
        validCandidates.add(candidate);
      } on MediaStorageException catch (error) {
        failedCount++;
        firstFailureMessage ??= error.userMessage;
      } catch (_) {
        failedCount++;
        firstFailureMessage ??= '画像の読み込みに失敗しました。別の画像でお試しください。';
      }
    }

    if (validCandidates.isEmpty) {
      return AdventureImagePickResult.readFailed(firstFailureMessage);
    }

    if (failedCount > 0) {
      final warning =
          '一部の画像（$failedCount件）は読み込めませんでした（${firstFailureMessage ?? '非対応形式または読込エラー'}）。';
      return AdventureImagePickResult.selected(
        validCandidates,
        warningMessage: warning,
      );
    }

    return AdventureImagePickResult.selected(validCandidates);
  }

  /// アプリ管理領域内の相対パスを表示用の絶対ファイルパスへ解決する
  Future<String?> resolveMediaFilePath(String relativePath) async {
    final storage = _mediaStorageService;
    if (storage == null) {
      return null;
    }
    return storage.resolveManagedFilePath(relativePath);
  }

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

  /// 指定ゲームに紐付く冒険記録（任意画像付き）を新規作成する。
  /// コピー途中または DB 保存で失敗した場合は、今回新規作成した管理コピーのみ補償削除する。
  Future<AdventureEntry?> createEntry({
    required String gameId,
    required DateTime playedOn,
    String? comment,
    String? nextTimeMemo,
    List<SelectedImageCandidate> selectedImages = const [],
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

    if (selectedImages.isNotEmpty && _mediaStorageService == null) {
      _saveErrorMessage = '画像の保存機能が利用できないため保存できませんでした';
      notifyListeners();
      return null;
    }

    _isSaving = true;
    _saveErrorMessage = null;
    notifyListeners();

    const uuid = Uuid();
    final entryId = uuid.v4();
    final createdRelativePaths = <String>[];

    try {
      final mediaAssets = <MediaAsset>[];
      if (selectedImages.isNotEmpty) {
        final storage = _mediaStorageService!;
        for (var i = 0; i < selectedImages.length; i++) {
          final candidate = selectedImages[i];
          final asset = await storage.importImage(
            mediaId: uuid.v4(),
            entryId: entryId,
            sourcePath: candidate.sourcePath,
            sortOrder: i,
          );
          createdRelativePaths.add(asset.originalPath);
          mediaAssets.add(asset);
        }
      }

      final entry = AdventureEntry.create(
        id: entryId,
        gameId: trimmedGameId,
        playedOn: playedOn,
        comment: comment,
        nextTimeMemo: nextTimeMemo,
        mediaAssets: mediaAssets,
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
        current.sort(_compareEntries);
        _entriesByGameId[trimmedGameId] = current;
        _loadErrorsByGameId[trimmedGameId] = '冒険記録の取得に失敗しました';
      }
      return entry;
    } on MediaStorageException catch (error) {
      await _rollbackCreatedFiles(createdRelativePaths);
      _saveErrorMessage = error.userMessage;
      return null;
    } on StateError {
      await _rollbackCreatedFiles(createdRelativePaths);
      _saveErrorMessage = '対象のゲームが見つからないため保存できませんでした';
      return null;
    } catch (_) {
      await _rollbackCreatedFiles(createdRelativePaths);
      _saveErrorMessage = '冒険記録の保存に失敗しました';
      return null;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// 既存の冒険記録の冒険日のみを修正し、一覧の時系列順と表示を更新する。
  /// 感想・次回メモ・添付画像・作成日時・他記録は変更せず、失敗時は既存状態を保持する。
  Future<AdventureEntry?> updateEntryDate({
    required String gameId,
    required String entryId,
    required DateTime playedOn,
  }) async {
    if (_isSaving) {
      return null;
    }

    final trimmedGameId = gameId.trim();
    final trimmedEntryId = entryId.trim();
    if (trimmedGameId.isEmpty || trimmedEntryId.isEmpty) {
      _saveErrorMessage = '対象の冒険記録が指定されていません';
      notifyListeners();
      return null;
    }

    _isSaving = true;
    _saveErrorMessage = null;
    notifyListeners();

    final normalizedDate = AdventureEntry.normalizeDate(playedOn);
    final updatedAt = DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().millisecondsSinceEpoch,
    );

    try {
      await _repository.updateEntryDate(
        entryId: trimmedEntryId,
        playedOn: normalizedDate,
        updatedAt: updatedAt,
      );

      try {
        final refreshed = await _repository.getEntriesByGameId(trimmedGameId);
        _entriesByGameId[trimmedGameId] = refreshed;
        _loadErrorsByGameId[trimmedGameId] = null;
        for (final item in refreshed) {
          if (item.id == trimmedEntryId) {
            return item;
          }
        }
        return null;
      } catch (_) {
        final current = List<AdventureEntry>.from(
          _entriesByGameId[trimmedGameId] ?? const [],
        );
        AdventureEntry? updatedEntry;
        for (var i = 0; i < current.length; i++) {
          if (current[i].id == trimmedEntryId) {
            updatedEntry = current[i].updatePlayedOn(
              normalizedDate,
              now: updatedAt,
            );
            current[i] = updatedEntry;
            break;
          }
        }
        current.sort(_compareEntries);
        _entriesByGameId[trimmedGameId] = current;
        _loadErrorsByGameId[trimmedGameId] = '冒険記録の取得に失敗しました';
        return updatedEntry;
      }
    } on StateError {
      _saveErrorMessage = '対象の冒険記録が見つからないため日付を更新できませんでした';
      return null;
    } on ArgumentError {
      _saveErrorMessage = '冒険日の更新内容が不正です';
      return null;
    } catch (_) {
      _saveErrorMessage = '冒険日の更新に失敗しました';
      return null;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  static int _compareEntries(AdventureEntry a, AdventureEntry b) {
    final dateCmp = b.playedOn.compareTo(a.playedOn);
    if (dateCmp != 0) return dateCmp;
    final createdCmp = b.createdAt.compareTo(a.createdAt);
    if (createdCmp != 0) return createdCmp;
    return a.id.compareTo(b.id);
  }

  Future<void> _rollbackCreatedFiles(List<String> relativePaths) async {
    if (relativePaths.isEmpty) {
      return;
    }
    try {
      await _mediaStorageService?.deleteManagedFiles(relativePaths);
    } catch (_) {
      // 補償削除時の例外でエラー報告を握りつぶさない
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
