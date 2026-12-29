import 'package:material_ui/material_ui.dart';

class AppColors {
  // Bento Pastel Ink & Accent Tokens
  static const Color inkLight = Color(0xFF141B16);
  static const Color inkDark = Color(0xFFF2F5F0);

  // Subtle Semantic Colors (tuned for crisp contrast on Light & Dark)
  static const Color primary = Color(0xFF1B3B24);
  static const Color primaryDark = Color(0xFFC6EA9F);
  static const Color accent = Color(0xFF2563EB);
  static const Color gold = Color(0xFFD97706);
  static const Color indigo = Color(0xFF4F46E5);
  static const Color income = Color(0xFF15803D);
  static const Color incomeDark = Color(0xFF4ADE80);
  static const Color expense = Color(0xFFC83226);
  static const Color expenseDark = Color(0xFFF87171);
  static const Color transfer = Color(0xFF2563EB);
  static const Color transferDark = Color(0xFF60A5FA);
  static const Color invest = Color(0xFF7C3AED);
  static const Color investDark = Color(0xFFA78BFA);
  static const Color warning = Color(0xFFD97706);

  // Bento Off-White Light Palette (#f6f7f4 canvas)
  static const Color lightBg = Color(0xFFF6F7F4);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFEDF0E8);
  static const Color lightBorder = Color(0xFFE5EAE0);
  static const Color lightTextPrimary = Color(0xFF141B16);
  static const Color lightTextSecondary = Color(0xFF667068);

  // Bento Pine-Black Dark Palette (#0c110e canvas)
  static const Color darkBg = Color(0xFF0C110E);
  static const Color darkSurface = Color(0xFF141B17);
  static const Color darkSurfaceElevated = Color(0xFF1D2721);
  static const Color darkBorder = Color(0xFF232F28);
  static const Color darkTextPrimary = Color(0xFFF2F5F0);
  static const Color darkTextSecondary = Color(0xFF93A397);

  // 1) Hero Mint Card (#c6ea9f / #1b3b24)
  static const Color mintBgLight = Color(0xFFC6EA9F);
  static const Color mintBorderLight = Color(0xFFB5DF89);
  static const Color mintInkLight = Color(0xFF1B3B24);
  static const Color mintSubInkLight = Color(0xFF365D40);
  static const Color mintAccentLight = Color(0xFF196B35);

  static const Color mintBgDark = Color(0xFF1A3021);
  static const Color mintBorderDark = Color(0xFF2E5038);
  static const Color mintInkDark = Color(0xFFD9F4BC);
  static const Color mintSubInkDark = Color(0xFF9CC58A);
  static const Color mintAccentDark = Color(0xFF8BE06C);

  // 2) Hero Sky Blue Card (Insights / Daily Rhythm)
  static const Color skyBgLight = Color(0xFFD7EBFF);
  static const Color skyBorderLight = Color(0xFFC1DFFD);
  static const Color skyInkLight = Color(0xFF1B409B);
  static const Color skySubInkLight = Color(0xFF4769A6);
  static const Color skyBarLight = Color(0xFF93C5FD);
  static const Color skyBarActiveLight = Color(0xFF2563EB);

  static const Color skyBgDark = Color(0xFF142437);
  static const Color skyBorderDark = Color(0xFF233D5B);
  static const Color skyInkDark = Color(0xFFC9E2FF);
  static const Color skySubInkDark = Color(0xFF8BB4E7);
  static const Color skyBarDark = Color(0xFF2E5787);
  static const Color skyBarActiveDark = Color(0xFF60A5FA);

  // 3) Hero Warm Peach Card (To-Do / Recurring Bills)
  static const Color peachBgLight = Color(0xFFFAD8BE);
  static const Color peachBorderLight = Color(0xFFF2C6A5);
  static const Color peachInkLight = Color(0xFF5A2510);
  static const Color peachSubInkLight = Color(0xFF8C4D2E);
  static const Color peachAccentLight = Color(0xFF9A3D17);

  static const Color peachBgDark = Color(0xFF2E1E16);
  static const Color peachBorderDark = Color(0xFF4B3224);
  static const Color peachInkDark = Color(0xFFFDE3CD);
  static const Color peachSubInkDark = Color(0xFFD6A585);
  static const Color peachAccentDark = Color(0xFFFB923C);

  // 4) Bento Soft Lavender Card (Investments / FX Portfolio)
  static const Color lavenderBgLight = Color(0xFFEAE2FF);
  static const Color lavenderBorderLight = Color(0xFFD9CCFE);
  static const Color lavenderInkLight = Color(0xFF3B1E78);
  static const Color lavenderSubInkLight = Color(0xFF6348A3);
  static const Color lavenderAccentLight = Color(0xFF7C3AED);

  static const Color lavenderBgDark = Color(0xFF201836);
  static const Color lavenderBorderDark = Color(0xFF362859);
  static const Color lavenderInkDark = Color(0xFFE4DAFF);
  static const Color lavenderSubInkDark = Color(0xFFB19CE6);
  static const Color lavenderAccentDark = Color(0xFFA78BFA);

  static Color incomeColor(bool isDark) => isDark ? incomeDark : income;
  static Color expenseColor(bool isDark) => isDark ? expenseDark : expense;
  static Color transferColor(bool isDark) => isDark ? transferDark : transfer;
  static Color investColor(bool isDark) => isDark ? investDark : invest;
}

