import 'package:flutter/material.dart';

import 'paper_dashboard.dart' show dashboardPaper, PaperHeading;

const _wine = Color(0xFF86263B);

const _gold = Color(0xFFF8BE48);
const _pink = Color(0xFFF4B4BF);
const _lavender = Color(0xFFAB8BB9);
const _olive = Color(0xFF788B49);
const _body = TextStyle(fontFamily: 'Showcase Poppins', fontSize: 14);
const _radius = BorderRadius.all(Radius.circular(20));

class TravelPassport extends StatelessWidget {
  const TravelPassport({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.travelerType,
    required this.preferencesOnly,
    required this.progress,
    required this.onEdit,
    required this.onHistory,
    required this.onFavourites,
    required this.onTravelerType,
    required this.onPreferences,
    required this.onSettings,
    required this.onPrivacy,
    required this.onSignOut,
    this.onSetup,
    this.onRefresh,
  });

  final String name, travelerType, progress;
  final String? photoUrl;
  final bool preferencesOnly;
  final VoidCallback onEdit,
      onHistory,
      onFavourites,
      onTravelerType,
      onPreferences;
  final VoidCallback onSettings, onPrivacy, onSignOut;
  final VoidCallback? onSetup, onRefresh;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          key: const PageStorageKey('travel-passport'),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'My Travel Passport',
                style: TextStyle(
                  fontFamily: 'Showcase Playfair Display',
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 16),
              _cover(),
              const SizedBox(height: 20),
              const PaperHeading('My Travels'),
              const SizedBox(height: 10),
              _group(context, [
                _row('Travel History', Icons.route_outlined, _gold, onHistory),
                _row('Favourites', Icons.favorite_border, _pink, onFavourites),
                _row(
                  'Traveler Type',
                  Icons.explore_outlined,
                  _lavender,
                  onTravelerType,
                ),
                if (onSetup case final setup?)
                  _row(
                    'Set Up Visited Districts',
                    Icons.pin_drop_outlined,
                    _olive,
                    setup,
                  ),
                _row(
                  'Travel Preferences',
                  Icons.tune_outlined,
                  _gold,
                  onPreferences,
                ),
              ]),
              const SizedBox(height: 20),
              const PaperHeading('Account & Settings'),
              const SizedBox(height: 10),
              _group(context, [
                _row(
                  'Settings',
                  Icons.settings_outlined,
                  _lavender,
                  onSettings,
                ),
                _row(
                  'Privacy Policy',
                  Icons.privacy_tip_outlined,
                  _olive,
                  onPrivacy,
                ),
                if (onRefresh case final refresh?)
                  _row(
                    'Refresh authorization',
                    Icons.refresh_rounded,
                    _pink,
                    refresh,
                  ),
              ]),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onSignOut,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _wine,
                  side: const BorderSide(color: _wine),
                  textStyle: _body.copyWith(fontWeight: FontWeight.w600),
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cover() => Container(
    clipBehavior: Clip.antiAlias,
    decoration: const BoxDecoration(
      color: _wine,
      borderRadius: _radius,
      boxShadow: [
        BoxShadow(
          color: Color(0x2086263B),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Stack(
      children: [
        const Positioned(
          right: 0,
          bottom: 0,
          width: 205,
          height: 78,
          child: CustomPaint(painter: _Himalaya()),
        ),
        const Positioned(
          right: 12,
          top: 12,
          child: ExcludeSemantics(
            child: Icon(
              Icons.explore_outlined,
              color: Color(0x45FCF7E8),
              size: 40,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Column(
            children: [
              Row(
                children: [
                  _avatar(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Showcase Playfair Display',
                              fontWeight: FontWeight.bold,
                              color: dashboardPaper,
                              fontSize: 23,
                              height: 1.18,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            travelerType,
                            style: _body.copyWith(
                              color: dashboardPaper,
                              fontSize: 13,
                            ),
                          ),
                          if (preferencesOnly)
                            Text(
                              'Preferences only',
                              style: _body.copyWith(
                                color: const Color(0xFFFFDEA0),
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 22, color: Color(0x4DFCF7E8)),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      progress,
                      style: _body.copyWith(
                        color: dashboardPaper,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: dashboardPaper,
                        foregroundColor: _wine,
                        minimumSize: const Size(48, 36),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        textStyle: _body.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit Profile'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _avatar() {
    final words = name.trim().split(RegExp(r'\s+'));
    final initials = [
      words.first,
      if (words.length > 1) words.last,
    ].map((word) => word.characters.take(1)).join().toUpperCase();
    final fallback = Center(
      child: Text(
        initials,
        style: const TextStyle(
          fontFamily: 'Showcase Playfair Display',
          fontSize: 22,
          fontWeight: FontWeight.bold,
          color: _wine,
        ),
      ),
    );
    final url = photoUrl?.trim();
    return ExcludeSemantics(
      child: Container(
        width: 66,
        height: 66,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFFFDEA0)),
        ),
        child: ClipOval(
          child: ColoredBox(
            color: dashboardPaper,
            child: url == null || url.isEmpty
                ? fallback
                : Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback,
                    frameBuilder: (_, child, frame, _) =>
                        frame == null ? fallback : child,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _group(BuildContext context, List<Widget> rows) => Material(
    color: Theme.of(context).colorScheme.surface,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: _radius,
      side: BorderSide(color: Color(0x20A36F59)),
    ),
    child: Column(
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            const Divider(
              height: 1,
              indent: 58,
              endIndent: 16,
              color: Color(0x20A36F59),
            ),
          row,
        ],
      ],
    ),
  );

  Widget _row(String label, IconData icon, Color accent, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: accent.withValues(alpha: .26),
                child: Icon(icon, color: _wine, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: _body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const Icon(Icons.chevron_right, color: _wine, size: 20),
            ],
          ),
        ),
      );
}

class _Himalaya extends CustomPainter {
  const _Himalaya();
  @override
  void paint(Canvas canvas, Size size) {
    final ridge = Path()
      ..moveTo(0, 78)
      ..lineTo(49, 52)
      ..lineTo(65, 57)
      ..lineTo(113, 22)
      ..lineTo(128, 33)
      ..lineTo(160, 7)
      ..lineTo(190, 31)
      ..lineTo(205, 24)
      ..lineTo(205, 78)
      ..close();
    canvas.drawPath(ridge, Paint()..color = const Color(0x24F4B4BF));
    canvas.drawPath(
      Path()
        ..moveTo(68, 78)
        ..lineTo(139, 44)
        ..lineTo(166, 52)
        ..lineTo(205, 26)
        ..lineTo(205, 78)
        ..close(),
      Paint()..color = const Color(0x3886263B),
    );
  }

  @override
  bool shouldRepaint(_Himalaya oldDelegate) => false;
}
