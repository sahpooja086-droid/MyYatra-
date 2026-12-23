import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/showcase_theme.dart';
import 'myyatra_logo.dart';

/// Removes the loading view immediately and fades in the already-selected
/// destination. Never holds an outgoing authenticated view in the tree.
class StartupPresentation extends StatefulWidget {
  const StartupPresentation({super.key, required this.destination});

  final Widget? destination;

  @override
  State<StartupPresentation> createState() => _StartupPresentationState();
}

class _StartupPresentationState extends State<StartupPresentation> {
  late bool _started = widget.destination != null;

  @override
  void didUpdateWidget(StartupPresentation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.destination != null) _started = true;
  }

  @override
  Widget build(BuildContext context) {
    final screen = widget.destination;
    if (!_started) return const StartupSplash();
    final still = MediaQuery.disableAnimationsOf(context);
    // Later token refreshes must hide protected content without replaying launch.
    if (screen == null) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: still
              ? const Text('Checking administrator authorization…')
              : CircularProgressIndicator(
                  semanticsLabel: 'Checking administrator authorization',
                  color: Theme.of(context).colorScheme.primary,
                ),
        ),
      );
    }
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1.0 : .5, end: 1.0),
        duration: still ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        child: screen,
        builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
      ),
    );
  }
}

/// Display only while the existing startup gate is waiting for a result.
class StartupSplash extends StatelessWidget {
  const StartupSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Theme.of(context).scaffoldBackgroundColor,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final compact = bounds.maxHeight < 540;
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bounds.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CustomPaint(
                        size: Size(bounds.maxWidth, compact ? 36 : 94),
                        painter: const _Clouds(),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 20,
                        ),
                        child: _Brand(still: still),
                      ),
                      Column(
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: Column(
                              children: [
                                SizedBox.square(
                                  dimension: 20,
                                  child: still
                                      ? Icon(
                                          Icons.hourglass_empty_rounded,
                                          size: 20,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                        )
                                      : CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                        ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Preparing your journey...',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Showcase Poppins',
                                    fontSize: 13,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          const _Valley(),
                        ],
                      ),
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

class _Brand extends StatelessWidget {
  const _Brand({required this.still});
  final bool still;

  @override
  Widget build(BuildContext context) {
    // The complete original wordmark only has 72 source pixels across.
    final width = 72 / math.max(1.0, MediaQuery.devicePixelRatioOf(context));
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1.0 : 0.0, end: 1.0),
      duration: still ? Duration.zero : const Duration(milliseconds: 480),
      child: CustomPaint(
        painter: const _CompassRing(),
        child: SizedBox.square(
          dimension: 112,
          child: Center(
            child: SizedBox(
              width: width,
              child: const MyYatraLogo(size: MyYatraLogoSize.medium),
            ),
          ),
        ),
      ),
      builder: (context, t, mark) {
        final logo = const Interval(0, .74, curve: Curves.easeOut).transform(t);
        final copy = const Interval(.16, 1, curve: Curves.easeOut).transform(t);
        return Column(
          children: [
            Opacity(
              opacity: .65 + .35 * logo,
              child: Transform.scale(scale: .95 + .05 * logo, child: mark),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 46,
              child: Divider(
                height: 2,
                thickness: 1.5,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 18),
            Opacity(
              opacity: copy,
              child: Column(
                children: [
                  Text(
                    MyYatraLogo.tagline,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Showcase Poppins',
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Your journey. Your Nepal.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Showcase Poppins',
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

// Decorative compass ticks surround the mark without touching its pixels.
class _CompassRing extends CustomPainter {
  const _CompassRing();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = ShowcaseColors.burgundy.withValues(alpha: .24);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.drawCircle(Offset.zero, 48, line);
    for (var i = 0; i < 32; i++) {
      final cardinal = i % 8 == 0;
      line.color = cardinal
          ? ShowcaseColors.goldenYellow
          : ShowcaseColors.burgundy.withValues(alpha: .3);
      line.strokeWidth = cardinal ? 2 : 1;
      canvas.drawLine(
        const Offset(0, -51),
        Offset(0, cardinal ? -56 : -53),
        line,
      );
      canvas.rotate(math.pi / 16);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CompassRing oldDelegate) => false;
}

class _Clouds extends CustomPainter {
  const _Clouds();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ShowcaseColors.lavender.withValues(alpha: .10);
    final span = (size.width * .32).clamp(0.0, 200.0);
    for (final right in [false, true]) {
      canvas.save();
      canvas.translate(
        right ? size.width : 0,
        size.height * (right ? .92 : .72),
      );
      canvas.scale(right ? -span : span, size.height * .38);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(1, 0)
          ..quadraticBezierTo(.94, -.25, .71, -.19)
          ..cubicTo(.65, -.68, .48, -.73, .34, -.51)
          ..quadraticBezierTo(.17, -1.2, 0, -.85)
          ..close(),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Clouds oldDelegate) => false;
}

class _Valley extends StatelessWidget {
  const _Valley();
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 850),
      child: AspectRatio(
        aspectRatio: 3,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/showcase/himalayan-temple.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            ),
            Align(
              alignment: Alignment(-.48, .88),
              child: Icon(
                Icons.hiking_rounded,
                size: 24,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
