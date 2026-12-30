import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/theme/antique_book_theme.dart';
import '../../adventure_record/domain/media_asset.dart';
import 'adventure_album_controller.dart';

/// 管理コピー画像を安全にパス解決・デコード制限付きで表示する共通サムネイルウィジェット。
/// 欠損・解決不可・デコード例外時はクラッシュさせず [missingBuilder] を表示する。
class AlbumMediaThumbnail extends StatefulWidget {
  const AlbumMediaThumbnail({
    super.key,
    required this.asset,
    required this.controller,
    required this.missingBuilder,
    this.width,
    required this.height,
    this.cacheWidth = 600,
    this.borderRadius = 10,
    this.imageKey,
    this.semanticLabel,
  });

  final MediaAsset asset;
  final AdventureAlbumController controller;
  final WidgetBuilder missingBuilder;
  final double? width;
  final double height;
  final int cacheWidth;
  final double borderRadius;
  final Key? imageKey;
  final String? semanticLabel;

  @override
  State<AlbumMediaThumbnail> createState() => _AlbumMediaThumbnailState();
}

class _AlbumMediaThumbnailState extends State<AlbumMediaThumbnail> {
  late Future<String?> _resolvedPathFuture;

  @override
  void initState() {
    super.initState();
    _resolvedPathFuture = widget.controller.resolveMediaFilePath(
      widget.asset.originalPath,
    );
  }

  @override
  void didUpdateWidget(covariant AlbumMediaThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset.originalPath != widget.asset.originalPath ||
        oldWidget.controller != widget.controller) {
      _resolvedPathFuture = widget.controller.resolveMediaFilePath(
        widget.asset.originalPath,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _resolvedPathFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: AntiqueBookColors.agedPaperSurface,
              borderRadius: BorderRadius.circular(widget.borderRadius),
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

        if (snapshot.hasError || snapshot.data == null) {
          return widget.missingBuilder(context);
        }

        final resolvedPath = snapshot.data!;
        return ClipRRect(
          key: widget.imageKey,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              border: Border.all(
                color: AntiqueBookColors.borderDefault,
                width: 1.2,
              ),
              borderRadius: BorderRadius.circular(widget.borderRadius),
            ),
            child: Image.file(
              File(resolvedPath),
              fit: BoxFit.cover,
              width: widget.width,
              height: widget.height,
              cacheWidth: widget.cacheWidth,
              semanticLabel: widget.semanticLabel,
              errorBuilder: (context, error, stackTrace) =>
                  widget.missingBuilder(context),
            ),
          ),
        );
      },
    );
  }
}
