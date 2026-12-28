import 'package:flutter/material.dart';

import '../../../app/theme/antique_book_theme.dart';
import '../../adventure_record/presentation/adventure_record_controller.dart';
import '../../game_library/domain/game.dart';
import '../../game_library/presentation/game_controller.dart';
import '../../game_library/presentation/game_form_screen.dart';
import '../domain/game_album_summary.dart';
import 'adventure_album_controller.dart';
import 'adventure_album_screen.dart';
import 'album_media_thumbnail.dart';

/// SC-18: ゲーム別アルバム一覧画面（FR-A01）
class AdventureAlbumListScreen extends StatefulWidget {
  const AdventureAlbumListScreen({
    super.key,
    required this.controller,
    this.gameController,
    this.adventureRecordController,
  });

  final AdventureAlbumController controller;
  final GameController? gameController;
  final AdventureRecordController? adventureRecordController;

  @override
  State<AdventureAlbumListScreen> createState() =>
      _AdventureAlbumListScreenState();
}

class _AdventureAlbumListScreenState extends State<AdventureAlbumListScreen> {
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    _loadSummaries();
  }

  @override
  void didUpdateWidget(covariant AdventureAlbumListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _loadSummaries();
    }
  }

  void _loadSummaries() {
    Future<void>.microtask(() {
      if (mounted) {
        widget.controller.loadAlbumSummaries();
      }
    });
  }

  Future<void> _openRegisterGame() async {
    final gameCtrl = widget.gameController;
    if (_isNavigating || gameCtrl == null) {
      return;
    }

    setState(() => _isNavigating = true);
    try {
      final created = await Navigator.of(context).push<Game?>(
        MaterialPageRoute(
          builder: (context) => GameFormScreen(
            controller: gameCtrl,
            adventureRecordController: widget.adventureRecordController,
            adventureAlbumController: widget.controller,
            popOnCreate: true,
          ),
        ),
      );
      if (created != null && mounted) {
        await widget.controller.loadAlbumSummaries();
      }
    } finally {
      if (mounted) {
        setState(() => _isNavigating = false);
      }
    }
  }

  Future<void> _openGameAlbum(GameAlbumSummary summary) async {
    if (_isNavigating) {
      return;
    }

    setState(() => _isNavigating = true);
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => AdventureAlbumScreen(
            game: summary.game,
            controller: widget.controller,
            adventureRecordController: widget.adventureRecordController,
            openedFromAlbumList: true,
          ),
        ),
      );
      if (mounted) {
        await widget.controller.loadAlbumSummaries();
      }
    } finally {
      if (mounted) {
        setState(() => _isNavigating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final summaries = widget.controller.summaries;
        final isLoading = widget.controller.isLoadingSummaries;
        final hasLoaded = widget.controller.hasLoadedSummaries;
        final errorMessage = widget.controller.summariesErrorMessage;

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
                      key: const Key('album_list_back_button'),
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
                  'アルバム一覧',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AntiqueBookColors.inkPrimary,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'SC-18',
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildIntroHeader(),
                Expanded(
                  child: _buildBody(
                    summaries: summaries,
                    isLoading: isLoading,
                    hasLoaded: hasLoaded,
                    errorMessage: errorMessage,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIntroHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '✦ MY ADVENTURE MEMORIES',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              color: AntiqueBookColors.antiqueGold,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'わたしの冒険アルバム',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AntiqueBookColors.inkPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'ゲームごとに集めた、思い出の本棚。',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: AntiqueBookColors.ribbonLeather,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'アルバム一覧',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AntiqueBookColors.onLeather,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required List<GameAlbumSummary> summaries,
    required bool isLoading,
    required bool hasLoaded,
    required String? errorMessage,
  }) {
    // 1. 初回読み込み中／キャッシュ空での再試行中
    if ((!hasLoaded && errorMessage == null) ||
        (isLoading && summaries.isEmpty)) {
      return const Center(
        key: Key('album_list_loading_indicator'),
        child: CircularProgressIndicator(
          color: AntiqueBookColors.leatherPrimary,
        ),
      );
    }

    // 2. 読み込み失敗（キャッシュ空時）
    if (errorMessage != null && summaries.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Container(
          key: const Key('album_list_error_state'),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AntiqueBookColors.paperSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AntiqueBookColors.crimsonError,
              width: 1.2,
            ),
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
                '読み込みをやり直してください。登録済みのゲームや冒険記録は保持されます。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: AntiqueBookColors.inkSecondary,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                key: const Key('album_list_retry_button'),
                onPressed: widget.controller.loadAlbumSummaries,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('再試行'),
              ),
            ],
          ),
        ),
      );
    }

    // 4. 登録ゲーム0件（空状態）
    if (summaries.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Container(
          key: const Key('album_list_empty_state'),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AntiqueBookColors.paperSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AntiqueBookColors.borderDefault,
              width: 1.2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.auto_stories_outlined,
                size: 52,
                color: AntiqueBookColors.antiqueGold,
              ),
              const SizedBox(height: 14),
              const Text(
                'まだアルバムがありません',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AntiqueBookColors.inkPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '最初のゲームを登録すると、ゲーム別の冒険アルバムが作られます。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AntiqueBookColors.inkSecondary,
                ),
              ),
              if (widget.gameController != null) ...[
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  key: const Key('album_list_register_game_button'),
                  onPressed: _isNavigating ? null : _openRegisterGame,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('ゲームを登録する'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    // 3 & 5. 登録ゲームあり（既存キャッシュ保持エラー時はバナー併用）
    return Column(
      children: [
        if (errorMessage != null)
          Container(
            key: const Key('album_list_error_banner'),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                TextButton(
                  key: const Key('album_list_retry_button'),
                  onPressed: widget.controller.loadAlbumSummaries,
                  style: TextButton.styleFrom(
                    foregroundColor: AntiqueBookColors.crimsonError,
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Text('再試行'),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            key: const Key('album_list_view'),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: summaries.length,
            itemBuilder: (context, index) {
              final summary = summaries[index];
              return _AlbumSummaryCard(
                summary: summary,
                controller: widget.controller,
                onTap: () => _openGameAlbum(summary),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AlbumSummaryCard extends StatelessWidget {
  const _AlbumSummaryCard({
    required this.summary,
    required this.controller,
    required this.onTap,
  });

  final GameAlbumSummary summary;
  final AdventureAlbumController controller;
  final VoidCallback onTap;

  Widget _buildAntiqueBookPlaceholder() {
    return Container(
      key: Key('album_summary_cover_placeholder_${summary.game.id}'),
      width: 76,
      height: 104,
      decoration: BoxDecoration(
        color: AntiqueBookColors.agedPaperSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AntiqueBookColors.borderDefault, width: 1.2),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.auto_stories_outlined,
            size: 28,
            color: AntiqueBookColors.antiqueGold,
          ),
          SizedBox(height: 6),
          Text(
            '表紙なし',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cover = summary.coverMediaAsset;

    return Card(
      key: Key('album_summary_card_${summary.game.id}'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFDF8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AntiqueBookColors.borderDefault,
                    width: 1,
                  ),
                ),
                child: cover == null
                    ? _buildAntiqueBookPlaceholder()
                    : AlbumMediaThumbnail(
                        asset: cover,
                        controller: controller,
                        width: 76,
                        height: 104,
                        cacheWidth: 400,
                        borderRadius: 6,
                        imageKey: Key(
                          'album_summary_cover_image_${summary.game.id}',
                        ),
                        missingBuilder: (_) => _buildAntiqueBookPlaceholder(),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.game.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AntiqueBookColors.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '記録：${summary.entryCount}件',
                      key: Key('album_summary_count_${summary.game.id}'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AntiqueBookColors.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '最終：${summary.formattedLatestPlayedOn}',
                      key: Key('album_summary_last_date_${summary.game.id}'),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AntiqueBookColors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right,
                color: AntiqueBookColors.inkSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
