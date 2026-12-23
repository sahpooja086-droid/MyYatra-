import 'package:flutter/material.dart';

import '../../theme/showcase_theme.dart';
import '../../widgets/myyatra_logo.dart';

/// Keeps authentication styling local to the signed-out experience.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.heading,
    required this.subtitle,
    required this.child,
    this.administrator = false,
    this.showBack = false,
    this.compact = false,
  });

  final String heading;
  final String subtitle;
  final Widget child;
  final bool administrator;
  final bool showBack;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return ShowcaseTheme(
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: showBack
            ? AppBar(scrolledUnderElevation: 0, elevation: 0)
            : null,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final narrow = bounds.maxWidth < 360;
              final dense = compact || keyboard || bounds.maxHeight < 620;
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bounds.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SizedBox(height: dense ? 16 : 28),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 488),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: narrow ? 20 : 28,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _AuthHeader(
                                heading: heading,
                                subtitle: subtitle,
                                dense: dense,
                                narrow: narrow,
                                administrator: administrator,
                                tagline: !compact && !administrator,
                              ),
                              child,
                            ],
                          ),
                        ),
                      ),
                      if (keyboard)
                        const SizedBox(height: 24)
                      else
                        const _AuthLandscape(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AuthHeader extends StatelessWidget {
  const _AuthHeader({
    required this.heading,
    required this.subtitle,
    required this.dense,
    required this.narrow,
    required this.administrator,
    required this.tagline,
  });
  final String heading;
  final String subtitle;
  final bool dense;
  final bool narrow;
  final bool administrator;
  final bool tagline;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const MyYatraLogo(size: MyYatraLogoSize.medium),
      if (tagline) ...[
        const SizedBox(height: 8),
        Text(
          MyYatraLogo.tagline,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ],
      SizedBox(height: dense ? 16 : 28),
      if (administrator) ...[
        Icon(
          Icons.shield_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 10),
      ],
      Semantics(
        header: true,
        child: Text(
          heading,
          textAlign: TextAlign.center,
          style: ShowcaseTheme.heading(
            size: narrow
                ? 26
                : administrator
                ? 28
                : 32,
          ),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: ExcludeSemantics(
          child: CustomPaint(size: Size(114, 8), painter: _HeadingOrnament()),
        ),
      ),
      Text(
        subtitle,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 14,
          height: 1.5,
        ),
      ),
      SizedBox(height: dense ? 20 : 28),
    ],
  );
}

/// Tapered rules and a small gold diamond under each heading.
class _HeadingOrnament extends CustomPainter {
  const _HeadingOrnament();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final ink = Paint()..color = ShowcaseColors.burgundy.withValues(alpha: .58);
    canvas.translate(center.dx, center.dy);
    for (final side in [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(side * 10, -.75)
          ..lineTo(side * center.dx, 0)
          ..lineTo(side * 10, .75)
          ..close(),
        ink,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, -center.dy)
        ..lineTo(5, 0)
        ..lineTo(0, center.dy)
        ..lineTo(-5, 0)
        ..close(),
      Paint()..color = ShowcaseColors.goldenYellow,
    );
  }

  @override
  bool shouldRepaint(_HeadingOrnament oldDelegate) => false;
}

class _AuthLandscape extends StatelessWidget {
  const _AuthLandscape();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: ClipRect(
        child: Align(
          alignment: Alignment.bottomCenter,
          // Trim transparent sky while keeping the full illustration in proportion.
          heightFactor: .68,
          child: AspectRatio(
            aspectRatio: 3,
            child: Image.asset(
              'assets/showcase/himalayan-temple.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            ),
          ),
        ),
      ),
    ),
  );
}

InputDecoration authFormDecoration({
  required IconData icon,
  String? label,
  String? hint,
  Widget? suffixIcon,
}) => InputDecoration(
  labelText: label,
  hintText: hint,
  errorMaxLines: 5,
  prefixIcon: Icon(icon),
  suffixIcon: suffixIcon,
);

class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({
    super.key,
    required this.prompt,
    required this.label,
    required this.onPressed,
  });

  final String prompt;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        prompt,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 14,
        ),
      ),
      TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        child: Text(label),
      ),
    ],
  );
}
