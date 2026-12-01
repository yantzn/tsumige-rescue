import 'package:flutter/material.dart';
import '../../../app/theme/antique_book_theme.dart';
import '../domain/game.dart';
import 'game_controller.dart';
import 'game_form_screen.dart';
import 'play_status_badge.dart';

/// SC-05: ゲーム詳細画面
class GameDetailScreen extends StatefulWidget {
  const GameDetailScreen({super.key, required this.game, this.controller});

  final Game game;
  final GameController? controller;

  @override
  State<GameDetailScreen> createState() => _GameDetailScreenState();
}

class _GameDetailScreenState extends State<GameDetailScreen> {
  bool _isDeleteFlowActive = false;
  bool _isExecutingDelete = false;

  Future<void> _handleDelete(Game currentGame) async {
    final ctrl = widget.controller;
    if (_isDeleteFlowActive || ctrl == null) {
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
    final ctrl = widget.controller;
    if (ctrl == null) {
      return _buildScaffold(context, widget.game);
    }

    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final currentGame = ctrl.findGameById(widget.game.id) ?? widget.game;
        return _buildScaffold(context, currentGame);
      },
    );
  }

  Widget _buildScaffold(BuildContext context, Game currentGame) {
    final theme = Theme.of(context);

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
                    if (widget.controller != null) ...[
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('game_detail_edit_button'),
                          onPressed: _isDeleteFlowActive
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) => GameFormScreen(
                                        controller: widget.controller!,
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
                          onPressed: _isDeleteFlowActive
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
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDate(DateTime dt) {
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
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
