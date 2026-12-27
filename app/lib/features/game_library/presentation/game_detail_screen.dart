import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/theme/antique_book_theme.dart';
import '../../adventure_album/presentation/adventure_album_controller.dart';
import '../../adventure_album/presentation/adventure_album_screen.dart';
import '../../adventure_record/domain/adventure_entry.dart';
import '../../adventure_record/domain/media_asset.dart';
import '../../adventure_record/presentation/adventure_entry_form_screen.dart';
import '../../adventure_record/presentation/adventure_record_controller.dart';
import '../domain/game.dart';
import 'game_controller.dart';
import 'game_form_screen.dart';
import 'play_status_badge.dart';

/// SC-05: ゲーム詳細画面
class GameDetailScreen extends StatefulWidget {
  const GameDetailScreen({
    super.key,
    required this.game,
    this.controller,
    this.adventureRecordController,
    this.adventureAlbumController,
  });

  final Game game;
  final GameController? controller;
  final AdventureRecordController? adventureRecordController;
  final AdventureAlbumController? adventureAlbumController;

  @override
  State<GameDetailScreen> createState() => _GameDetailScreenState();
}

class _GameDetailScreenState extends State<GameDetailScreen> {
  bool _isDeleteFlowActive = false;
  bool _isExecutingDelete = false;
  bool _isDatePickerOpen = false;
  bool _isEntryDeleteFlowActive = false;

  @override
  void initState() {
    super.initState();
    _loadAdventureEntriesIfNeeded();
  }

