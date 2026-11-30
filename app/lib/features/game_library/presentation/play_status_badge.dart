import 'package:flutter/material.dart';
import '../../../app/theme/antique_book_theme.dart';
import '../domain/game.dart';

/// SC-03・SC-05 共通の古書調プレイ状態バッジ
class PlayStatusBadge extends StatelessWidget {
  const PlayStatusBadge({super.key, required this.status});

  final PlayStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, border, foreground) = _paletteFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border, width: 1),
      ),
      child: Text(
        status.displayName,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }

  static (Color, Color, Color) _paletteFor(PlayStatus status) {
    switch (status) {
      case PlayStatus.notStarted:
        return (
          AntiqueBookColors.agedPaperSurface,
          AntiqueBookColors.borderDefault,
          AntiqueBookColors.inkPrimary,
        );
      case PlayStatus.playing:
        return (
          const Color(0xFFDCE9DD),
          const Color(0xFF8EB392),
          const Color(0xFF1F4A26),
        );
      case PlayStatus.paused:
        return (
          const Color(0xFFF2E4C6),
          const Color(0xFFC9A96A),
          const Color(0xFF5A3E10),
        );
      case PlayStatus.completed:
        return (
          const Color(0xFFDCE5F2),
          const Color(0xFF8EA8CC),
          const Color(0xFF1E3A5F),
        );
      case PlayStatus.abandoned:
        return (
          const Color(0xFFF1DFDD),
          const Color(0xFFC99592),
          const Color(0xFF6E2322),
        );
    }
  }
}
