import 'package:flutter/material.dart';
import '../../../app/theme/antique_book_theme.dart';
import '../../adventure_album/presentation/adventure_album_controller.dart';
import '../../adventure_record/presentation/adventure_record_controller.dart';
import '../domain/game.dart';
import 'game_controller.dart';
import 'game_detail_screen.dart';

/// SC-04: ゲーム登録・編集画面
class GameFormScreen extends StatefulWidget {
  const GameFormScreen({
    super.key,
    required this.controller,
    this.adventureRecordController,
    this.adventureAlbumController,
    this.initialGame,
    this.popOnCreate = false,
  });

  final GameController controller;
  final AdventureRecordController? adventureRecordController;
  final AdventureAlbumController? adventureAlbumController;
  final Game? initialGame;
  final bool popOnCreate;

  @override
  State<GameFormScreen> createState() => _GameFormScreenState();
}

class _GameFormScreenState extends State<GameFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _platformController = TextEditingController();
  PlayStatus _selectedStatus = PlayStatus.notStarted;
  bool _isSaving = false;

  bool get _isEditing => widget.initialGame != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialGame;
    if (initial != null) {
      _titleController.text = initial.title;
      _platformController.text = initial.platform ?? '';
      _selectedStatus = initial.playStatus;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _platformController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);

    final Game? savedGame;
    if (_isEditing) {
      savedGame = await widget.controller.updateGame(
        original: widget.initialGame!,
        title: _titleController.text,
        platform: _platformController.text,
        playStatus: _selectedStatus,
      );
    } else {
      savedGame = await widget.controller.registerGame(
        title: _titleController.text,
        platform: _platformController.text,
        playStatus: _selectedStatus,
      );
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (savedGame != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEditing ? 'ゲーム情報を更新しました' : 'ゲームを登録しました')),
      );
      if (_isEditing || widget.popOnCreate) {
        Navigator.of(context).pop(savedGame);
      } else {
        // 詳細画面へ遷移し、戻ったときは登録画面も閉じる
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => GameDetailScreen(
              game: savedGame!,
              controller: widget.controller,
              adventureRecordController: widget.adventureRecordController,
              adventureAlbumController: widget.adventureAlbumController,
            ),
          ),
        );
      }
    } else {
      final error =
          widget.controller.errorMessage ??
          (_isEditing ? 'ゲームの更新に失敗しました' : 'ゲームの保存に失敗しました');
      ScaffoldMessenger.of(context).showSnackBar(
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
                  key: const Key('game_form_back_button'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: _isSaving ? null : () => Navigator.of(context).pop(),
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
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _isEditing ? 'ゲーム編集' : 'ゲーム登録',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AntiqueBookColors.inkPrimary,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'SC-04',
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
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '✦ MY ADVENTURE MEMORIES',
                key: Key('game_form_intro_kicker'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.4,
                  color: AntiqueBookColors.antiqueGold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _isEditing ? 'ゲーム情報を編集' : '新しいゲームを登録',
                key: const Key('game_form_intro_title'),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AntiqueBookColors.inkPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isEditing ? 'タイトルやプラットフォームを見直して保存しよう。' : 'あなたのゲーム棚に、一冊を加えよう。',
                key: const Key('game_form_intro_subtitle'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: AntiqueBookColors.inkSecondary,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                key: const Key('game_form_card'),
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
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          key: const Key('game_form_header_ribbon'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 7,
                          ),
                          decoration: const BoxDecoration(
                            color: AntiqueBookColors.ribbonLeather,
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(4),
                              topRight: Radius.circular(14),
                              bottomLeft: Radius.circular(4),
                              bottomRight: Radius.circular(4),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x2E5E4D3B),
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            _isEditing ? 'ゲームの編集' : 'ゲームの登録',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: AntiqueBookColors.onLeather,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // 表紙風イラストは同梱未承認のため、SC-04の寸法・中央配置のみプレースホルダー枠で維持
                      Center(
                        child: Container(
                          key: const Key('game_form_cover_placeholder'),
                          width: 204,
                          height: 204,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AntiqueBookColors.paperSurface,
                            border: Border.all(
                              color: AntiqueBookColors.borderDefault,
                              width: 1.2,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x1A5E4D3B),
                                blurRadius: 8,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AntiqueBookColors.agedPaperSurface,
                              border: Border.all(
                                color: AntiqueBookColors.borderDefault,
                                width: 0.8,
                              ),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.menu_book_outlined,
                                  size: 40,
                                  color: AntiqueBookColors.inkSecondary,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  '表紙イメージ',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AntiqueBookColors.inkPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  '（承認待ち）',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: AntiqueBookColors.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const _FieldLabel(text: 'タイトル（必須）'),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('game_title_input'),
                        controller: _titleController,
                        enabled: !_isSaving,
                        textInputAction: TextInputAction.next,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                        decoration: const InputDecoration(
                          hintText: '例：遺跡のエコーズ',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'タイトルを入力してください';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 18),
                      const _FieldLabel(text: 'プラットフォーム'),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('game_platform_input'),
                        controller: _platformController,
                        enabled: !_isSaving,
                        textInputAction: TextInputAction.done,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                        decoration: const InputDecoration(
                          hintText: '例：Nintendo Switch, PS5, Steam',
                        ),
                      ),
                      const SizedBox(height: 18),
                      const _FieldLabel(text: 'プレイ状態'),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<PlayStatus>(
                        key: const Key('game_play_status_select'),
                        initialValue: _selectedStatus,
                        dropdownColor: AntiqueBookColors.paperSurface,
                        icon: const Icon(
                          Icons.keyboard_arrow_down,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                        items: PlayStatus.values.map((status) {
                          return DropdownMenuItem(
                            value: status,
                            child: Text(status.displayName),
                          );
                        }).toList(),
                        onChanged: _isSaving
                            ? null
                            : (value) {
                                if (value != null) {
                                  setState(() => _selectedStatus = value);
                                }
                              },
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              key: const Key('game_form_cancel_button'),
                              onPressed: _isSaving
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              child: const Text('キャンセル'),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: ElevatedButton(
                              key: const Key('game_form_save_button'),
                              onPressed: _isSaving ? null : _handleSave,
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AntiqueBookColors.disabledText,
                                      ),
                                    )
                                  : Text(_isEditing ? '更新する' : '登録する'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: AntiqueBookColors.inkPrimary,
      ),
    );
  }
}
