import 'package:flutter/material.dart';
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
        SnackBar(content: Text(error), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ゲーム登録')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('game_title_input'),
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'ゲームタイトル *',
                  hintText: '例: ゼルダの伝説',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'タイトルを入力してください';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('game_platform_input'),
                controller: _platformController,
                decoration: const InputDecoration(
                  labelText: 'プラットフォーム',
                  hintText: '例: Nintendo Switch, PS5, Steam',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<PlayStatus>(
                key: const Key('game_play_status_select'),
                initialValue: _selectedStatus,
                decoration: const InputDecoration(
                  labelText: 'プレイ状態 *',
                  border: OutlineInputBorder(),
                ),
                items: PlayStatus.values.map((status) {
                  return DropdownMenuItem(
                    value: status,
                    child: Text(status.displayName),
                  );
                }).toList(),
                onChanged: (value) {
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
                              child: CircularProgressIndicator(strokeWidth: 2),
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
    );
  }
}
