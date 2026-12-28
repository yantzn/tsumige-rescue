import 'package:flutter/material.dart';
import '../../../app/theme/antique_book_theme.dart';
import '../../adventure_album/presentation/adventure_album_controller.dart';
import '../../adventure_album/presentation/adventure_album_list_screen.dart';
import '../../adventure_record/presentation/adventure_record_controller.dart';
import '../domain/game.dart';
import 'game_controller.dart';
import 'game_detail_screen.dart';
import 'game_form_screen.dart';
import 'play_status_badge.dart';

/// SC-03: ゲーム棚画面
class GameShelfScreen extends StatefulWidget {
  const GameShelfScreen({
    super.key,
    required this.controller,
    this.adventureRecordController,
    this.adventureAlbumController,
  });

  final GameController controller;
  final AdventureRecordController? adventureRecordController;
  final AdventureAlbumController? adventureAlbumController;

  @override
  State<GameShelfScreen> createState() => _GameShelfScreenState();
}

class _GameShelfScreenState extends State<GameShelfScreen> {
  late final TextEditingController _searchController;

  GameController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: _controller.searchQuery);
    _controller.addListener(_syncSearchText);
  }

  @override
  void didUpdateWidget(covariant GameShelfScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncSearchText);
      widget.controller.addListener(_syncSearchText);
      _syncSearchText();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_syncSearchText);
    _searchController.dispose();
    super.dispose();
  }

  void _syncSearchText() {
    if (_searchController.text != _controller.searchQuery) {
      _searchController.value = TextEditingValue(
        text: _controller.searchQuery,
        selection: TextSelection.collapsed(
          offset: _controller.searchQuery.length,
        ),
      );
    }
  }

  void _openRegisterForm() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => GameFormScreen(
          controller: _controller,
          adventureRecordController: widget.adventureRecordController,
          adventureAlbumController: widget.adventureAlbumController,
        ),
      ),
    );
  }

  void _openGameDetail(Game game) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => GameDetailScreen(
          game: game,
          controller: _controller,
          adventureRecordController: widget.adventureRecordController,
          adventureAlbumController: widget.adventureAlbumController,
        ),
      ),
    );
  }

  void _openAlbumList() {
    final albumCtrl = widget.adventureAlbumController;
    if (albumCtrl == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AdventureAlbumListScreen(
          controller: albumCtrl,
          gameController: _controller,
          adventureRecordController: widget.adventureRecordController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 64,
            title: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '積みゲー救出隊',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AntiqueBookColors.inkPrimary,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'SC-03',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                    color: AntiqueBookColors.inkSecondary,
                  ),
                ),
              ],
            ),
            actions: [
              if (widget.adventureAlbumController != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Center(
                    child: Tooltip(
                      message: 'アルバム一覧',
                      child: Semantics(
                        button: true,
                        label: 'アルバム一覧',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            key: const Key('shelf_album_list_button'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: _openAlbumList,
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
                                    Icons.auto_stories_outlined,
                                    size: 20,
                                    color: AntiqueBookColors.leatherPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeaderAndSearch(context),
                Expanded(child: _buildBody(context)),
              ],
            ),
          ),
          floatingActionButton: FloatingActionButton(
            key: const Key('add_game_fab'),
            onPressed: _openRegisterForm,
            tooltip: 'ゲームを登録',
            child: const Icon(Icons.add),
          ),
        );
      },
    );
  }

  Widget _buildHeaderAndSearch(BuildContext context) {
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
            'ゲーム棚',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AntiqueBookColors.inkPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '大切なゲームを、この本棚に。',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('game_search_input'),
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: _controller.updateSearchQuery,
            decoration: InputDecoration(
              hintText: '登録したゲームを検索…',
              prefixIcon: const Icon(
                Icons.search,
                color: AntiqueBookColors.inkSecondary,
              ),
              suffixIcon: _controller.searchQuery.isNotEmpty
                  ? IconButton(
                      key: const Key('game_search_clear_button'),
                      tooltip: '検索を解除',
                      onPressed: _controller.clearSearchQuery,
                      icon: const Icon(
                        Icons.close,
                        color: AntiqueBookColors.inkSecondary,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_controller.isLoading && _controller.games.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_controller.loadErrorMessage != null && _controller.games.isEmpty) {
      return _buildErrorState(context);
    }

    if (_controller.games.isEmpty) {
      return _buildEmptyShelfState(context);
    }

    final visibleGames = _controller.filteredGames;
    return Column(
      children: [
        if (_controller.loadErrorMessage != null) _buildErrorBanner(context),
        Expanded(
          child: visibleGames.isEmpty
              ? _buildEmptySearchResultState(context)
              : ListView.builder(
                  key: const Key('game_list_view'),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                  itemCount: visibleGames.length,
                  itemBuilder: (context, index) {
                    final game = visibleGames[index];
                    return _GameShelfCard(
                      game: game,
                      onTap: () => _openGameDetail(game),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(BuildContext context) {
    return Container(
      key: const Key('shelf_error_banner'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
              _controller.loadErrorMessage!,
              style: const TextStyle(
                color: AntiqueBookColors.crimsonError,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            key: const Key('shelf_retry_button'),
            onPressed: _controller.loadGames,
            style: TextButton.styleFrom(
              foregroundColor: AntiqueBookColors.crimsonError,
            ),
            child: const Text('再試行'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      child: Container(
        key: const Key('shelf_error_state'),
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
              _controller.loadErrorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AntiqueBookColors.crimsonError,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '読み込みをやり直してください。登録済みのゲームデータは保持されます。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AntiqueBookColors.inkSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              key: const Key('shelf_retry_button'),
              onPressed: _controller.loadGames,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('再試行'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyShelfState(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      child: Container(
        key: const Key('empty_shelf_message'),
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
              Icons.sports_esports_outlined,
              size: 56,
              color: AntiqueBookColors.antiqueGold,
            ),
            const SizedBox(height: 14),
            const Text(
              'ゲームが登録されていません',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                color: AntiqueBookColors.inkPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '右下の「＋」ボタン、または下のボタンから手動登録できます',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AntiqueBookColors.inkSecondary,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              key: const Key('empty_shelf_register_button'),
              onPressed: _openRegisterForm,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('ゲームを登録する'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptySearchResultState(BuildContext context) {
    final trimmedQuery = _controller.searchQuery.trim();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      child: Container(
        key: const Key('empty_search_result_message'),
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
              Icons.search_off,
              size: 56,
              color: AntiqueBookColors.antiqueGold,
            ),
            const SizedBox(height: 14),
            Text(
              '「$trimmedQuery」に一致するゲームが見つかりません',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                color: AntiqueBookColors.inkPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '別のキーワードで検索するか、検索を解除するとすべてのゲームに戻ります',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AntiqueBookColors.inkSecondary,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              key: const Key('empty_search_clear_button'),
              onPressed: _controller.clearSearchQuery,
              icon: const Icon(Icons.close, size: 18),
              label: const Text('検索を解除'),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameShelfCard extends StatelessWidget {
  const _GameShelfCard({required this.game, required this.onTap});

  final Game game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      game.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AntiqueBookColors.inkPrimary,
                      ),
                    ),
                    if (game.platform != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        game.platform!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AntiqueBookColors.inkSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    PlayStatusBadge(status: game.playStatus),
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
