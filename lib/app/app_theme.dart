import 'package:flutter/material.dart';

import '../core/design/hisaab_colors.dart';
import '../core/design/hisaab_spacing.dart';
import '../core/design/hisaab_typography.dart';

abstract final class HisaabAppTheme {
  static final ThemeData light = _buildTheme(Brightness.light);
  static final ThemeData dark = _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colors =
        ColorScheme.fromSeed(
          seedColor: isDark ? HisaabColors.brandDark : HisaabColors.brand,
          brightness: brightness,
        ).copyWith(
          primary: isDark ? HisaabColors.brandDark : HisaabColors.brand,
          onPrimary: isDark
              ? HisaabColors.canvasDark
              : HisaabColors.surfaceLight,
          secondary: isDark ? HisaabColors.transferDark : HisaabColors.transfer,
          surface: isDark
              ? HisaabColors.surfaceDark
              : HisaabColors.surfaceLight,
          onSurface: isDark
              ? HisaabColors.primaryTextDark
              : HisaabColors.primaryText,
          onSurfaceVariant: isDark
              ? HisaabColors.secondaryTextDark
              : HisaabColors.secondaryText,
          surfaceContainerHighest: isDark
              ? HisaabColors.elevatedSurfaceDark
              : HisaabColors.elevatedSurface,
          surfaceContainerLow: isDark
              ? HisaabColors.surfaceDark
              : HisaabColors.surfaceLight,
          outlineVariant: isDark
              ? HisaabColors.dividerDark
              : HisaabColors.divider,
          error: isDark ? HisaabColors.expenseDark : HisaabColors.expense,
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: isDark
          ? HisaabColors.canvasDark
          : HisaabColors.canvas,
      dividerColor: isDark ? HisaabColors.dividerDark : HisaabColors.divider,
      textTheme: HisaabTypography.build(colors),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: HisaabTypography.brand(colors),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HisaabSpacing.radius),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.error, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, HisaabSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, HisaabSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, HisaabSpacing.minTouchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HisaabSpacing.radius),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 76,
        backgroundColor: colors.surface,
        indicatorColor: isDark
            ? HisaabColors.softBrandDark
            : HisaabColors.softBrand,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(HisaabSpacing.radius),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.surfaceContainerHighest,
        circularTrackColor: colors.surfaceContainerHighest,
        linearMinHeight: 6,
        borderRadius: BorderRadius.circular(99),
      ),
    );
  }
}