  @override
  void didUpdateWidget(covariant GameDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game.id != widget.game.id ||
        oldWidget.adventureRecordController !=
            widget.adventureRecordController) {
      _loadAdventureEntriesIfNeeded();
    }
  }

  void _loadAdventureEntriesIfNeeded() {
    final adventureCtrl = widget.adventureRecordController;
    if (adventureCtrl != null) {
      Future<void>.microtask(() {
        if (mounted) {
          adventureCtrl.loadEntriesForGame(widget.game.id);
        }
      });
    }
  }

  Future<void> _handleEditEntryDate(
    Game currentGame,
    AdventureEntry entry,
  ) async {
    final adventureCtrl = widget.adventureRecordController;
    if (_isDeleteFlowActive ||
        _isEntryDeleteFlowActive ||
        _isDatePickerOpen ||
        adventureCtrl == null ||
        adventureCtrl.isBusy) {
      return;
    }

    setState(() => _isDatePickerOpen = true);
    final DateTime? picked;
    try {
      picked = await showDatePicker(
        context: context,
        initialDate: entry.playedOn,
        firstDate: DateTime(2000, 1, 1),
        lastDate: DateTime(2100, 12, 31),
        helpText: '冒険した日を変更',
        cancelText: 'キャンセル',
        confirmText: '決定',
      );
    } finally {
      if (mounted) {
        setState(() => _isDatePickerOpen = false);
      }
    }
    if (picked == null || !mounted) {
      return;
    }

    final normalizedPicked = AdventureEntry.normalizeDate(picked);
    if (normalizedPicked == entry.playedOn) {
      return;
    }

    final updated = await adventureCtrl.updateEntryDate(
      gameId: currentGame.id,
      entryId: entry.id,
      playedOn: normalizedPicked,
    );
    if (!mounted) return;

    if (updated != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('冒険日を更新しました')));
    } else {
      final error = adventureCtrl.saveErrorMessage ?? '冒険日の更新に失敗しました';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error,
              style: const TextStyle(color: AntiqueBookColors.onLeather),
            ),
            backgroundColor: AntiqueBookColors.crimsonError,
          ),
        );
    }
  }

  Future<void> _handleEditEntry(Game currentGame, AdventureEntry entry) async {
    final adventureCtrl = widget.adventureRecordController;
    if (_isDeleteFlowActive ||
        _isEntryDeleteFlowActive ||
        _isDatePickerOpen ||
        adventureCtrl == null ||
        adventureCtrl.isBusy) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AdventureEntryFormScreen(
          game: currentGame,
          controller: adventureCtrl,
          initialEntry: entry,
        ),
      ),
    );
  }

  Future<void> _handleDeleteEntry(
    Game currentGame,
    AdventureEntry entry,
  ) async {
    final adventureCtrl = widget.adventureRecordController;
    if (_isDeleteFlowActive ||
        _isEntryDeleteFlowActive ||
        _isDatePickerOpen ||
        adventureCtrl == null ||
        adventureCtrl.isBusy) {
      return;
    }

    setState(() => _isEntryDeleteFlowActive = true);

    final snippetSource = entry.hasComment
        ? entry.comment!.trim()
        : (entry.hasNextTimeMemo ? entry.nextTimeMemo!.trim() : null);
    final String snippet;
    if (snippetSource == null) {
      snippet = entry.hasMedia ? '写真のみの冒険記録' : '日付のみの冒険記録';
    } else {
      final chars = snippetSource.characters;
      snippet = chars.length > 40 ? '${chars.take(40)}…' : snippetSource;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AntiqueBookColors.paperSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(
              color: AntiqueBookColors.borderDefault,
              width: 1.2,
            ),
          ),
          title: const Text(
            '冒険記録を削除しますか？',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AntiqueBookColors.inkPrimary,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${currentGame.title}（${entry.formattedPlayedOn}）の冒険記録を削除します。',
                key: const Key('adventure_entry_delete_target_summary'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AntiqueBookColors.inkPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '写真: ${entry.mediaAssets.length}枚 / 内容: $snippet',
                key: const Key('adventure_entry_delete_target_detail'),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: AntiqueBookColors.inkSecondary,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '削除すると元に戻せません。端末の元の写真ファイルは削除されません。',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: AntiqueBookColors.inkSecondary,
                ),
              ),
            ],
          ),
          actions: [
            OutlinedButton(
              key: const Key('adventure_entry_delete_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('キャンセル'),
            ),
            ElevatedButton(
              key: const Key('adventure_entry_delete_confirm_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AntiqueBookColors.crimsonError,
                foregroundColor: AntiqueBookColors.onLeather,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('削除する'),
            ),
          ],
        );
      },
    );

    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _isEntryDeleteFlowActive = false);
      return;
    }

    final deleted = await adventureCtrl.deleteEntry(
      gameId: currentGame.id,
      entryId: entry.id,
    );
    if (!mounted) return;

    setState(() => _isEntryDeleteFlowActive = false);

    if (deleted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('冒険記録を削除しました')));
    } else {
      final error = adventureCtrl.deleteErrorMessage ?? '冒険記録の削除に失敗しました';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error,
              style: const TextStyle(color: AntiqueBookColors.onLeather),
            ),
            backgroundColor: AntiqueBookColors.crimsonError,
          ),
        );
    }
  }

  Future<void> _handleDelete(Game currentGame) async {
    final ctrl = widget.controller;
    final adventureCtrl = widget.adventureRecordController;
    if (_isDeleteFlowActive ||
        _isEntryDeleteFlowActive ||
        (adventureCtrl?.isBusy ?? false) ||
        ctrl == null) {
      return;
    }

    setState(() => _isDeleteFlowActive = true);

    final relatedRecordCount = await ctrl.getRelatedRecordCount(currentGame.id);
    if (!mounted) return;

    if (relatedRecordCount == null) {
      setState(() => _isDeleteFlowActive = false);
      final error = ctrl.errorMessage ?? '関連記録の確認に失敗しました';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error,
              style: const TextStyle(color: AntiqueBookColors.onLeather),
            ),
            backgroundColor: AntiqueBookColors.crimsonError,
          ),
        );
      return;
    }

    final impactMessage = relatedRecordCount > 0
        ? 'このゲームに紐付く関連記録（$relatedRecordCount件）もあわせて削除されます。削除後は元に戻せません。'
        : '関連記録（0件）を含め、このゲームの情報は元に戻せません。';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('game_delete_confirm_dialog'),
          backgroundColor: AntiqueBookColors.paperSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(
              color: AntiqueBookColors.borderDefault,
              width: 1.2,
            ),
          ),
          title: const Text(
            'ゲームを削除しますか？',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AntiqueBookColors.inkPrimary,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '「${currentGame.title}」を削除します。',
                key: const Key('game_delete_target_title'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AntiqueBookColors.inkPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                impactMessage,
                key: const Key('game_delete_impact_message'),
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AntiqueBookColors.inkSecondary,
                ),
              ),
            ],
          ),
          actions: [
            OutlinedButton(
              key: const Key('game_delete_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('キャンセル'),
            ),
            ElevatedButton(
              key: const Key('game_delete_confirm_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AntiqueBookColors.crimsonError,
                foregroundColor: AntiqueBookColors.onLeather,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('削除する'),
            ),
          ],
        );
      },
    );

    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _isDeleteFlowActive = false);
      return;
    }

    setState(() => _isExecutingDelete = true);
    final deleted = await ctrl.deleteGame(currentGame.id);
    if (!mounted) return;

    if (deleted) {
      widget.adventureRecordController?.clearEntriesForGame(currentGame.id);
      widget.adventureAlbumController?.clearCacheForGame(currentGame.id);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('ゲームを削除しました')));
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _isExecutingDelete = false;
        _isDeleteFlowActive = false;
      });
      final error = ctrl.errorMessage ?? 'ゲームの削除に失敗しました';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error,
              style: const TextStyle(color: AntiqueBookColors.onLeather),
            ),
            backgroundColor: AntiqueBookColors.crimsonError,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[
      if (widget.controller != null) widget.controller!,
      if (widget.adventureRecordController != null)
        widget.adventureRecordController!,
    ];

    if (listenables.isEmpty) {
      return _buildScaffold(context, widget.game);
    }

    final animation = listenables.length == 1
        ? listenables.first
        : Listenable.merge(listenables);

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final currentGame =
            widget.controller?.findGameById(widget.game.id) ?? widget.game;
        return _buildScaffold(context, currentGame);
      },
    );
  }

  Widget _buildScaffold(BuildContext context, Game currentGame) {
    final theme = Theme.of(context);
    final adventureCtrl = widget.adventureRecordController;
    final entries = adventureCtrl?.entriesForGame(currentGame.id) ?? const [];
    final isLoadingEntries =
        adventureCtrl?.isLoadingGame(currentGame.id) ?? false;
    final entriesError = adventureCtrl?.loadErrorForGame(currentGame.id);
    final isGameActionDisabled =
        _isDeleteFlowActive ||
        _isEntryDeleteFlowActive ||
        (adventureCtrl?.isBusy ?? false);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        leadingWidth: 64,
        leading: Center(
          child: Tooltip(
            message: '戻る',
            child: Semantics(
              button: true,
              label: '戻る',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const Key('game_detail_back_button'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => Navigator.of(context).pop(),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Ink(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AntiqueBookColors.paperSurface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AntiqueBookColors.borderDefault,
                            width: 1.2,
                          ),
                        ),
                        child: const Icon(
                          Icons.chevron_left,
                          size: 22,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        title: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'ゲーム詳細',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AntiqueBookColors.inkPrimary,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'SC-05',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
                color: AntiqueBookColors.inkSecondary,
              ),
            ),
          ],
        ),
        actions: const [SizedBox(width: 64)],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const Key('game_detail_card'),
                decoration: BoxDecoration(
                  color: AntiqueBookColors.paperSurface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AntiqueBookColors.borderDefault,
                    width: 1.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x145E4D3B),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      currentGame.title,
                      key: const Key('game_detail_title'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AntiqueBookColors.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _DetailRow(
                      label: 'プラットフォーム',
                      value: currentGame.platform ?? '未設定',
                      valueKey: const Key('game_detail_platform'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 120,
                          child: Text(
                            'プレイ状態',
                            style: TextStyle(
                              color: AntiqueBookColors.inkSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        PlayStatusBadge(
                          key: const Key('game_detail_play_status'),
                          status: currentGame.playStatus,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _DetailRow(
                      label: '登録日時',
                      value: _formatDate(currentGame.createdAt),
                    ),
                    if (adventureCtrl != null) ...[
                      const SizedBox(height: 10),
                      _DetailRow(
                        label: '冒険記録',
                        value: '${entries.length}件',
                        valueKey: const Key('game_detail_adventure_count'),
                      ),
                      const SizedBox(height: 10),
                      _DetailRow(
                        label: '最終記録日',
                        value: entries.isEmpty
                            ? '未記録'
                            : entries.first.formattedPlayedOn,
                        valueKey: const Key('game_detail_last_adventure_date'),
                      ),
                    ],
                    if (adventureCtrl != null) ...[
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          key: const Key('game_detail_add_adventure_button'),
                          onPressed: isGameActionDisabled
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          AdventureEntryFormScreen(
                                            game: currentGame,
                                            controller: adventureCtrl,
                                          ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.edit_note_outlined, size: 20),
                          label: const Text('冒険を記録する'),
                        ),
                      ),
                    ],
                    if (widget.adventureAlbumController != null) ...[
                      SizedBox(height: adventureCtrl != null ? 12 : 24),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('game_detail_album_button'),
                          onPressed: isGameActionDisabled
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          AdventureAlbumScreen(
                                            game: currentGame,
                                            controller: widget
                                                .adventureAlbumController!,
                                            adventureRecordController:
                                                adventureCtrl,
                                            openedFromAlbumList: false,
                                          ),
                                    ),
                                  );
                                },
                          icon: const Icon(
                            Icons.auto_stories_outlined,
                            size: 18,
                          ),
                          label: const Text('アルバムを見る'),
                        ),
                      ),
                    ],
                    if (widget.controller != null) ...[
                      SizedBox(
                        height:
                            (adventureCtrl != null ||
                                widget.adventureAlbumController != null)
                            ? 12
                            : 24,
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('game_detail_edit_button'),
                          onPressed: isGameActionDisabled
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) => GameFormScreen(
                                        controller: widget.controller!,
                                        adventureRecordController:
                                            adventureCtrl,
                                        adventureAlbumController:
                                            widget.adventureAlbumController,
                                        initialGame: currentGame,
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('編集'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('game_detail_delete_button'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AntiqueBookColors.crimsonError,
                            side: const BorderSide(
                              color: AntiqueBookColors.crimsonError,
                              width: 1.2,
                            ),
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: isGameActionDisabled
                              ? null
                              : () => _handleDelete(currentGame),
                          icon: _isExecutingDelete
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AntiqueBookColors.disabledText,
                                  ),
                                )
                              : const Icon(Icons.delete_outline, size: 18),
                          label: Text(_isExecutingDelete ? '削除中...' : '削除'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (adventureCtrl != null) ...[
                const SizedBox(height: 20),
                _buildAdventureRecordsSection(
                  context: context,
                  currentGame: currentGame,
                  entries: entries,
                  isLoading: isLoadingEntries,
                  errorMessage: entriesError,
                  adventureCtrl: adventureCtrl,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdventureRecordsSection({
    required BuildContext context,
    required Game currentGame,
    required List<AdventureEntry> entries,
    required bool isLoading,
    required String? errorMessage,
    required AdventureRecordController adventureCtrl,
  }) {
    final gameId = currentGame.id;
    final isEntryActionDisabled =
        _isDeleteFlowActive ||
        _isEntryDeleteFlowActive ||
        _isDatePickerOpen ||
        adventureCtrl.isBusy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'このゲームの冒険記録',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AntiqueBookColors.inkPrimary,
          ),
        ),
        const SizedBox(height: 12),
        if (errorMessage != null && entries.isNotEmpty) ...[
          Container(
            key: const Key('adventure_entries_error_banner'),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AntiqueBookColors.errorSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AntiqueBookColors.crimsonError,
                width: 1.2,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    errorMessage,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AntiqueBookColors.crimsonError,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const Key('adventure_entries_retry_button'),
                  onPressed: () => adventureCtrl.loadEntriesForGame(gameId),
                  child: const Text('再試行'),
                ),
              ],
            ),
          ),
        ],
        if (isLoading && entries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: CircularProgressIndicator(
                color: AntiqueBookColors.leatherPrimary,
              ),
            ),
          )
        else if (errorMessage != null && entries.isEmpty)
          Container(
            key: const Key('adventure_entries_error_state'),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AntiqueBookColors.paperSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AntiqueBookColors.crimsonError,
                width: 1.2,
              ),
            ),
            child: Column(
              children: [
                Text(
                  errorMessage,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AntiqueBookColors.crimsonError,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  key: const Key('adventure_entries_retry_button'),
                  onPressed: () => adventureCtrl.loadEntriesForGame(gameId),
                  child: const Text('再試行'),
                ),
              ],
            ),
          )
        else if (entries.isEmpty)
          Container(
            key: const Key('adventure_entries_empty_state'),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AntiqueBookColors.paperSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AntiqueBookColors.borderDefault,
                width: 1.2,
              ),
            ),
            child: const Column(
              children: [
                Icon(
                  Icons.auto_stories_outlined,
                  size: 32,
                  color: AntiqueBookColors.antiqueGold,
                ),
                SizedBox(height: 10),
                Text(
                  'まだ冒険記録がありません',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AntiqueBookColors.inkPrimary,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  '上の「冒険を記録する」ボタンから、このゲームの最初の思い出を残しましょう。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: AntiqueBookColors.inkSecondary,
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            key: const Key('adventure_entries_list'),
            children: [
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _AdventureEntryCard(
                    entry: entry,
                    adventureCtrl: adventureCtrl,
                    isActionDisabled: isEntryActionDisabled,
                    onEditDate: () => _handleEditEntryDate(currentGame, entry),
                    onEdit: () => _handleEditEntry(currentGame, entry),
                    onDelete: () => _handleDeleteEntry(currentGame, entry),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  static String _formatDate(DateTime dt) {
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

class _AdventureEntryCard extends StatelessWidget {
  const _AdventureEntryCard({
    required this.entry,
    required this.adventureCtrl,
    required this.isActionDisabled,
    required this.onEditDate,
    required this.onEdit,
    required this.onDelete,
  });

  final AdventureEntry entry;
  final AdventureRecordController adventureCtrl;
  final bool isActionDisabled;
  final VoidCallback onEditDate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final hasComment = entry.hasComment;
    final hasNextMemo = entry.hasNextTimeMemo;
    final hasMedia = entry.hasMedia;

    return Container(
      key: Key('adventure_entry_card_${entry.id}'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AntiqueBookColors.paperSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AntiqueBookColors.borderDefault, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 15,
                          color: AntiqueBookColors.antiqueGold,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          entry.formattedPlayedOn,
                          key: Key('adventure_entry_date_${entry.id}'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AntiqueBookColors.leatherPrimary,
                          ),
                        ),
                      ],
                    ),
                    if (hasMedia)
                      Text(
                        '写真 ${entry.mediaAssets.length}枚',
                        key: Key('adventure_entry_media_count_${entry.id}'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AntiqueBookColors.inkSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: Key('adventure_entry_edit_date_${entry.id}'),
                onPressed: isActionDisabled ? null : onEditDate,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                label: const Text('日付を変更', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          if (hasMedia) ...[
            const SizedBox(height: 10),
            SizedBox(
              key: Key('adventure_entry_media_gallery_${entry.id}'),
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: entry.mediaAssets.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  return _SavedMediaThumbnail(
                    asset: entry.mediaAssets[index],
                    adventureCtrl: adventureCtrl,
                  );
                },
              ),
            ),
          ],
          if (hasComment) ...[
            const SizedBox(height: 10),
            Text(
              entry.comment!,
              key: Key('adventure_entry_comment_${entry.id}'),
              style: const TextStyle(
                fontSize: 14,
                height: 1.6,
                color: AntiqueBookColors.inkPrimary,
              ),
            ),
          ],
          if (hasNextMemo) ...[
            const SizedBox(height: 10),
            Container(
              key: Key('adventure_entry_next_memo_section_${entry.id}'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AntiqueBookColors.agedPaperSurface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '次回プレイメモ（非公開）',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AntiqueBookColors.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entry.nextTimeMemo!,
                    key: Key('adventure_entry_next_memo_${entry.id}'),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: AntiqueBookColors.inkPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (entry.isDateOnly) ...[
            const SizedBox(height: 8),
            Text(
              '日付のみの冒険記録',
              key: Key('adventure_entry_date_only_${entry.id}'),
              style: const TextStyle(
                fontSize: 13,
                color: AntiqueBookColors.inkSecondary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('adventure_entry_edit_${entry.id}'),
                onPressed: isActionDisabled ? null : onEdit,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('編集', style: TextStyle(fontSize: 13)),
              ),
              OutlinedButton.icon(
                key: Key('adventure_entry_delete_${entry.id}'),
                onPressed: isActionDisabled ? null : onDelete,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AntiqueBookColors.crimsonError,
                  side: const BorderSide(
                    color: AntiqueBookColors.crimsonError,
                    width: 1.2,
                  ),
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('削除', style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SavedMediaThumbnail extends StatefulWidget {
  const _SavedMediaThumbnail({
    required this.asset,
    required this.adventureCtrl,
  });

  final MediaAsset asset;
  final AdventureRecordController adventureCtrl;

  @override
  State<_SavedMediaThumbnail> createState() => _SavedMediaThumbnailState();
}

class _SavedMediaThumbnailState extends State<_SavedMediaThumbnail> {
  late Future<String?> _resolvedPathFuture;

  @override
  void initState() {
    super.initState();
    _resolvedPathFuture = widget.adventureCtrl.resolveMediaFilePath(
      widget.asset.originalPath,
    );
  }

  @override
  void didUpdateWidget(covariant _SavedMediaThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset.originalPath != widget.asset.originalPath ||
        oldWidget.adventureCtrl != widget.adventureCtrl) {
      _resolvedPathFuture = widget.adventureCtrl.resolveMediaFilePath(
        widget.asset.originalPath,
      );
    }
  }

  Widget _buildMissingPlaceholder() {
    return Container(
      key: Key('adventure_entry_media_missing_${widget.asset.id}'),
      width: 140,
      height: 112,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AntiqueBookColors.agedPaperSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AntiqueBookColors.borderDefault, width: 1.2),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 24,
            color: AntiqueBookColors.inkSecondary,
          ),
          SizedBox(height: 4),
          Text(
            '画像を読み込めませんでした',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              height: 1.3,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _resolvedPathFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: 140,
            height: 112,
            decoration: BoxDecoration(
              color: AntiqueBookColors.agedPaperSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AntiqueBookColors.borderDefault,
                width: 1.2,
              ),
            ),
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AntiqueBookColors.leatherPrimary,
                ),
              ),
            ),
          );
        }
        final resolvedPath = snapshot.data;
        if (resolvedPath == null) {
          return _buildMissingPlaceholder();
        }
        return ClipRRect(
          key: Key('adventure_entry_media_image_${widget.asset.id}'),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 140,
            height: 112,
            decoration: BoxDecoration(
              border: Border.all(
                color: AntiqueBookColors.borderDefault,
                width: 1.2,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Image.file(
              File(resolvedPath),
              fit: BoxFit.cover,
              cacheWidth: 600,
              errorBuilder: (context, error, stackTrace) =>
                  _buildMissingPlaceholder(),
            ),
          ),
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value, this.valueKey});

  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(
              color: AntiqueBookColors.inkSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            key: valueKey,
            style: const TextStyle(
              color: AntiqueBookColors.inkPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
