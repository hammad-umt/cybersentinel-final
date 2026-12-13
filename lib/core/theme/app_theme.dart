import 'package:flutter/material.dart';

/// Legacy design constants, retained as a compatibility facade.
///
/// These constants are still referenced by older screens across `lib/screens`
/// and `lib/widgets/dashboard`. Keep them aligned with the semantic dark
/// palette in `cs_colors.dart` so migrated and legacy screens share one visual
/// system. New code should use the theme-aware semantic tokens instead.
///
/// New code, and any screen being migrated, must use the theme-aware semantic
/// tokens instead:
///
/// ```dart
/// final colors = CsColors.of(context);
/// final text = CsTypography.of(context);
/// ```
///
/// See `cs_colors.dart`, `cs_typography.dart`, `cs_layout.dart` and
/// `cs_theme.dart`. Migrated call sites should be deleted from here once no
/// screen references them.
class AppTheme {
  // Colors
  static const Color bgPrimary = Color(0xFF0D1117);
  static const Color bgSecondary = Color(0xFF161B22);
  static const Color borderPrimary = Color(0xFF30363D);
  static const Color borderSecondary = Color(0xFF3D444D);

  static const Color primary = Color(0xFF58A6FF);
  static const Color secondary = Color(0xFF388BFD);

  static const Color textPrimary = Color(0xFFE6EDF3);
  static const Color textSecondary = Color(0xFF9198A1);
  static const Color textTertiary = Color(0xFF6E7681);

  static const Color success = Color(0xFF3FB950);
  static const Color warning = Color(0xFFD29922);
  static const Color error = Color(0xFFF85149);
  static const Color info = Color(0xFF58A6FF);

  // Spacing (8px base unit)
  static const double spacing4 = 4.0;
  static const double spacing8 = 8.0;
  static const double spacing12 = 12.0;
  static const double spacing16 = 16.0;
  static const double spacing24 = 24.0;
  static const double spacing32 = 32.0;
  static const double spacing48 = 48.0;

  // Sidebar
  static const double sidebarWidth = 240.0;
  static const double sidebarWidthMobile = 0.0;

  // Border radius
  static const double radiusSm = 4.0;
  static const double radiusMd = 8.0;
  static const double radiusLg = 12.0;
  static const double radiusXl = 16.0;

  // Breakpoints
  static const double mobileBreakpoint = 640.0;
  static const double tabletBreakpoint = 1024.0;
  static const double desktopBreakpoint = 1440.0;

  // Helper method to check if mobile
  static bool isMobile(BuildContext context) {
    return MediaQuery.of(context).size.width < tabletBreakpoint;
  }

  // Helper method to check if desktop
  static bool isDesktop(BuildContext context) {
    return MediaQuery.of(context).size.width >= tabletBreakpoint;
  }
}
