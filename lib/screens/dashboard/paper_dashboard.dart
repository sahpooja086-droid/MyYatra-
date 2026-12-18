import 'package:flutter/material.dart';

import '../../models/journey_dna.dart';
import '../../widgets/myyatra_logo.dart';

const dashboardPaper = Color(0xFFFCF7E8);
const _burgundy = Color(0xFF86263B);
const _ink = Color(0xFF491522);
const _muted = Color(0xFF624A45);
const _card = Color(0xFFFFFBF5);
const _pink = Color(0xFFF4B4BF);
const _lavender = Color(0xFFAB8BB9);
const _gold = Color(0xFFF8BE48);
const _olive = Color(0xFF788B49);
const _shadow = BoxShadow(
  color: Color(0x16734A33),
  blurRadius: 12,
  offset: Offset(0, 4),
);

class PaperDashboardHeader extends StatelessWidget {
  const PaperDashboardHeader({
    super.key,
    required this.name,
    required this.loading,
    required this.onNotifications,
  });

  final String name;
  final bool loading;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 62,
          right: 0,
          height: 149,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black, Colors.black, Colors.transparent],
              stops: [0, .63, 1],
            ).createShader(bounds),
            child: Image.asset(
              'assets/showcase/himalayan-temple.png',
              alignment: Alignment.bottomRight,
              fit: BoxFit.fitWidth,
              opacity: const AlwaysStoppedAnimation(.64),
              excludeFromSemantics: true,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 5, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const MyYatraLogo(size: MyYatraLogoSize.medium),
                  const Spacer(),
                  _HeaderButton(
                    tooltip: 'Open navigation menu',
                    icon: Icons.menu_rounded,
                    onTap: () => Scaffold.of(context).openDrawer(),
                  ),
                  const SizedBox(width: 8),
                  _HeaderButton(
                    tooltip: 'Notifications',
                    icon: Icons.notifications_none_rounded,
                    onTap: onNotifications,
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text.rich(
                TextSpan(
                  text: loading ? 'Namaste!' : 'Namaste, ',
                  children: [
                    if (!loading)
                      TextSpan(
                        text: '$name,',
                        style: const TextStyle(color: _burgundy),
                      ),
                  ],
                ),
                style: const TextStyle(
                  fontFamily: 'Showcase Playfair Display',
                  fontSize: 29,
                  color: _ink,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Where would you like to explore today?',
                style: TextStyle(color: _muted, fontSize: 14),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _card,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: _burgundy),
      ),
    );
  }
}

class PaperJourneyCard extends StatelessWidget {
  const PaperJourneyCard({
    super.key,
    required this.visits,
    required this.total,
    required this.count,
    required this.onTap,
  });

