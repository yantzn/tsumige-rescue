import 'package:flutter/material.dart';

/// 古書調デザインの共通配色トークン（TMGR-79 / SC-04基準）
abstract final class AntiqueBookColors {
  /// 画面全体背景（羊皮紙ベース）
  static const Color parchmentBackground = Color(0xFFF5EFE0);

  /// ヘッダー・フォームカード・入力欄・表紙枠背景（明るい紙面）
  static const Color paperSurface = Color(0xFFFBF7EE);

  /// 表紙枠内側プレースホルダー等の控えめな古紙背景
  static const Color agedPaperSurface = Color(0xFFEAE0CA);

  /// ヘッダータイトル・導入見出し・外部ラベル・入力文字（濃茶インク）
  static const Color inkPrimary = Color(0xFF2E241B);

  /// 案内文・ヒント・補助説明・画面ID表記（茶インク）
  static const Color inkSecondary = Color(0xFF5E4D3B);

  /// 主ボタン背景・フォーカス枠・FAB（革装丁）
  static const Color leatherPrimary = Color(0xFF6E3F24);

  /// フォーム左上リボン「ゲームの登録」背景（暖色の革茶）
  static const Color ribbonLeather = Color(0xFF7D4E2D);

  /// 主ボタン・リボン上の文字
  static const Color onLeather = Color(0xFFFFFBF2);

  /// 導入キッカー・アクセント線
  static const Color antiqueGold = Color(0xFF9A7B4F);

  /// 入力欄通常枠・カード外枠・戻るボタン枠・表紙枠（紙の縁）
  static const Color borderDefault = Color(0xFFC7B697);

  /// 必須項目エラー文字・エラー枠・失敗SnackBar（封蝋の深紅）
  static const Color crimsonError = Color(0xFFA62C2B);

  /// エラー時の補助強調背景
  static const Color errorSurface = Color(0xFFF8E5E3);

  /// 無効ボタン背景
  static const Color disabledSurface = Color(0xFFE3D9C6);

  /// 無効ボタン文字・保存中インジケータ
  static const Color disabledText = Color(0xFF8B7B65);
}

/// アプリ全体で使用する古書調テーマ定義（TMGR-79 / SC-04基準）
abstract final class AntiqueBookTheme {
  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary: AntiqueBookColors.leatherPrimary,
      onPrimary: AntiqueBookColors.onLeather,
      secondary: AntiqueBookColors.antiqueGold,
      onSecondary: AntiqueBookColors.inkPrimary,
      surface: AntiqueBookColors.paperSurface,
      onSurface: AntiqueBookColors.inkPrimary,
      onSurfaceVariant: AntiqueBookColors.inkSecondary,
      error: AntiqueBookColors.crimsonError,
      onError: AntiqueBookColors.onLeather,
      errorContainer: AntiqueBookColors.errorSurface,
      onErrorContainer: AntiqueBookColors.crimsonError,
      outline: AntiqueBookColors.borderDefault,
    );

    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(
        color: AntiqueBookColors.borderDefault,
        width: 1.2,
      ),
    );

    final stateLabelStyle = WidgetStateTextStyle.resolveWith((states) {
      if (states.contains(WidgetState.error)) {
        return const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AntiqueBookColors.crimsonError,
        );
      }
      if (states.contains(WidgetState.focused)) {
        return const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AntiqueBookColors.leatherPrimary,
        );
      }
      return const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AntiqueBookColors.inkSecondary,
      );
    });

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AntiqueBookColors.parchmentBackground,
      canvasColor: AntiqueBookColors.paperSurface,
      appBarTheme: const AppBarTheme(
        backgroundColor: AntiqueBookColors.paperSurface,
        foregroundColor: AntiqueBookColors.inkPrimary,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(
          bottom: BorderSide(
            color: AntiqueBookColors.borderDefault,
            width: 1.2,
          ),
        ),
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AntiqueBookColors.inkPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: AntiqueBookColors.paperSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(
            color: AntiqueBookColors.borderDefault,
            width: 1.2,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AntiqueBookColors.paperSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        labelStyle: stateLabelStyle,
        floatingLabelStyle: stateLabelStyle,
        hintStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AntiqueBookColors.inkSecondary,
        ),
        errorStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AntiqueBookColors.crimsonError,
        ),
        border: baseBorder,
        enabledBorder: baseBorder,
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: AntiqueBookColors.borderDefault,
            width: 1.0,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: AntiqueBookColors.leatherPrimary,
            width: 2.0,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: AntiqueBookColors.crimsonError,
            width: 1.8,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(
            color: AntiqueBookColors.crimsonError,
            width: 2.2,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AntiqueBookColors.disabledSurface;
            }
            return AntiqueBookColors.leatherPrimary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AntiqueBookColors.disabledText;
            }
            return AntiqueBookColors.onLeather;
          }),
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AntiqueBookColors.disabledSurface;
            }
            return AntiqueBookColors.paperSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AntiqueBookColors.disabledText;
            }
            return AntiqueBookColors.leatherPrimary;
          }),
          side: WidgetStateBorderSide.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return const BorderSide(
                color: AntiqueBookColors.borderDefault,
                width: 1.2,
              );
            }
            return const BorderSide(
              color: AntiqueBookColors.leatherPrimary,
              width: 1.2,
            );
          }),
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AntiqueBookColors.leatherPrimary,
        foregroundColor: AntiqueBookColors.onLeather,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AntiqueBookColors.leatherPrimary,
        contentTextStyle: TextStyle(
          color: AntiqueBookColors.onLeather,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
      ),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AntiqueBookColors.inkPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AntiqueBookColors.inkPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: AntiqueBookColors.inkPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AntiqueBookColors.inkPrimary,
        ),
      ),
    );
  }
}