class BentoCardColors {
  final Color bg;
  final Color border;
  final Color ink;
  final Color subInk;
  final Color pillBg;
  final Color accent;
  final Color track;

  const BentoCardColors({
    required this.bg,
    required this.border,
    required this.ink,
    required this.subInk,
    required this.pillBg,
    required this.accent,
    required this.track,
  });

  static BentoCardColors mint(bool isDark) => isDark
      ? BentoCardColors(
          bg: AppColors.mintBgDark,
          border: AppColors.mintBorderDark,
          ink: AppColors.mintInkDark,
          subInk: AppColors.mintSubInkDark,
          pillBg: const Color(0xFF102016).withValues(alpha: 0.86),
          accent: AppColors.mintAccentDark,
          track: AppColors.mintInkDark.withValues(alpha: 0.16),
        )
      : BentoCardColors(
          bg: AppColors.mintBgLight,
          border: AppColors.mintBorderLight,
          ink: AppColors.mintInkLight,
          subInk: AppColors.mintSubInkLight,
          pillBg: Colors.white.withValues(alpha: 0.80),
          accent: AppColors.mintAccentLight,
          track: AppColors.mintInkLight.withValues(alpha: 0.14),
        );

  static BentoCardColors sky(bool isDark) => isDark
      ? BentoCardColors(
          bg: AppColors.skyBgDark,
          border: AppColors.skyBorderDark,
          ink: AppColors.skyInkDark,
          subInk: AppColors.skySubInkDark,
          pillBg: const Color(0xFF0D1826).withValues(alpha: 0.86),
          accent: AppColors.skyBarActiveDark,
          track: AppColors.skyBarDark,
        )
      : BentoCardColors(
          bg: AppColors.skyBgLight,
          border: AppColors.skyBorderLight,
          ink: AppColors.skyInkLight,
          subInk: AppColors.skySubInkLight,
          pillBg: Colors.white.withValues(alpha: 0.82),
          accent: AppColors.skyBarActiveLight,
          track: AppColors.skyBarLight,
        );

