import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'cs_colors.dart';
import 'cs_layout.dart';
import 'cs_typography.dart';

/// Assembles the CyberSentinel [ThemeData] for both brightnesses.
///
/// Material component themes stay unchanged except for input fields, which use
/// the shared semantic surface, border and focus colours across screens.
///
/// Semantic styling therefore lives in the [CsColors] extension and is opt-in
/// per widget for other components: a component that wants the design system
/// reads `CsColors.of(context)` and styles itself.
///
/// Font loading is not done here. `app.dart` supplies the Inter [TextTheme] so
/// that the design system stays free of asynchronous font work and can be
/// exercised directly in tests.
class CsTheme {
  CsTheme._();

  static ThemeData dark({TextTheme? textTheme}) =>
      _build(CsColors.dark(), Brightness.dark, textTheme);

  static ThemeData light({TextTheme? textTheme}) =>
      _build(CsColors.light(), Brightness.light, textTheme);

  static CsColors colorsOf(BuildContext context) => CsColors.of(context);

  static CsTextStyles textOf(BuildContext context) => CsTypography.of(context);

  static ThemeData _build(
    CsColors colors,
    Brightness brightness,
    TextTheme? textTheme,
  ) {
    final isDark = brightness == Brightness.dark;

    // Pinned to the exact values app.dart used before the design system
    // existed, read through the frozen legacy facade so the two cannot drift.
    // `CsColors` carries the accessible light-mode palette for new components;
    // the Material layer keeps the legacy one until screens are migrated.
    final colorScheme =
        (isDark ? const ColorScheme.dark() : const ColorScheme.light())
            .copyWith(
      primary: AppTheme.primary,
      secondary: AppTheme.secondary,
      surface: isDark ? AppTheme.bgPrimary : Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: isDark ? AppTheme.bgPrimary : Colors.white,
      textTheme: textTheme ??
          (isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.backgroundPrimary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: CsSpacing.lg,
          vertical: CsSpacing.md,
        ),
        hintStyle: textTheme?.bodySmall?.copyWith(color: colors.textTertiary),
        labelStyle: textTheme?.bodySmall?.copyWith(color: colors.textSecondary),
        prefixIconColor: colors.textTertiary,
        suffixIconColor: colors.textTertiary,
        border: OutlineInputBorder(
          borderRadius: CsRadius.mediumBorder,
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: CsRadius.mediumBorder,
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: CsRadius.mediumBorder,
          borderSide: BorderSide(color: colors.focusRing, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: CsRadius.mediumBorder,
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: CsRadius.mediumBorder,
          borderSide: BorderSide(color: colors.error, width: 1.5),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[colors],
    );
  }
}
