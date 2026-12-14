import 'package:flutter/material.dart';

/// Stile "quaderno": carta calda, inchiostro, un solo accento, linee sottili.
ThemeData buildTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final paper = light ? const Color(0xFFFAF8F4) : const Color(0xFF141413);
  final sheet = light ? const Color(0xFFFFFFFF) : const Color(0xFF1D1D1B);
  final ink = light ? const Color(0xFF1C1B1A) : const Color(0xFFECEAE4);
  final faded = light ? const Color(0xFF66625B) : const Color(0xFFA8A49B);
  final line = light ? const Color(0xFFE6E1D8) : const Color(0xFF31302C);
  // Bordi dei controlli: almeno 3:1 sullo sfondo (quelli delle schede sono decorativi).
  final edge = light ? const Color(0xFF8A857B) : const Color(0xFF716D65);
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5D50), brightness: brightness)
      .copyWith(
        primary: light ? const Color(0xFF2F5D50) : const Color(0xFF8FC2B0),
        onPrimary: light ? Colors.white : const Color(0xFF0E2A22),
        primaryContainer: light ? const Color(0xFFDCEBE4) : const Color(0xFF27433A),
        onPrimaryContainer: light ? const Color(0xFF16352D) : const Color(0xFFCDE9DE),
        outline: edge,
        surface: paper,
        onSurface: ink,
        onSurfaceVariant: faded,
        outlineVariant: line,
        surfaceContainerLowest: sheet,
        surfaceContainerLow: sheet,
        surfaceContainer: sheet,
        surfaceContainerHigh: sheet,
      );

  TextStyle style(String family, double size, int weight, {double height = 1.45}) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: height,
    color: ink,
    fontWeight: FontWeight.values[weight ~/ 100 - 1],
    fontVariations: [FontVariation('wght', weight.toDouble())],
  );
  TextStyle serif(double size) => style('SourceSerif', size, 600, height: 1.25);
  TextStyle sans(double size, [int weight = 400]) => style('Inter', size, weight);

  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: paper,
    fontFamily: 'Inter',
    textTheme: TextTheme(
      displaySmall: serif(34),
      headlineMedium: serif(28),
      headlineSmall: serif(23),
      titleLarge: serif(21),
      titleMedium: sans(16, 600),
      titleSmall: sans(14, 600),
      bodyLarge: sans(16),
      bodyMedium: sans(14.5),
      bodySmall: sans(12.5).copyWith(color: faded),
      labelLarge: sans(14, 600),
      labelMedium: sans(12, 500),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: serif(21),
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: sheet,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: line),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    dividerTheme: DividerThemeData(color: line, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: sheet,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: edge),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: rounded, minimumSize: const Size(48, 48)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: rounded,
        side: BorderSide(color: edge),
        minimumSize: const Size(48, 48),
      ),
    ),
    tabBarTheme: const TabBarThemeData(labelPadding: EdgeInsets.symmetric(horizontal: 11)),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: sheet),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: sheet),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
