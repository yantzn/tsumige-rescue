import 'package:flutter/material.dart';

import '../../../app/theme/antique_book_theme.dart';
import '../../game_library/domain/game.dart';
import '../domain/adventure_entry.dart';
import 'adventure_record_controller.dart';

/// SC-06: 冒険記録の登録画面（FR-M01）
class AdventureEntryFormScreen extends StatefulWidget {
  const AdventureEntryFormScreen({
    super.key,
    required this.game,
    required this.controller,
    this.initialDate,
  });

  final Game game;
  final AdventureRecordController controller;
  final DateTime? initialDate;

  @override
  State<AdventureEntryFormScreen> createState() =>
      _AdventureEntryFormScreenState();
}

class _AdventureEntryFormScreenState extends State<AdventureEntryFormScreen> {
  late DateTime _selectedDate;
  final _commentController = TextEditingController();
  final _nextTimeMemoController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = AdventureEntry.normalizeDate(
      widget.initialDate ?? DateTime.now(),
    );
  }

  @override
  void dispose() {
    _commentController.dispose();
    _nextTimeMemoController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y/$m/$d';
  }

  Future<void> _pickDate() async {
    if (_isSubmitting) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      helpText: '冒険した日を選択',
      cancelText: 'キャンセル',
      confirmText: '決定',
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = AdventureEntry.normalizeDate(picked);
      });
    }
  }

  Future<void> _handleSave() async {
    if (_isSubmitting) return;

    setState(() => _isSubmitting = true);

    final created = await widget.controller.createEntry(
      gameId: widget.game.id,
      playedOn: _selectedDate,
      comment: _commentController.text,
      nextTimeMemo: _nextTimeMemoController.text,
    );

    if (!mounted) return;

    if (created != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('冒険記録を保存しました')));
      Navigator.of(context).pop(created);
    } else {
      setState(() => _isSubmitting = false);
      final error = widget.controller.saveErrorMessage ?? '冒険記録の保存に失敗しました';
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
    final theme = Theme.of(context);

    return PopScope(
      canPop: !_isSubmitting,
      child: Scaffold(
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
                    key: const Key('adventure_form_back_button'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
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
                '冒険記録の登録',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AntiqueBookColors.inkPrimary,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'SC-06',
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
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                const SizedBox(height: 6),
                Text('冒険の記録', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 6),
                const Text(
                  '思い出は、短い一言からでも残せます。',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: AntiqueBookColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  key: const Key('adventure_form_card'),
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AntiqueBookColors.agedPaperSurface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AntiqueBookColors.borderDefault,
                                width: 1.2,
                              ),
                            ),
                            child: const Icon(
                              Icons.menu_book_outlined,
                              color: AntiqueBookColors.leatherPrimary,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.game.title,
                                  key: const Key('adventure_form_game_title'),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AntiqueBookColors.inkPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'このゲームの記録',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AntiqueBookColors.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: AntiqueBookColors.borderDefault,
                        ),
                      ),
                      const Text(
                        '冒険した日（必須）',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: const Key('adventure_date_field'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: _isSubmitting ? null : _pickDate,
                          child: Ink(
                            height: 54,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: _isSubmitting
                                  ? AntiqueBookColors.disabledSurface
                                  : AntiqueBookColors.paperSurface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AntiqueBookColors.borderDefault,
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _formatDate(_selectedDate),
                                    key: const Key('adventure_date_value'),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AntiqueBookColors.inkPrimary,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 20,
                                  color: AntiqueBookColors.inkSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        '写真（複数枚可・任意）',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        key: const Key('adventure_photo_placeholder'),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AntiqueBookColors.agedPaperSurface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AntiqueBookColors.borderDefault,
                            width: 1.2,
                          ),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.photo_library_outlined,
                              size: 20,
                              color: AntiqueBookColors.inkSecondary,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '画像の選択・追加は次期対応（FR-M02）です。写真なしでも冒険記録を保存できます。',
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.5,
                                  color: AntiqueBookColors.inkSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        '記録・感想（任意）',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('adventure_comment_field'),
                        controller: _commentController,
                        enabled: !_isSubmitting,
                        minLines: 4,
                        maxLines: 8,
                        keyboardType: TextInputType.multiline,
                        decoration: const InputDecoration(
                          hintText: 'あの景色のこと、覚えているうちに…',
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        '次回プレイメモ（任意・非公開）',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AntiqueBookColors.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('adventure_next_memo_field'),
                        controller: _nextTimeMemoController,
                        enabled: !_isSubmitting,
                        minLines: 3,
                        maxLines: 6,
                        keyboardType: TextInputType.multiline,
                        decoration: const InputDecoration(
                          hintText: '次に向かう場所や試したいことなど…',
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        key: const Key('adventure_save_button'),
                        onPressed: _isSubmitting ? null : _handleSave,
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AntiqueBookColors.disabledText,
                                ),
                              )
                            : const Text('保存する'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        key: const Key('adventure_cancel_button'),
                        onPressed: _isSubmitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('キャンセル'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
