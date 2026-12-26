import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const Color ink = Color(0xFF121A14);
const Color panel = Color(0xFF1B261D);
const Color gold = Color(0xFFC9A45C);
const Color muted = Color(0xFFA3AE98);
const Color parchment = Color(0xFFEDE4CF);

TextStyle serif(double size) => GoogleFonts.cormorantGaramond(
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: parchment,
    );

class AppTheme {
  const AppTheme._();

  static ThemeData get dark {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
    );

    const colorScheme = ColorScheme.dark(
      primary: gold,
      onPrimary: ink,
      secondary: gold,
      onSecondary: ink,
      surface: panel,
      onSurface: parchment,
    );

    final textTheme = GoogleFonts.manropeTextTheme(base.textTheme).apply(
      bodyColor: parchment,
      displayColor: parchment,
    );

    return base.copyWith(
      scaffoldBackgroundColor: ink,
      colorScheme: colorScheme,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: ink,
        foregroundColor: parchment,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        indicatorColor: gold.withValues(alpha: 0.22),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: gold, size: 23);
          }
          return const IconThemeData(color: muted, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return textTheme.labelMedium?.copyWith(
              color: gold,
              fontWeight: FontWeight.w600,
            );
          }
          return textTheme.labelMedium?.copyWith(color: muted);
        }),
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel,
        hintStyle: const TextStyle(color: muted),
        labelStyle: const TextStyle(color: muted),
        floatingLabelStyle: const TextStyle(color: gold),
        counterStyle: const TextStyle(color: muted, fontSize: 11.5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: muted.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: muted.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: gold, width: 1.4),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: panel,
        selectedColor: gold.withValues(alpha: 0.24),
        checkmarkColor: gold,
        labelStyle: textTheme.bodyMedium?.copyWith(color: parchment),
        secondaryLabelStyle: textTheme.bodyMedium?.copyWith(
          color: gold,
          fontWeight: FontWeight.w600,
        ),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const BorderSide(color: gold, width: 1.35);
          }
          return BorderSide(color: muted.withValues(alpha: 0.32));
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        indicatorColor: gold,
        labelColor: parchment,
        unselectedLabelColor: muted,
        dividerColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: panel,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: parchment),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(
        color: muted.withValues(alpha: 0.18),
        thickness: 0.8,
      ),
    );
  }
}
