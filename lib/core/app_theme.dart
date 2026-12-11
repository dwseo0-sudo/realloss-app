import 'package:flutter/material.dart';

/// 앱 전체에서 쓰는 색상 토큰. 디자인 캔버스(실손보험 청구 앱 디자인)의 값과 동일하다.
class AppColors {
  AppColors._();

  static const brand = Color(0xFF2F5BEA);
  static const brandPressed = Color(0xFF1E44C4);
  static const brandSoft = Color(0xFFEAF0FE);
  static const brandSoftText = Color(0xFF24408F);
  static const brandSelectedBg = Color(0xFFF3F6FF);
  static const brandDisabled = Color(0xFFC9D3F5);

  static const ink = Color(0xFF1B2559); // 제목/본문
  static const inkSub = Color(0xFF3A4560); // 라벨
  static const muted = Color(0xFF5B6478); // 보조 설명
  static const hint = Color(0xFF6B7489); // placeholder
  static const iconMuted = Color(0xFF8A93A6);

  static const background = Color(0xFFF5F7FB);
  static const surface = Colors.white;
  static const border = Color(0xFFE3E7EF);
  static const divider = Color(0xFFEEF1F6);
  static const inputBorder = Color(0xFFD5DBE6);
  static const fill = Color(0xFFEEF1F6);
  static const segmentTrack = Color(0xFFE9EDF4);
  static const switchOff = Color(0xFFC5CCD9);
  static const checkOff = Color(0xFFB8C0CF);

  static const success = Color(0xFF12805C);
  static const successSoft = Color(0xFFE3F4EC);
  static const warning = Color(0xFFB54708);
  static const warningSoft = Color(0xFFFEF0E1);
  static const danger = Color(0xFFB42318);
  static const dangerSoft = Color(0xFFFDECEC);
}

class AppRadius {
  AppRadius._();

  static const input = 12.0;
  static const button = 14.0;
  static const card = 18.0;
  static const sheet = 28.0;
}

class AppTheme {
  AppTheme._();

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.brand).copyWith(
      primary: AppColors.brand,
      onPrimary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      error: AppColors.danger,
      outline: AppColors.inputBorder,
      outlineVariant: AppColors.border,
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.input),
      borderSide: const BorderSide(color: AppColors.inputBorder),
    );

    final base = ThemeData(useMaterial3: true, colorScheme: scheme);

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.background,
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
        shape: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: const TextStyle(color: AppColors.hint, fontSize: 16),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppColors.brand, width: 1.5),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
        errorStyle: const TextStyle(color: AppColors.danger, fontSize: 12.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brand,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.brandDisabled,
          disabledForegroundColor: Colors.white,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.inkSub,
          backgroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.inputBorder),
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.input),
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brand,
          minimumSize: const Size(0, 44),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.brand),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: AppColors.inputBorder,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.brand
              : AppColors.switchOff,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }
}