  static BentoCardColors peach(bool isDark) => isDark
      ? BentoCardColors(
          bg: AppColors.peachBgDark,
          border: AppColors.peachBorderDark,
          ink: AppColors.peachInkDark,
          subInk: AppColors.peachSubInkDark,
          pillBg: const Color(0xFF1F140E).withValues(alpha: 0.84),
          accent: AppColors.peachAccentDark,
          track: AppColors.peachInkDark.withValues(alpha: 0.16),
        )
      : BentoCardColors(
          bg: AppColors.peachBgLight,
          border: AppColors.peachBorderLight,
          ink: AppColors.peachInkLight,
          subInk: AppColors.peachSubInkLight,
          pillBg: Colors.white.withValues(alpha: 0.80),
          accent: AppColors.peachAccentLight,
          track: Colors.white.withValues(alpha: 0.65),
        );

  static BentoCardColors lavender(bool isDark) => isDark
      ? BentoCardColors(
          bg: AppColors.lavenderBgDark,
          border: AppColors.lavenderBorderDark,
          ink: AppColors.lavenderInkDark,
          subInk: AppColors.lavenderSubInkDark,
          pillBg: const Color(0xFF140F24).withValues(alpha: 0.86),
          accent: AppColors.lavenderAccentDark,
          track: AppColors.lavenderInkDark.withValues(alpha: 0.16),
        )
      : BentoCardColors(
          bg: AppColors.lavenderBgLight,
          border: AppColors.lavenderBorderLight,
          ink: AppColors.lavenderInkLight,
          subInk: AppColors.lavenderSubInkLight,
          pillBg: Colors.white.withValues(alpha: 0.82),
          accent: AppColors.lavenderAccentLight,
          track: AppColors.lavenderInkLight.withValues(alpha: 0.14),
        );
}

class AppTheme {
  static const double cardRadius = 22.0;
  static const double heroRadius = 24.0;

  static const String textFontFamily = 'SF Pro Text';
  static const List<String> textFontFallback = [
    'IBMPlexSansThai',
    'SF Pro Rounded',
    'sans-serif',
  ];

  static const String roundedFontFamily = 'SF Pro Rounded';
  static const List<String> roundedFontFallback = [
    'NunitoRounded',
    'IBMPlexSansThai',
    'SF Pro Text',
    'sans-serif',
  ];

  static const TextStyle numericStyle = TextStyle(
    fontFamily: roundedFontFamily,
    fontFamilyFallback: roundedFontFallback,
    fontFeatures: [FontFeature.tabularFigures()],
    fontVariations: [FontVariation('wght', 700)],
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
  );

  static TextStyle heroNumericStyle({
    double fontSize = 34,
    Color? color,
    double letterSpacing = -1.0,
  }) {
    return TextStyle(
      fontFamily: roundedFontFamily,
      fontFamilyFallback: roundedFontFallback,
      fontFeatures: const [FontFeature.tabularFigures()],
      fontVariations: const [FontVariation('wght', 800)],
      fontWeight: FontWeight.w800,
      fontSize: fontSize,
      color: color,
      letterSpacing: letterSpacing,
      height: 1.12,
    );
  }

  static TextTheme _buildTextTheme(TextTheme base, Color primary, Color secondary) {
    TextStyle? tune(TextStyle? s, {bool rounded = false}) {
      if (s == null) return null;
      return s.copyWith(
        fontFamily: rounded ? roundedFontFamily : textFontFamily,
        fontFamilyFallback: rounded ? roundedFontFallback : textFontFallback,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: s.color ?? primary,
      );
    }

    return base.copyWith(
      displayLarge: tune(base.displayLarge, rounded: true),
      displayMedium: tune(base.displayMedium, rounded: true),
      displaySmall: tune(base.displaySmall, rounded: true),
      headlineLarge: tune(base.headlineLarge, rounded: true),
      headlineMedium: tune(base.headlineMedium, rounded: true),
      headlineSmall: tune(base.headlineSmall, rounded: true),
      titleLarge: tune(base.titleLarge, rounded: true),
      titleMedium: tune(base.titleMedium),
      titleSmall: tune(base.titleSmall),
      bodyLarge: tune(base.bodyLarge),
      bodyMedium: tune(base.bodyMedium),
      bodySmall: tune(base.bodySmall)?.copyWith(color: secondary),
      labelLarge: tune(base.labelLarge),
      labelMedium: tune(base.labelMedium),
      labelSmall: tune(base.labelSmall),
    );
  }

