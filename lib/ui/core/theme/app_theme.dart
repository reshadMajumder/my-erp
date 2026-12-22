import 'package:flutter/material.dart';

@immutable
class ErpSemanticColors extends ThemeExtension<ErpSemanticColors> {
  const ErpSemanticColors({
    required this.profitGreen,
    required this.profitGreenBg,
    required this.warningAmber,
    required this.warningAmberBg,
    required this.dangerRose,
    required this.dangerRoseBg,
    required this.infoBlue,
    required this.infoBlueBg,
  });

  final Color profitGreen;
  final Color profitGreenBg;
  final Color warningAmber;
  final Color warningAmberBg;
  final Color dangerRose;
  final Color dangerRoseBg;
  final Color infoBlue;
  final Color infoBlueBg;

  static const light = ErpSemanticColors(
    profitGreen: Color(0xFF047857),
    profitGreenBg: Color(0xFFD1FAE5),
    warningAmber: Color(0xFFB45309),
    warningAmberBg: Color(0xFFFEF3C7),
    dangerRose: Color(0xFFBE123C),
    dangerRoseBg: Color(0xFFFFE4E6),
    infoBlue: Color(0xFF1D4ED8),
    infoBlueBg: Color(0xFFDBEAFE),
  );

  static const dark = ErpSemanticColors(
    profitGreen: Color(0xFF34D399),
    profitGreenBg: Color(0xFF064E3B),
    warningAmber: Color(0xFFFBBF24),
    warningAmberBg: Color(0xFF78350F),
    dangerRose: Color(0xFFFB7185),
    dangerRoseBg: Color(0xFF881337),
    infoBlue: Color(0xFF60A5FA),
    infoBlueBg: Color(0xFF1E3A8A),
  );

  @override
  ErpSemanticColors copyWith({
    Color? profitGreen,
    Color? profitGreenBg,
    Color? warningAmber,
    Color? warningAmberBg,
    Color? dangerRose,
    Color? dangerRoseBg,
    Color? infoBlue,
    Color? infoBlueBg,
  }) {
    return ErpSemanticColors(
      profitGreen: profitGreen ?? this.profitGreen,
      profitGreenBg: profitGreenBg ?? this.profitGreenBg,
      warningAmber: warningAmber ?? this.warningAmber,
      warningAmberBg: warningAmberBg ?? this.warningAmberBg,
      dangerRose: dangerRose ?? this.dangerRose,
      dangerRoseBg: dangerRoseBg ?? this.dangerRoseBg,
      infoBlue: infoBlue ?? this.infoBlue,
      infoBlueBg: infoBlueBg ?? this.infoBlueBg,
    );
  }

  @override
  ErpSemanticColors lerp(ThemeExtension<ErpSemanticColors>? other, double t) {
    if (other is! ErpSemanticColors) return this;
    return ErpSemanticColors(
      profitGreen: Color.lerp(profitGreen, other.profitGreen, t)!,
      profitGreenBg: Color.lerp(profitGreenBg, other.profitGreenBg, t)!,
      warningAmber: Color.lerp(warningAmber, other.warningAmber, t)!,
      warningAmberBg: Color.lerp(warningAmberBg, other.warningAmberBg, t)!,
      dangerRose: Color.lerp(dangerRose, other.dangerRose, t)!,
      dangerRoseBg: Color.lerp(dangerRoseBg, other.dangerRoseBg, t)!,
      infoBlue: Color.lerp(infoBlue, other.infoBlue, t)!,
      infoBlueBg: Color.lerp(infoBlueBg, other.infoBlueBg, t)!,
    );
  }
}

extension ErpThemeContext on BuildContext {
  ErpSemanticColors get erpColors =>
      Theme.of(this).extension<ErpSemanticColors>() ?? ErpSemanticColors.light;
}

class AppTheme {
  static const Color _seed = Color(0xFF4F46E5);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.light,
      surface: Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF7F8FA),
      extensions: const [ErpSemanticColors.light],
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFECEFF4), width: 0.9),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: Color(0xFF0F172A),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF1F5F9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _seed, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFBE123C), width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFBE123C), width: 1.4),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: const BorderSide(color: Color(0xFFE2E8F0), width: 0.7),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFECEFF4),
        thickness: 0.8,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        height: 64,
        indicatorColor: const Color(0xFFEEF2FF),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? _seed : const Color(0xFF64748B),
          );
        }),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
      surface: const Color(0xFF121826),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0B0F17),
      extensions: const [ErpSemanticColors.dark],
      cardTheme: CardThemeData(
        elevation: 0,
        color: const Color(0xFF121826),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF1E293B), width: 0.9),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0B0F17),
        foregroundColor: Color(0xFFF8FAFC),
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: Color(0xFFF8FAFC),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1A2234),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xFF121826),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: const BorderSide(color: Color(0xFF1E293B), width: 0.7),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF1E293B),
        thickness: 0.8,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0F1623),
        surfaceTintColor: Colors.transparent,
        height: 64,
        elevation: 0,
      ),
    );
  }
}
