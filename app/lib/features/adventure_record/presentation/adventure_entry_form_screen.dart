import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/theme/antique_book_theme.dart';
import '../../game_library/domain/game.dart';
import '../domain/adventure_entry.dart';
import '../domain/adventure_image_picker.dart';
import '../domain/media_asset.dart';
import 'adventure_record_controller.dart';

/// SC-06: 冒険記録の登録・編集画面（FR-M01〜FR-M07）
class AdventureEntryFormScreen extends StatefulWidget {
  const AdventureEntryFormScreen({
    super.key,
    required this.game,
    required this.controller,
    this.initialDate,
    this.initialEntry,
  });

  final Game game;
  final AdventureRecordController controller;
  final DateTime? initialDate;
  final AdventureEntry? initialEntry;

  @override
  State<AdventureEntryFormScreen> createState() =>
      _AdventureEntryFormScreenState();
}

class _AdventureEntryFormScreenState extends State<AdventureEntryFormScreen> {
  late DateTime _selectedDate;
  final _commentController = TextEditingController();
  final _nextTimeMemoController = TextEditingController();
  final List<MediaAsset> _existingMediaAssets = [];
  final List<SelectedImageCandidate> _selectedImages = [];
  bool _isPickingImages = false;
  bool _isSubmitting = false;
  String? _photoErrorMessage;

  bool get _isEditMode => widget.initialEntry != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEntry;
    if (initial != null) {
      _selectedDate = AdventureEntry.normalizeDate(initial.playedOn);
      _commentController.text = initial.comment ?? '';
      _nextTimeMemoController.text = initial.nextTimeMemo ?? '';
      _existingMediaAssets.addAll(initial.mediaAssets);
    } else {
      _selectedDate = AdventureEntry.normalizeDate(
        widget.initialDate ?? DateTime.now(),
      );
    }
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
    if (_isSubmitting || _isPickingImages) return;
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

  Future<void> _handlePickImages() async {
    if (_isSubmitting || _isPickingImages) return;

    setState(() {
      _isPickingImages = true;
      _photoErrorMessage = null;
    });

    final result = await widget.controller.pickImages();
    if (!mounted) return;

    switch (result.status) {
      case AdventureImagePickStatus.selected:
        setState(() {
          _isPickingImages = false;
          final existingPaths = _selectedImages
              .map((item) => item.sourcePath)
              .toSet();
          for (final candidate in result.candidates) {
            if (existingPaths.add(candidate.sourcePath)) {
              _selectedImages.add(candidate);
            }
          }
          _photoErrorMessage = result.message;
        });
        if (result.message != null) {
          _showErrorSnackBar(result.message!);
        }
      case AdventureImagePickStatus.cancelled:
        setState(() {
          _isPickingImages = false;
        });
      case AdventureImagePickStatus.accessDenied:
      case AdventureImagePickStatus.readFailed:
        final message = result.message ?? '画像の読み込みに失敗しました。別の画像でお試しください。';
        setState(() {
          _isPickingImages = false;
          _photoErrorMessage = message;
        });
        _showErrorSnackBar(message);
    }
  }

  void _removeExistingMedia(int index) {
    if (_isSubmitting || _isPickingImages) return;
    if (index < 0 || index >= _existingMediaAssets.length) return;
    setState(() {
      _existingMediaAssets.removeAt(index);
      _photoErrorMessage = null;
    });
  }