  final AsyncSnapshot<Set<String>> visits;
  final int total;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ready = visits.hasData && !visits.hasError;
    final progress = ready && total > 0 ? count / total : 0.0;
    return _PaperCard(
      onTap: onTap,
      child: Stack(
        children: [
          const Positioned(
            right: 0,
            left: 65,
            bottom: 0,
            height: 66,
            child: CustomPaint(painter: _MountainAccent()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Expanded(child: PaperHeading('Your Travel Journey')),
                    Icon(Icons.chevron_right, color: _burgundy),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (ready)
                            Text.rich(
                              TextSpan(
                                text: '$count',
                                children: [
                                  TextSpan(
                                    text: ' / $total',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      color: _muted,
                                    ),
                                  ),
                                ],
                              ),
                              style: const TextStyle(
                                color: _burgundy,
                                fontSize: 35,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                            ),
                          Text(
                            ready
                                ? 'Districts Visited'
                                : visits.hasError
                                ? 'Travel history could not load'
                                : visits.connectionState ==
                                      ConnectionState.waiting
                                ? 'Loading travel history…'
                                : 'Travel history unavailable',
                            style: const TextStyle(
                              color: _muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (ready) ...[
                      const SizedBox(width: 8),
                      SizedBox.square(
                        dimension: 68,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CircularProgressIndicator(
                              value: progress,
                              color: _burgundy,
                              backgroundColor: const Color(0xFFF0DFD6),
                              strokeWidth: 5,
                              semanticsLabel: 'District exploration progress',
                              semanticsValue: '${(progress * 100).round()}%',
                            ),
                            const Icon(
                              Icons.hiking_rounded,
                              color: _burgundy,
                              size: 30,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PaperTravelStyleCard extends StatelessWidget {
  const PaperTravelStyleCard({
    super.key,
    required this.travelerType,
    required this.result,
    required this.hasError,
    required this.onTap,
  });

  final String? travelerType;
  final JourneyDna? result;
  final bool hasError;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title =
        travelerType ??
        (hasError
            ? 'Journey DNA unavailable'
            : result == null
            ? 'Finding your travel style…'
            : 'Discover your travel style');
    final insight = switch (result?.leadingCategory) {
      'Nature' => 'Natural landscapes lead your travel style.',
      'Adventure' => 'Adventure leads your travel style.',
      'Culture' => 'Cultural experiences lead your travel style.',
      'Historical' => 'History leads your travel style.',
      'Food' => 'Food experiences lead your travel style.',
      'Religious/Spiritual' => 'Spiritual experiences lead your travel style.',
      _ when result?.basis == JourneyDnaBasis.preferencesOnly =>
        'Your preferences span several kinds of experiences.',
      _ when travelerType != null && result != null =>
        'Your travel style spans several kinds of experiences.',
      _ when travelerType != null => 'View your saved traveler personality.',
      _ when hasError => 'Open Journey DNA to try again.',
      _ when result == null => 'Based on your travel history and preferences.',
      _ => 'Add visits or preferences to reveal your traveler type.',
    };
    return _PaperCard(
      color: _burgundy,
      onTap: onTap,
      child: Stack(
        children: [
          const Positioned(
            right: 0,
            bottom: 0,
            width: 130,
            height: 68,
            child: CustomPaint(painter: _MountainAccent(route: true)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 15, 18, 17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'YOUR TRAVEL STYLE',
                        style: TextStyle(
                          color: Color(0xFFFFE0E4),
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: _card, size: 20),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Showcase Playfair Display',
                    color: _card,
                    fontWeight: FontWeight.w700,
                    fontSize: 24,
                    height: 1.12,
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(right: 72),
                  child: Text(
                    insight,
                    style: const TextStyle(
                      color: _card,
                      fontSize: 13,
                      shadows: [Shadow(color: _ink, blurRadius: 3)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PaperExploreSection extends StatelessWidget {
  const PaperExploreSection({
    super.key,
    required this.onBegin,
    required this.onRecommendations,
    required this.onDistricts,
    required this.onExplorationGaps,
    required this.onSeeAll,
  });

  final VoidCallback onBegin;
  final VoidCallback onRecommendations;
  final VoidCallback onDistricts;
  final VoidCallback onExplorationGaps;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: PaperHeading('Explore Your Way')),
            TextButton(onPressed: onSeeAll, child: const Text('See All')),
          ],
        ),
        const SizedBox(height: 6),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _shortcut(
                  'Begin a Yatra',
                  Icons.hiking_outlined,
                  _pink,
                  onBegin,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _shortcut(
                  'For You',
                  Icons.auto_awesome_outlined,
                  _gold,
                  onRecommendations,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _shortcut(
                  'District Map',
                  Icons.map_outlined,
                  _lavender,
                  onDistricts,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _shortcut(
                  'Exploration Gaps',
                  Icons.track_changes,
                  _olive,
                  onExplorationGaps,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _shortcut(
    String title,
    IconData icon,
    Color accent,
    VoidCallback onTap,
  ) {
    return _PaperCard(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 76),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: 36,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      accent.withValues(alpha: .27),
                      _card,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Center(child: Icon(icon, size: 19, color: _ink)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    textAlign: TextAlign.left,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      height: 1.15,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const SizedBox(
                width: 20,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Icon(Icons.chevron_right, size: 17, color: _burgundy),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PaperHeading extends StatelessWidget {
  const PaperHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: const TextStyle(
      fontFamily: 'Showcase Playfair Display',
      fontSize: 20,
      color: _ink,
      fontWeight: FontWeight.w700,
      height: 1.2,
    ),
  );
}

class _PaperCard extends StatelessWidget {
  const _PaperCard({
    required this.onTap,
    required this.child,
    this.color = _card,
  });

  final VoidCallback onTap;
  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(22));
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: radius,
        boxShadow: [_shadow],
      ),
      child: Material(
        color: color,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

class _MountainAccent extends CustomPainter {
  const _MountainAccent({this.route = false});

  final bool route;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 130, size.height / 85);
    final mountains = Path()
      ..moveTo(0, 85)
      ..lineTo(39, 63)
      ..lineTo(49, 67)
      ..lineTo(91, 41)
      ..lineTo(110, 56)
      ..lineTo(130, 51)
      ..lineTo(130, 85)
      ..close();
    canvas.drawPath(
      mountains,
      Paint()..color = _pink.withValues(alpha: route ? .24 : .36),
    );
    if (route) {
      final trail = Path()
        ..moveTo(8, 64)
        ..cubicTo(20, 24, 46, 55, 65, 39)
        ..cubicTo(80, 19, 96, 33, 107, 19);
      final paint = Paint()
        ..color = _pink.withValues(alpha: .64)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      for (final metric in trail.computeMetrics()) {
        for (var start = 0.0; start < metric.length; start += 7) {
          canvas.drawPath(metric.extractPath(start, start + 3), paint);
        }
      }
      final pin = Path()
        ..moveTo(109, 20)
        ..quadraticBezierTo(94, 4, 109, 3)
        ..quadraticBezierTo(124, 4, 109, 20)
        ..close();
      canvas.drawPath(pin, Paint()..color = _pink);
      canvas.drawCircle(const Offset(109, 9), 3, Paint()..color = _burgundy);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MountainAccent oldDelegate) => route != oldDelegate.route;
}
