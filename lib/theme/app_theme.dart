import 'package:flutter/material.dart';

abstract final class AppColors {
  static const maroon = Color(0xFF86263B);
  static const deepMaroon = Color(0xFF70132D);
  static const cream = Color(0xFFFCF7E8);
  static const surface = Color(0xFFEFE5CF);
  static const ink = Color(0xFF513B32);
  static const mutedText = Color(0xFF6F6468);
  static const fieldBorder = Color(0xFFE6D9D2);
  static const purple = Color(0xFF795582);
  static const logoBackground = Color(0xFFFFEFCF);
  static const rose = Color(0xFFF8E5E8);
  static const sand = Color(0xFFFAEED9);
  static const lavender = Color(0xFFF0E7F5);
  static const blue = Color(0xFFE6EDF6);
  static const green = Color(0xFFEAF0E1);
  static const blush = Color(0xFFF7E5E2);
  static const errorText = Color(0xFFB3261E);
  static const errorFill = Color(0xFFFDECEA);
  static const errorBorder = Color(0xFFF4C7C3);
  static const disabledButton = Color(0xFFB36A80);
}

abstract final class AppShape {
  static const control = BorderRadius.all(Radius.circular(14));
  static const card = BorderRadius.all(Radius.circular(18));
  static const floating = BorderRadius.all(Radius.circular(22));
  static const navigation = BorderRadius.vertical(top: Radius.circular(22));
}

abstract final class AppSpace {
  static const compact = 8.0;
  static const gap = 12.0;
  static const gutter = 16.0;
  static const section = 24.0;
}

abstract final class AppShadows {
  static const subtle = [
    BoxShadow(color: Color(0x0F40202A), blurRadius: 8, offset: Offset(0, 2)),
  ];
  static const standard = [
    BoxShadow(color: Color(0x1840202A), blurRadius: 12, offset: Offset(0, 4)),
  ];
  static const floating = [
    BoxShadow(color: Color(0x2440202A), blurRadius: 18, offset: Offset(0, 6)),
  ];
}

abstract final class AppType {
  static const section = TextStyle(
    fontSize: 21,
    fontWeight: FontWeight.w700,
    letterSpacing: -.35,
    color: AppColors.ink,
  );
  static const cardTitle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    height: 1.18,
    color: AppColors.ink,
  );
  static const caption = TextStyle(
    fontSize: 11,
    height: 1.3,
    color: AppColors.mutedText,
  );
  static const heroHeading = TextStyle(
    color: AppColors.surface,
    fontSize: 29,
    height: 1.13,
    fontWeight: FontWeight.w800,
    letterSpacing: -.5,
  );
  static const heroName = TextStyle(
    color: AppColors.surface,
    fontSize: 22,
    height: 1.2,
    fontWeight: FontWeight.w700,
  );
  static const heroSubtitle = TextStyle(
    color: AppColors.surface,
    fontSize: 14,
    height: 1.4,
  );
}

abstract final class AppTheme {
  static OutlineInputBorder _border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: AppShape.control,
        borderSide: BorderSide(color: color, width: width),
      );

  static const cardShape = RoundedRectangleBorder(borderRadius: AppShape.card);

  static final primaryButton = ElevatedButton.styleFrom(
    backgroundColor: AppColors.maroon,
    foregroundColor: AppColors.surface,
    disabledBackgroundColor: AppColors.disabledButton,
    disabledForegroundColor: AppColors.surface,
    elevation: 0,
    minimumSize: const Size(64, 48),
    shape: const RoundedRectangleBorder(borderRadius: AppShape.control),
  );

  static final light = _build();
  static final dark = _buildDark();

  static ThemeData _buildDark() {
    const background = Color(0xFF141418);
    const surface = Color(0xFF25252D);
    const ink = Color(0xFFF5F2EE);
    const muted = Color(0xFFB5B1B9);
    const accent = Color(0xFFC77C91);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
        ).copyWith(
          primary: accent,
          onPrimary: background,
          surface: surface,
          onSurface: ink,
          onSurfaceVariant: muted,
          surfaceTint: Colors.transparent,
        );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      cardTheme: light.cardTheme.copyWith(color: surface),
      dialogTheme: light.dialogTheme.copyWith(backgroundColor: surface),
      appBarTheme: light.appBarTheme.copyWith(
        backgroundColor: background,
        foregroundColor: ink,
      ),
      iconTheme: const IconThemeData(color: accent),
      listTileTheme: const ListTileThemeData(iconColor: accent),
      inputDecorationTheme: light.inputDecorationTheme.copyWith(
        fillColor: surface,
        prefixIconColor: accent,
        suffixIconColor: muted,
        hintStyle: const TextStyle(color: muted),
        border: _border(scheme.outline),
        enabledBorder: _border(scheme.outline),
        focusedBorder: _border(accent, 1.6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: primaryButton.copyWith(
          backgroundColor: const WidgetStatePropertyAll(accent),
          foregroundColor: const WidgetStatePropertyAll(background),
        ),
      ),
      filledButtonTheme: light.filledButtonTheme,
      outlinedButtonTheme: light.outlinedButtonTheme,
    );
  }

  static ThemeData _build() {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.maroon).copyWith(
      primary: AppColors.maroon,
      onPrimary: AppColors.surface,
      primaryContainer: AppColors.rose,
      onPrimaryContainer: AppColors.deepMaroon,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.mutedText,
      outline: AppColors.mutedText,
      outlineVariant: AppColors.fieldBorder,
      error: AppColors.errorText,
      errorContainer: AppColors.errorFill,
      surfaceTint: Colors.transparent,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.cream,
      canvasColor: AppColors.surface,
      dividerColor: AppColors.fieldBorder,
      textTheme: base.textTheme.copyWith(
        titleLarge: AppType.section,
        bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.35),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      iconTheme: const IconThemeData(color: AppColors.maroon),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.maroon,
        foregroundColor: AppColors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Color(0x2440202A),
        elevation: 1,
        shape: cardShape,
      ),
      drawerTheme: const DrawerThemeData(backgroundColor: AppColors.surface),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: AppShape.floating),
      ),
      listTileTheme: const ListTileThemeData(iconColor: AppColors.maroon),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        prefixIconColor: AppColors.maroon,
        suffixIconColor: AppColors.mutedText,
        hintStyle: const TextStyle(color: AppColors.mutedText),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: _border(AppColors.fieldBorder),
        enabledBorder: _border(AppColors.fieldBorder),
        focusedBorder: _border(AppColors.maroon, 1.6),
        errorBorder: _border(AppColors.errorText),
        focusedErrorBorder: _border(AppColors.errorText, 1.6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: primaryButton),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const RoundedRectangleBorder(borderRadius: AppShape.control),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          side: const BorderSide(color: AppColors.fieldBorder),
          shape: const RoundedRectangleBorder(borderRadius: AppShape.control),
        ),
      ),
    );
  }
}
