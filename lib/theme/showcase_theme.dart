import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Visual tokens for the assigned Showcase screens. Applied only in their trees.
abstract final class ShowcaseColors {
  static const burgundy = Color(0xFF86263B);
  static const paperCream = Color(0xFFFCF7E8);
  static const lavender = Color(0xFFAB8BB9);
  static const pastelPink = Color(0xFFF4B4BF);
  static const goldenYellow = Color(0xFFF8BE48);
  static const oliveGreen = Color(0xFF788B49);

  static const surface = AppColors.surface;
  static const border = AppColors.fieldBorder;
  static const ink = AppColors.ink;
  static const muted = AppColors.mutedText;

  static const paperGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [paperCream, Color(0xFFFFF0E6)],
  );
}

class ShowcaseTheme extends StatelessWidget {
  const ShowcaseTheme({super.key, required this.child});

  final Widget child;

  static TextStyle heading({double size = 26}) => TextStyle(
    fontFamily: 'Showcase Playfair Display',
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: ShowcaseColors.burgundy,
    height: 1.15,
  );

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    if (base.brightness == Brightness.dark) {
      final text = base.textTheme.apply(fontFamily: 'Showcase Poppins');
      TextStyle title(double size) =>
          heading(size: size).copyWith(color: base.colorScheme.primary);
      return Theme(
        data: base.copyWith(
          textTheme: text.copyWith(
            headlineSmall: title(26),
            titleLarge: title(22),
            titleMedium: title(17),
          ),
          appBarTheme: base.appBarTheme.copyWith(
            titleTextStyle: title(22),
            centerTitle: true,
          ),
        ),
        child: child,
      );
    }
    final scheme = base.colorScheme.copyWith(
      primary: ShowcaseColors.burgundy,
      onPrimary: ShowcaseColors.surface,
      surface: ShowcaseColors.surface,
      onSurface: ShowcaseColors.ink,
      outlineVariant: ShowcaseColors.border,
      surfaceTint: Colors.transparent,
    );
    final body = base.textTheme.apply(fontFamily: 'Showcase Poppins');
    final inputBorder = const OutlineInputBorder(
      borderRadius: AppShape.control,
      borderSide: BorderSide(color: ShowcaseColors.border),
    );
    final focusedBorder = inputBorder.copyWith(
      borderSide: const BorderSide(color: ShowcaseColors.burgundy, width: 1.6),
    );
    return Theme(
      data: base.copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: ShowcaseColors.paperCream,
        dividerColor: ShowcaseColors.border,
        textTheme: body.copyWith(
          headlineSmall: heading(),
          titleLarge: heading(size: 22),
          titleMedium: heading(size: 17),
        ),
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: ShowcaseColors.paperCream,
          foregroundColor: ShowcaseColors.burgundy,
          titleTextStyle: heading(size: 22),
          centerTitle: true,
        ),
        inputDecorationTheme: base.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: ShowcaseColors.surface,
          border: inputBorder,
          enabledBorder: inputBorder,
          focusedBorder: focusedBorder,
          prefixIconColor: ShowcaseColors.burgundy,
        ),
      ),
      child: child,
    );
  }
}
