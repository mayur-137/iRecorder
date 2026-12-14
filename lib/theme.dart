import 'package:flutter/material.dart';

/// Nothing-style tokens: black, white, greys and one red that only means "recording / alert".
class N {
  static const bg = Color(0xFF0E0E10);
  static const fg = Color(0xFFEDEDED);
  static const line = Color(0xFF3B3B3F);
  static const line2 = Color(0xFF2B2B2E);
  static const chipLine = Color(0xFF55555A);
  static const muted = Color(0xFFA6A6AB);
  static const soft = Color(0xFFBDBDC2);
  static const dim = Color(0xFF8E8E93);
  /// Card surface: a step lighter than the background, so cards read without harsh outlines.
  static const surface = Color(0xFF161618);
  static const red = Color(0xFFD71921);

  /// Dot-matrix display face (big numbers and titles).
  static TextStyle dm(double size, {Color color = fg, double height = 1.0}) => TextStyle(
        fontFamily: 'Doto',
        fontSize: size,
        height: height,
        color: color,
        fontVariations: const [FontVariation('wght', 900)],
        fontWeight: FontWeight.w900,
        letterSpacing: size * 0.01,
      );

  static TextStyle tx(double size, {Color color = fg, FontWeight w = FontWeight.w400, double? height}) =>
      TextStyle(fontFamily: 'SpaceGrotesk', fontSize: size, color: color, fontWeight: w, height: height);

  /// Small mono caps label.
  static TextStyle mono({double size = 10.5, Color color = muted, double spacing = 1.3}) =>
      TextStyle(fontFamily: 'SpaceMono', fontSize: size, color: color, letterSpacing: spacing);

  static ThemeData theme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(primary: fg, onPrimary: bg, surface: bg, error: red, secondary: fg),
        fontFamily: 'SpaceGrotesk',
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        dividerColor: line2,
        snackBarTheme: SnackBarThemeData(
          backgroundColor: fg,
          contentTextStyle: tx(14, color: bg, w: FontWeight.w500),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
      );
}
