import 'package:material_ui/material_ui.dart';

class AppTheme {
  const AppTheme._();

  static const _teal = Color(0xFF0F766E);
  static const _tealBright = Color(0xFF5EEAD4);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final base = ColorScheme.fromSeed(
      seedColor: _teal,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );

    final scheme = base.copyWith(
      primary: isDark ? _tealBright : _teal,
      onPrimary: isDark ? const Color(0xFF00201C) : Colors.white,
      primaryContainer: isDark
          ? const Color(0xFF0B3B35)
          : const Color(0xFFCCFBF1),
      onPrimaryContainer: isDark
          ? const Color(0xFF99F6E4)
          : const Color(0xFF042F2E),
      secondary: isDark ? const Color(0xFFF2B45C) : const Color(0xFF9A5B13),
      onSecondary: isDark ? const Color(0xFF2B1700) : Colors.white,
      surface: isDark ? const Color(0xFF0E1211) : const Color(0xFFFBFAF6),
      onSurface: isDark ? const Color(0xFFE8ECEA) : const Color(0xFF161B19),
      surfaceContainerLowest: isDark ? const Color(0xFF0A0D0C) : Colors.white,
      surfaceContainerLow: isDark
          ? const Color(0xFF141918)
          : const Color(0xFFF5F4EF),
      surfaceContainer: isDark
          ? const Color(0xFF181E1C)
          : const Color(0xFFF0EFE9),
      surfaceContainerHigh: isDark
          ? const Color(0xFF1D2422)
          : const Color(0xFFEAE9E2),
      surfaceContainerHighest: isDark
          ? const Color(0xFF242C29)
          : const Color(0xFFE4E3DB),
      onSurfaceVariant: isDark
          ? const Color(0xFF9BA8A3)
          : const Color(0xFF58615D),
      outline: isDark ? const Color(0xFF39423F) : const Color(0xFFC8CEC9),
      outlineVariant: isDark
          ? const Color(0xFF2A3230)
          : const Color(0xFFDFE3DE),
      error: isDark ? const Color(0xFFFF8A80) : const Color(0xFFB3261E),
      onError: isDark ? const Color(0xFF3A0906) : Colors.white,
      errorContainer: isDark
          ? const Color(0xFF4A1512)
          : const Color(0xFFF9DEDC),
      onErrorContainer: isDark
          ? const Color(0xFFFFDAD6)
          : const Color(0xFF410E0B),
    );

    final baseTheme = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
    );

    final textTheme = baseTheme.textTheme.copyWith(
      headlineMedium: baseTheme.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -1,
        height: 1.12,
      ),
      headlineSmall: baseTheme.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      ),
      titleLarge: baseTheme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleMedium: baseTheme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
      bodyLarge: baseTheme.textTheme.bodyLarge?.copyWith(height: 1.5),
      bodyMedium: baseTheme.textTheme.bodyMedium?.copyWith(height: 1.45),
      labelLarge: baseTheme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
    );

    return baseTheme.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      appBarTheme: AppBarThemeData(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.error),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          // Keep a finite minimum width. `Size.fromHeight` sets width to
          // `double.infinity`, which pushes buttons laid out in a Row or
          // OverflowBar (dialogs, permission cards, question cards) off-screen.
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            letterSpacing: 0.2,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