  void _removeSelectedImage(int index) {
    if (_isSubmitting || _isPickingImages) return;
    if (index < 0 || index >= _selectedImages.length) return;
    setState(() {
      _selectedImages.removeAt(index);
      _photoErrorMessage = null;
    });
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(color: AntiqueBookColors.onLeather),
          ),
          backgroundColor: AntiqueBookColors.crimsonError,
        ),
      );
  }

  Future<void> _handleSave() async {
    if (_isSubmitting || _isPickingImages) return;

    setState(() => _isSubmitting = true);

    final AdventureEntry? saved;
    final initial = widget.initialEntry;
    if (initial != null) {
      saved = await widget.controller.updateEntry(
        originalEntry: initial,
        playedOn: _selectedDate,
        comment: _commentController.text,
        nextTimeMemo: _nextTimeMemoController.text,
        keptExistingAssets: List<MediaAsset>.unmodifiable(_existingMediaAssets),
        newlySelectedImages: List<SelectedImageCandidate>.unmodifiable(
          _selectedImages,
        ),
      );
    } else {
      saved = await widget.controller.createEntry(
        gameId: widget.game.id,
        playedOn: _selectedDate,
        comment: _commentController.text,
        nextTimeMemo: _nextTimeMemoController.text,
        selectedImages: List<SelectedImageCandidate>.unmodifiable(
          _selectedImages,
        ),
      );
    }

    if (!mounted) return;

    if (saved != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_isEditMode ? '冒険記録を更新しました' : '冒険記録を保存しました')),
        );
      Navigator.of(context).pop(saved);
    } else {
      setState(() => _isSubmitting = false);
      final error =
          widget.controller.saveErrorMessage ??
          (_isEditMode ? '冒険記録の更新に失敗しました' : '冒険記録の保存に失敗しました');
      _showErrorSnackBar(error);
    }
  }

  Widget _buildPhotoSection() {
    final busy = _isSubmitting || _isPickingImages;
    final hasAnyImages =
        _existingMediaAssets.isNotEmpty || _selectedImages.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasAnyImages)
          Container(
            key: const Key('adventure_photo_empty_state'),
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
                    '写真は任意です。端末から複数枚選べます（JPEG・PNG・WebP、1枚20MBまで）。元画像は変更・削除されません。',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: AntiqueBookColors.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            key: const Key('adventure_photo_preview_list'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < _existingMediaAssets.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ExistingPhotoPreviewCard(
                    key: Key(
                      'adventure_existing_photo_preview_${_existingMediaAssets[i].id}',
                    ),
                    asset: _existingMediaAssets[i],
                    controller: widget.controller,
                    disabled: busy,
                    onRemove: () => _removeExistingMedia(i),
                  ),
                ),
              for (var i = 0; i < _selectedImages.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _SelectedPhotoPreviewCard(
                    key: Key('adventure_photo_preview_$i'),
                    candidate: _selectedImages[i],
                    index: i,
                    disabled: busy,
                    onRemove: () => _removeSelectedImage(i),
                  ),
                ),
            ],
          ),
        if (_photoErrorMessage != null) ...[
          const SizedBox(height: 10),
          Container(
            key: const Key('adventure_photo_error_banner'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AntiqueBookColors.errorSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AntiqueBookColors.crimsonError,
                width: 1.2,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 18,
                  color: AntiqueBookColors.crimsonError,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _photoErrorMessage!,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: AntiqueBookColors.crimsonError,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('adventure_photo_pick_button'),
          onPressed: busy ? null : _handlePickImages,
          icon: _isPickingImages
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AntiqueBookColors.leatherPrimary,
                  ),
                )
              : const Icon(Icons.add_photo_alternate_outlined, size: 20),
          label: Text(
            _isPickingImages
                ? '画像を読み込み中...'
                : (!hasAnyImages ? '画像を選ぶ' : '画像を追加'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _isSubmitting || _isPickingImages;

    return PopScope(
      canPop: !busy,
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
                    onTap: busy ? null : () => Navigator.of(context).pop(),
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
                _isEditMode ? '冒険記録の編集' : '冒険記録の登録',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AntiqueBookColors.inkPrimary,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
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
                Text(
                  _isEditMode ? '冒険の記録を編集' : '冒険の記録',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                const Text(
                  '思い出は、短い一言からでも、写真や文章なしの日付だけでも残せます。',
                  key: Key('adventure_form_optional_guidance'),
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
                          onTap: busy ? null : _pickDate,
                          child: Ink(
                            height: 54,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: busy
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
                      _buildPhotoSection(),
                      const SizedBox(height: 20),
                      const Text(
                        '感想・出来事（任意）',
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
                        enabled: !busy,
                        minLines: 4,
                        maxLines: 8,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        decoration: const InputDecoration(
                          hintText: 'あの景色のこと、覚えているうちに…',
                          helperText: '空欄のままでも保存できます。改行もそのまま残ります。',
                          helperMaxLines: 2,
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
                        enabled: !busy,
                        minLines: 3,
                        maxLines: 6,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        decoration: const InputDecoration(
                          hintText: '次に向かう場所や試したいことなど…',
                          helperText: '空欄のままでも保存できます。次回再開するときの目安になります。',
                          helperMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        key: const Key('adventure_save_button'),
                        onPressed: busy ? null : _handleSave,
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AntiqueBookColors.disabledText,
                                ),
                              )
                            : Text(_isEditMode ? '更新する' : '保存する'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        key: const Key('adventure_cancel_button'),
                        onPressed: busy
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

class _SelectedPhotoPreviewCard extends StatelessWidget {
  const _SelectedPhotoPreviewCard({
    super.key,
    required this.candidate,
    required this.index,
    required this.disabled,
    required this.onRemove,
  });

  final SelectedImageCandidate candidate;
  final int index;
  final bool disabled;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AntiqueBookColors.agedPaperSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AntiqueBookColors.borderDefault, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 160,
              child: Image.file(
                File(candidate.sourcePath),
                fit: BoxFit.cover,
                cacheWidth: 800,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color: AntiqueBookColors.paperSurface,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(12),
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
                          '画像をプレビューできませんでした',
                          style: TextStyle(
                            fontSize: 12,
                            color: AntiqueBookColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  candidate.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AntiqueBookColors.inkSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: Key('adventure_photo_remove_$index'),
                onPressed: disabled ? null : onRemove,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(72, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('外す'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExistingPhotoPreviewCard extends StatefulWidget {
  const _ExistingPhotoPreviewCard({
    super.key,
    required this.asset,
    required this.controller,
    required this.disabled,
    required this.onRemove,
  });

  final MediaAsset asset;
  final AdventureRecordController controller;
  final bool disabled;
  final VoidCallback onRemove;

  @override
  State<_ExistingPhotoPreviewCard> createState() =>
      _ExistingPhotoPreviewCardState();
}

class _ExistingPhotoPreviewCardState extends State<_ExistingPhotoPreviewCard> {
  late Future<String?> _resolvedPathFuture;

  @override
  void initState() {
    super.initState();
    _resolvedPathFuture = widget.controller.resolveMediaFilePath(
      widget.asset.originalPath,
    );
  }

  @override
  void didUpdateWidget(covariant _ExistingPhotoPreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset.originalPath != widget.asset.originalPath ||
        oldWidget.controller != widget.controller) {
      _resolvedPathFuture = widget.controller.resolveMediaFilePath(
        widget.asset.originalPath,
      );
    }
  }

  Widget _buildMissingPreview() {
    return Container(
      color: AntiqueBookColors.paperSurface,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(12),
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
            style: TextStyle(
              fontSize: 12,
              color: AntiqueBookColors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AntiqueBookColors.agedPaperSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AntiqueBookColors.borderDefault, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 160,
              child: FutureBuilder<String?>(
                future: _resolvedPathFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Container(
                      color: AntiqueBookColors.paperSurface,
                      alignment: Alignment.center,
                      child: const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AntiqueBookColors.leatherPrimary,
                        ),
                      ),
                    );
                  }
                  final resolvedPath = snapshot.data;
                  if (resolvedPath == null) {
                    return _buildMissingPreview();
                  }
                  return Image.file(
                    File(resolvedPath),
                    fit: BoxFit.cover,
                    cacheWidth: 800,
                    errorBuilder: (context, error, stackTrace) =>
                        _buildMissingPreview(),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '保存済みの画像',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AntiqueBookColors.inkSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: Key('adventure_existing_photo_remove_${widget.asset.id}'),
                onPressed: widget.disabled ? null : widget.onRemove,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(72, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('外す'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
