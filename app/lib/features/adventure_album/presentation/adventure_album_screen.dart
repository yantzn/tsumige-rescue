import 'package:flutter/material.dart';

import '../../../app/theme/antique_book_theme.dart';
import '../../adventure_record/domain/adventure_entry.dart';
import '../../adventure_record/domain/media_asset.dart';
import '../../adventure_record/presentation/adventure_entry_form_screen.dart';
import '../../adventure_record/presentation/adventure_record_controller.dart';
import '../../game_library/domain/game.dart';
import '../../game_library/presentation/play_status_badge.dart';
import 'adventure_album_controller.dart';
import 'album_media_thumbnail.dart';

/// SC-07: ゲーム別冒険アルバム画面（FR-A01）
class AdventureAlbumScreen extends StatefulWidget {
  const AdventureAlbumScreen({
    super.key,
    required this.game,
    required this.controller,
    this.adventureRecordController,
    this.openedFromAlbumList = false,
  });

  final Game game;
  final AdventureAlbumController controller;
  final AdventureRecordController? adventureRecordController;
  final bool openedFromAlbumList;

  @override
  State<AdventureAlbumScreen> createState() => _AdventureAlbumScreenState();
}

class _AdventureAlbumScreenState extends State<AdventureAlbumScreen> {
  bool _isOpeningRecordForm = false;

  @override
  void initState() {
    super.initState();
    _loadAlbum();
  }

