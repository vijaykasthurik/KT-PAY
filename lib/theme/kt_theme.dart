import 'package:material_ui/material_ui.dart';

/// KT Pay v2.0 "Furrow" colour palette.
/// White is at least 80% of every screen. Electric blue appears only where it
/// means something: brand, main action, and money received. Neon cyan (#2FD5FF)
/// is decoration/glow only — NEVER text.
class KtColors {
  KtColors._();

  static const Color background = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF07090F);
  static const Color textSecondary = Color(0xFF5E6472);
  static const Color hairline = Color(0xFFE8EBF2);
  static const Color furrow = Color(0xFFE8EBF2);

  /// Subtle cool neutral surface derived from background/hairline.
  static const Color surfaceSubtle = Color(0xFFF5F7FB);

  /// Brand & confirmed "Received" electric blue.
  static const Color brand = Color(0xFF1746FF);
  static const Color received = Color(0xFF1746FF);
  static const Color receivedTint = Color(0xFFEEF2FF);

  /// Neon cyan accent — soft glow decoration ONLY, never text.
  static const Color neon = Color(0xFF2FD5FF);

  /// Reserved ONLY for "Not confirmed yet" and waiting amber states.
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

/// Shared motion timings & curves across the whole app.
class KtMotion {
  KtMotion._();

  static const Duration quick = Duration(milliseconds: 160);
  static const Duration standard = Duration(milliseconds: 260);
  static const Duration settle = Duration(milliseconds: 420);
  static const Duration qrAssemble = Duration(milliseconds: 660);
  static const Duration introTotal = Duration(milliseconds: 2400);
  static const Duration successSequence = Duration(milliseconds: 950);

  static const Curve easeOut = Curves.easeOutCubic;
  static const Curve easeIn = Curves.easeInCubic;
  static const Curve easeInOut = Curves.easeInOutCubic;
  static const Curve spring = Curves.easeOutBack;
}

ThemeData buildKtTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: KtColors.background,
    colorScheme: const ColorScheme.light(
      primary: KtColors.brand,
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
