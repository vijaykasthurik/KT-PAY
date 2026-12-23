import 'package:material_ui/material_ui.dart';

/// Strict monochrome palette + green (confirmed only) + amber (unconfirmed only).
class KtColors {
  KtColors._();

  static const Color background = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF0A0A0A);
  static const Color textSecondary = Color(0xFF6B6B6B);
  static const Color hairline = Color(0xFFEAEAEA);

  /// Subtle neutral tint derived from text/hairline for quiet chips & surfaces.
  static const Color surfaceSubtle = Color(0xFFF6F6F6);

  /// Reserved ONLY for confirmed payments.
  static const Color confirmed = Color(0xFF0B8A4B);
  static const Color confirmedTint = Color(0xFFEBF5EF);

  /// Reserved ONLY for unconfirmed payments.
  static const Color unconfirmed = Color(0xFFA15C00);
  static const Color unconfirmedTint = Color(0xFFFBF3E6);
}

class KtFonts {
  KtFonts._();

  static const String display = 'BricolageGrotesque';
  static const String body = 'InstrumentSans';

  /// Instrument Sans lacks U+20B9 (₹), so always fall back to Bricolage Grotesque.
  static const List<String> bodyFallback = <String>[display];

  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];
}

ThemeData buildKtTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: KtColors.background,
    colorScheme: const ColorScheme.light(
      primary: KtColors.textPrimary,
      onPrimary: KtColors.background,
      secondary: KtColors.textPrimary,
      onSecondary: KtColors.background,
      surface: KtColors.background,
      onSurface: KtColors.textPrimary,
      outline: KtColors.hairline,
      outlineVariant: KtColors.hairline,
    ),
    fontFamily: KtFonts.body,
    dividerColor: KtColors.hairline,
    splashColor: Colors.transparent,
    highlightColor: KtColors.surfaceSubtle,
    appBarTheme: const AppBarTheme(
      backgroundColor: KtColors.background,
      foregroundColor: KtColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: KtFonts.body,
      fontFamilyFallback: KtFonts.bodyFallback,
      bodyColor: KtColors.textPrimary,
      displayColor: KtColors.textPrimary,
    ),
  );
}