  @override
  void didUpdateWidget(covariant AdventureAlbumScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game.id != widget.game.id ||
        oldWidget.controller != widget.controller) {
      _loadAlbum();
    }
  }

  void _loadAlbum() {
    Future<void>.microtask(() {
      if (mounted) {
        widget.controller.loadAlbumForGame(widget.game.id);
      }
    });
  }

  Future<void> _handleAddRecord(Game currentGame) async {
    final recordCtrl = widget.adventureRecordController;
    if (_isOpeningRecordForm || recordCtrl == null || recordCtrl.isBusy) {
      return;
    }

    setState(() => _isOpeningRecordForm = true);
    try {
      final saved = await Navigator.of(context).push<AdventureEntry?>(
        MaterialPageRoute(
          builder: (context) => AdventureEntryFormScreen(
            game: currentGame,
            controller: recordCtrl,
          ),
        ),
      );
      if (saved != null && mounted) {
        await widget.controller.loadAlbumForGame(currentGame.id);
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningRecordForm = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final gameId = widget.game.id;
        final currentGame =
            widget.controller.gameForAlbum(gameId) ?? widget.game;
        final entries = widget.controller.entriesForGame(gameId);
        final isLoading = widget.controller.isLoadingAlbum(gameId);
        final hasLoaded = widget.controller.hasLoadedAlbum(gameId);
        final isNotFound = widget.controller.isGameNotFound(gameId);
        final errorMessage = widget.controller.albumErrorForGame(gameId);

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
                      key: const Key('album_back_button'),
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
                  '冒険アルバム',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AntiqueBookColors.inkPrimary,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'SC-07',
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
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  sliver: SliverToBoxAdapter(child: _buildIntroHeader()),
                ),
                ..._buildBodySlivers(
                  context: context,
                  currentGame: currentGame,
                  entries: entries,
                  isLoading: isLoading,
                  hasLoaded: hasLoaded,
                  isNotFound: isNotFound,
                  errorMessage: errorMessage,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIntroHeader() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '✦ MY ADVENTURE MEMORIES',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: AntiqueBookColors.antiqueGold,
          ),
        ),
        SizedBox(height: 4),
        Text(
          '冒険アルバム',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: AntiqueBookColors.inkPrimary,
          ),
        ),
        SizedBox(height: 4),
        Text(
          '本に残った、わたしだけの記録。',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: AntiqueBookColors.inkSecondary,
          ),
        ),
      ],
    );
  }

  List<Widget> _buildBodySlivers({
    required BuildContext context,
    required Game currentGame,
    required List<AdventureEntry> entries,
    required bool isLoading,
    required bool hasLoaded,
    required bool isNotFound,
    required String? errorMessage,
  }) {
    // 1. 対象ゲーム削除済み／未存在
    if (isNotFound) {
      return [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          sliver: SliverToBoxAdapter(child: _buildGameNotFoundState(context)),
        ),
      ];
    }

    // 2. 初回読み込み中／キャッシュ空での再試行中
    if ((!hasLoaded && errorMessage == null) ||
        (isLoading && entries.isEmpty)) {
      return const [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 28),
          sliver: SliverToBoxAdapter(
            child: Padding(
              key: Key('album_loading_indicator'),
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(
                  color: AntiqueBookColors.leatherPrimary,
                ),
              ),
            ),
          ),
        ),
      ];
    }

    // 3. 読み込み失敗（キャッシュ空時）
    if (errorMessage != null && entries.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          sliver: SliverToBoxAdapter(child: _buildErrorState(errorMessage)),
        ),
      ];
    }

    // 4〜6. ロード完了確定 または 既存キャッシュ保持時（キャッシュ保持エラー含む）
    final slivers = <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildGameInfoBar(currentGame: currentGame, entries: entries),
              if (errorMessage != null) ...[
                const SizedBox(height: 12),
                _buildErrorBanner(errorMessage),
              ],
            ],
          ),
        ),
      ),
    ];

    if (entries.isEmpty) {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          sliver: SliverToBoxAdapter(child: _buildEmptyState(currentGame)),
        ),
      );
      return slivers;
    }

    if (widget.adventureRecordController != null) {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverToBoxAdapter(
            child: ElevatedButton.icon(
              key: const Key('album_add_record_button'),
              onPressed: _isOpeningRecordForm
                  ? null
                  : () => _handleAddRecord(currentGame),
              icon: const Icon(Icons.edit_note_outlined, size: 20),
              label: const Text('冒険を記録する'),
            ),
          ),
        ),
      );
    }

    slivers.add(
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        sliver: SliverList.builder(
          key: const Key('album_entries_list'),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _AlbumPageCard(
                gameTitle: currentGame.title,
                entry: entries[index],
                pageIndex: index + 1,
                totalPages: entries.length,
                controller: widget.controller,
              ),
            );
          },
        ),
      ),
    );

    return slivers;
  }

  Widget _buildGameInfoBar({
    required Game currentGame,
    required List<AdventureEntry> entries,
  }) {
    return Container(
      key: const Key('album_game_info_bar'),
      padding: const EdgeInsets.all(14),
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
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AntiqueBookColors.agedPaperSurface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AntiqueBookColors.borderDefault,
                          width: 1,
                        ),
                      ),
                      child: Text(
                        currentGame.title,
                        key: const Key('album_game_title'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                      ),
                    ),
                    PlayStatusBadge(status: currentGame.playStatus),
                    if (currentGame.platform != null)
                      Text(
                        currentGame.platform!,
                        key: const Key('album_game_platform'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AntiqueBookColors.inkSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.openedFromAlbumList) ...[
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('album_back_to_list_button'),
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: AntiqueBookColors.leatherPrimary,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text(
                    '一覧へ戻る ›',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    '冒険記録：',
                    style: TextStyle(
                      fontSize: 13,
                      color: AntiqueBookColors.inkSecondary,
                    ),
                  ),
                  Text(
                    '${entries.length}件',
                    key: const Key('album_entry_count'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AntiqueBookColors.inkPrimary,
                    ),
                  ),
                ],
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    '最終記録日：',
                    style: TextStyle(
                      fontSize: 13,
                      color: AntiqueBookColors.inkSecondary,
                    ),
                  ),
                  Text(
                    entries.isEmpty ? '未記録' : entries.first.formattedPlayedOn,
                    key: const Key('album_last_played_on'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AntiqueBookColors.inkPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGameNotFoundState(BuildContext context) {
    return Container(
      key: const Key('album_game_not_found_state'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AntiqueBookColors.paperSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AntiqueBookColors.borderDefault, width: 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.menu_book_outlined,
            size: 48,
            color: AntiqueBookColors.antiqueGold,
          ),
          const SizedBox(height: 12),
          const Text(
            'このゲームは見つかりませんでした',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AntiqueBookColors.inkPrimary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '削除されたか、存在しないアルバムです。前の画面へ戻ってください。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            key: const Key('album_not_found_back_button'),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.chevron_left, size: 18),
            label: const Text('前の画面へ戻る'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String errorMessage) {
    return Container(
      key: const Key('album_error_state'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AntiqueBookColors.paperSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AntiqueBookColors.crimsonError, width: 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline,
            size: 48,
            color: AntiqueBookColors.crimsonError,
          ),
          const SizedBox(height: 12),
          Text(
            errorMessage,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AntiqueBookColors.crimsonError,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '読み込みをやり直してください。保存済みの冒険記録は保持されます。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            key: const Key('album_retry_button'),
            onPressed: () => widget.controller.loadAlbumForGame(widget.game.id),
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('再試行'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String errorMessage) {
    return Container(
      key: const Key('album_error_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AntiqueBookColors.errorSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AntiqueBookColors.crimsonError, width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline,
            color: AntiqueBookColors.crimsonError,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              errorMessage,
              style: const TextStyle(
                color: AntiqueBookColors.crimsonError,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: const Key('album_retry_button'),
            onPressed: () => widget.controller.loadAlbumForGame(widget.game.id),
            style: OutlinedButton.styleFrom(
              foregroundColor: AntiqueBookColors.crimsonError,
              side: const BorderSide(
                color: AntiqueBookColors.crimsonError,
                width: 1.2,
              ),
            ),
            child: const Text('再試行'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(Game currentGame) {
    return _NotebookPageShell(
      key: const Key('album_empty_state'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: _AlbumRibbon(label: '${currentGame.title}  冒険の記録'),
          ),
          const SizedBox(height: 24),
          const Icon(
            Icons.auto_stories_outlined,
            size: 52,
            color: AntiqueBookColors.antiqueGold,
          ),
          const SizedBox(height: 14),
          const Text(
            'まだ冒険の記録がありません',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AntiqueBookColors.inkPrimary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'このゲームの思い出を最初の1ページに残しましょう。写真や文章がなくても日付だけで残せます。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.6,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
          if (widget.adventureRecordController != null) ...[
            const SizedBox(height: 20),
            ElevatedButton.icon(
              key: const Key('album_empty_add_record_button'),
              onPressed: _isOpeningRecordForm
                  ? null
                  : () => _handleAddRecord(currentGame),
              icon: const Icon(Icons.edit_note_outlined, size: 20),
              label: const Text('冒険を記録する'),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotebookPageShell extends StatelessWidget {
  const _NotebookPageShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AntiqueBookColors.paperSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AntiqueBookColors.borderDefault, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x185E4D3B),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 22,
              decoration: const BoxDecoration(
                color: AntiqueBookColors.agedPaperSurface,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(15),
                  bottomLeft: Radius.circular(15),
                ),
                border: Border(
                  right: BorderSide(
                    color: AntiqueBookColors.borderDefault,
                    width: 1,
                  ),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(
                  4,
                  (_) => Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: AntiqueBookColors.paperSurface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AntiqueBookColors.borderDefault,
                        width: 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumRibbon extends StatelessWidget {
  const _AlbumRibbon({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: const BoxDecoration(
        color: AntiqueBookColors.ribbonLeather,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(14),
          bottomLeft: Radius.circular(4),
          bottomRight: Radius.circular(4),
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: AntiqueBookColors.onLeather,
        ),
      ),
    );
  }
}

class _AlbumPageCard extends StatelessWidget {
  const _AlbumPageCard({
    required this.gameTitle,
    required this.entry,
    required this.pageIndex,
    required this.totalPages,
    required this.controller,
  });

  final String gameTitle;
  final AdventureEntry entry;
  final int pageIndex;
  final int totalPages;
  final AdventureAlbumController controller;

  @override
  Widget build(BuildContext context) {
    final hasMedia = entry.hasMedia;
    final hasComment = entry.hasComment;
    final hasNextMemo = entry.hasNextTimeMemo;

    return _NotebookPageShell(
      key: Key('album_entry_card_${entry.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AlbumRibbon(label: '$gameTitle  冒険の記録'),
          if (hasMedia) ...[
            const SizedBox(height: 14),
            _buildPhotoFrame(context),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 4,
              children: [
                Wrap(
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
                        Flexible(
                          child: Text(
                            entry.formattedPlayedOn,
                            key: Key('album_entry_date_${entry.id}'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AntiqueBookColors.leatherPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (hasMedia && entry.mediaAssets.length > 1)
                      Text(
                        '写真 ${entry.mediaAssets.length}枚',
                        key: Key('album_entry_media_count_${entry.id}'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AntiqueBookColors.inkSecondary,
                        ),
                      ),
                  ],
                ),
                Text(
                  '$pageIndex / $totalPages',
                  key: Key('album_entry_page_number_${entry.id}'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AntiqueBookColors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (hasComment) ...[
            const SizedBox(height: 12),
            Text(
              entry.comment!,
              key: Key('album_entry_comment_${entry.id}'),
              style: const TextStyle(
                fontSize: 14,
                height: 1.65,
                color: AntiqueBookColors.inkPrimary,
              ),
            ),
          ],
          if (hasNextMemo) ...[
            const SizedBox(height: 12),
            Container(
              key: Key('album_entry_next_memo_section_${entry.id}'),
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
                    key: Key('album_entry_next_memo_${entry.id}'),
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
            const SizedBox(height: 10),
            Text(
              '日付のみの冒険記録',
              key: Key('album_entry_date_only_${entry.id}'),
              style: const TextStyle(
                fontSize: 13,
                color: AntiqueBookColors.inkSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhotoFrame(BuildContext context) {
    if (entry.mediaAssets.length == 1) {
      final asset = entry.mediaAssets.first;
      return Container(
        key: Key('album_entry_media_gallery_${entry.id}'),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFDF8),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AntiqueBookColors.borderDefault, width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x165E4D3B),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: AlbumMediaThumbnail(
          asset: asset,
          controller: controller,
          width: double.infinity,
          height: 196,
          cacheWidth: 800,
          borderRadius: 6,
          imageKey: Key('album_entry_media_image_${asset.id}'),
          missingBuilder: (_) => _buildMissingPhotoBox(asset, width: null),
        ),
      );
    }

    return SizedBox(
      key: Key('album_entry_media_gallery_${entry.id}'),
      height: 152,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: entry.mediaAssets.length,
        separatorBuilder: (context, index) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final asset = entry.mediaAssets[index];
          return Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFDF8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AntiqueBookColors.borderDefault,
                width: 1,
              ),
            ),
            child: AlbumMediaThumbnail(
              asset: asset,
              controller: controller,
              width: 184,
              height: 138,
              cacheWidth: 600,
              borderRadius: 6,
              imageKey: Key('album_entry_media_image_${asset.id}'),
              missingBuilder: (_) => _buildMissingPhotoBox(asset, width: 184),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMissingPhotoBox(MediaAsset asset, {required double? width}) {
    return Container(
      key: Key('album_entry_media_missing_${asset.id}'),
      width: width,
      height: width == null ? 196 : 138,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AntiqueBookColors.agedPaperSurface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AntiqueBookColors.borderDefault, width: 1),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 28,
            color: AntiqueBookColors.inkSecondary,
          ),
          SizedBox(height: 6),
          Text(
            '画像を読み込めませんでした',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
