import 'package:material_ui/material_ui.dart';

/// Yuvomi's violet accent on its warm paper background, as Material 3.
ThemeData appTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF6C3AED),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFFA78BFA) : const Color(0xFF6C3AED),
        onPrimary: dark ? const Color(0xFF0A0A0C) : Colors.white,
        surface: dark ? const Color(0xFF191816) : const Color(0xFFF5F3ED),
        onSurface: dark ? const Color(0xFFF2EFE9) : const Color(0xFF1D1B17),
        onSurfaceVariant: dark
            ? const Color(0xFFB4AEA5)
            : const Color(0xFF63615B),
        surfaceContainerLowest: dark ? const Color(0xFF141312) : Colors.white,
        surfaceContainerLow: dark ? const Color(0xFF2B2825) : Colors.white,
        surfaceContainer: dark
            ? const Color(0xFF2B2825)
            : const Color(0xFFFBFAF7),
        surfaceContainerHigh: dark
            ? const Color(0xFF37332E)
            : const Color(0xFFEDEAE3),
        surfaceContainerHighest: dark
            ? const Color(0xFF37332E)
            : const Color(0xFFEDEAE3),
        outline: dark ? const Color(0xFF8C8880) : const Color(0xFF8C8880),
        outlineVariant: dark
            ? const Color(0xFF47423B)
            : const Color(0xFFE4E0D7),
        error: dark ? const Color(0xFFFF6B6B) : const Color(0xFFD70015),
      );

  // Fine lines inside a group of rows are lighter than the edge of a field.
  final hairline = dark ? const Color(0xFF3E3933) : const Color(0xFFEDEAE3);

  final text = ThemeData(colorScheme: scheme).textTheme;

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      // At the left on every page: an iPhone would centre the title where
      // fewer than two buttons stand beside it, and leave it left elsewhere.
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    // A group of rows is one quiet surface without an edge: its tone alone
    // sets it apart from the page.
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
    ),
    // The one thing a page is for stands out: in the accent, as a pill.
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: const StadiumBorder(),
      extendedTextStyle: text.labelLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    ),
    chipTheme: const ChipThemeData(shape: StadiumBorder()),
    dividerTheme: DividerThemeData(color: hairline, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

extension AppColors on ColorScheme {
  Color get success => brightness == Brightness.dark
      ? const Color(0xFF4ADE80)
      : const Color(0xFF1E7B35);
  Color get warning => brightness == Brightness.dark
      ? const Color(0xFFFBBF24)
      : const Color(0xFFA85D00);
}
