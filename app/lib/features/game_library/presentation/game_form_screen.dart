import 'package:flutter/material.dart';
import '../../../app/theme/antique_book_theme.dart';
import '../domain/game.dart';
import 'game_controller.dart';
import 'game_detail_screen.dart';

/// SC-04: ゲーム登録画面
class GameFormScreen extends StatefulWidget {
  const GameFormScreen({super.key, required this.controller});

  final GameController controller;

  @override
  State<GameFormScreen> createState() => _GameFormScreenState();
}

class _GameFormScreenState extends State<GameFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _platformController = TextEditingController();
  PlayStatus _selectedStatus = PlayStatus.notStarted;
  bool _isSaving = false;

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

    final savedGame = await widget.controller.registerGame(
      title: _titleController.text,
      platform: _platformController.text,
      playStatus: _selectedStatus,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (savedGame != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ゲームを登録しました')));
      // 詳細画面へ遷移し、戻ったときは登録画面も閉じる
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => GameDetailScreen(game: savedGame),
        ),
      );
    } else {
      final error = widget.controller.errorMessage ?? 'ゲームの保存に失敗しました';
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
      appBar: AppBar(title: const Text('ゲーム登録')),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Container(
            key: const Key('game_form_card'),
            decoration: BoxDecoration(
              color: AntiqueBookColors.paperSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AntiqueBookColors.borderDefault,
                width: 1.2,
              ),
            ),
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    key: const Key('game_form_header_ribbon'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AntiqueBookColors.agedPaperSurface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AntiqueBookColors.antiqueGold,
                        width: 1.0,
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.menu_book_outlined,
                          size: 20,
                          color: AntiqueBookColors.leatherPrimary,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '蔵書台帳への新規登録',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: AntiqueBookColors.inkPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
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
                      labelText: 'ゲームタイトル *',
                      hintText: '例: ゼルダの伝説',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'タイトルを入力してください';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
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
                      labelText: 'プラットフォーム',
                      hintText: '例: Nintendo Switch, PS5, Steam',
                    ),
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<PlayStatus>(
                    key: const Key('game_play_status_select'),
                    initialValue: _selectedStatus,
                    dropdownColor: AntiqueBookColors.paperSurface,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AntiqueBookColors.inkPrimary,
                    ),
                    decoration: const InputDecoration(labelText: 'プレイ状態 *'),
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
                  const SizedBox(height: 28),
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
                              : const Text('登録する'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