  static ThemeData lightTheme() {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.lightBg,
      textTheme: _buildTextTheme(
        base.textTheme,
        AppColors.lightTextPrimary,
        AppColors.lightTextSecondary,
      ),
      colorScheme: const ColorScheme.light(
        primary: AppColors.inkLight,
        secondary: AppColors.mintInkLight,
        tertiary: AppColors.skyInkLight,
        surface: AppColors.lightSurface,
        error: AppColors.expense,
        onPrimary: Colors.white,
        onSurface: AppColors.lightTextPrimary,
        outline: AppColors.lightBorder,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBg,
        foregroundColor: AppColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: roundedFontFamily,
          fontFamilyFallback: roundedFontFallback,
          fontVariations: [FontVariation('wght', 800)],
          color: AppColors.lightTextPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: AppColors.lightBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.mintInkLight, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.inkLight,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.inkLight,
          side: const BorderSide(color: AppColors.lightBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.lightSurface,
        selectedColor: AppColors.mintBgLight,
        side: const BorderSide(color: AppColors.lightBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        labelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.lightTextPrimary,
        ),
        checkmarkColor: AppColors.mintInkLight,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.inkLight;
            }
            return AppColors.lightSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return AppColors.lightTextPrimary;
          }),
          side: WidgetStateProperty.all(
            const BorderSide(color: AppColors.lightBorder),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.lightTextPrimary,
        unselectedLabelColor: AppColors.lightTextSecondary,
        indicatorColor: AppColors.mintInkLight,
        dividerColor: AppColors.lightBorder,
        labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return AppColors.lightTextSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.mintInkLight;
          }
          return AppColors.lightSurfaceElevated;
        }),
      ),
      dividerColor: AppColors.lightBorder,
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.inkLight,
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  static ThemeData darkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.darkBg,
      textTheme: _buildTextTheme(
        base.textTheme,
        AppColors.darkTextPrimary,
        AppColors.darkTextSecondary,
      ),
      colorScheme: const ColorScheme.dark(
        primary: AppColors.mintBgLight,
        secondary: AppColors.mintAccentDark,
        tertiary: AppColors.skyInkDark,
        surface: AppColors.darkSurface,
        error: AppColors.expenseDark,
        onPrimary: AppColors.mintInkLight,
        onSurface: AppColors.darkTextPrimary,
        outline: AppColors.darkBorder,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBg,
        foregroundColor: AppColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: roundedFontFamily,
          fontFamilyFallback: roundedFontFallback,
          fontVariations: [FontVariation('wght', 800)],
          color: AppColors.darkTextPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: AppColors.darkBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurfaceElevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.mintBgLight, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.mintBgLight,
          foregroundColor: AppColors.mintInkLight,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkTextPrimary,
          side: const BorderSide(color: AppColors.darkBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.darkSurface,
        selectedColor: AppColors.mintBgDark,
        side: const BorderSide(color: AppColors.darkBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        labelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.darkTextPrimary,
        ),
        checkmarkColor: AppColors.mintInkDark,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.mintBgLight;
            }
            return AppColors.darkSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.mintInkLight;
            }
            return AppColors.darkTextPrimary;
          }),
          side: WidgetStateProperty.all(
            const BorderSide(color: AppColors.darkBorder),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.mintBgLight,
        unselectedLabelColor: AppColors.darkTextSecondary,
        indicatorColor: AppColors.mintBgLight,
        dividerColor: AppColors.darkBorder,
        labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.mintInkLight;
          }
          return AppColors.darkTextSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.mintBgLight;
          }
          return AppColors.darkSurfaceElevated;
        }),
      ),
      dividerColor: AppColors.darkBorder,
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.darkSurfaceElevated,
        contentTextStyle: const TextStyle(color: AppColors.darkTextPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
