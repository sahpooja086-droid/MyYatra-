part of 'paper_dashboard.dart';

class PaperPage extends StatelessWidget {
  const PaperPage({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          fontFamily: 'Showcase Poppins',
          color: _ink,
          fontSize: 14,
        ),
        child: child,
      ),
    ),
  );
}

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
    required this.onSaved,
    required this.onSetup,
    required this.onDna,
    required this.onPreferences,
    required this.onSettings,
    required this.onPrivacy,
    required this.onRefresh,
    required this.onSignOut,
  });
  final String name, travelerType, progress;
  final String? photoUrl;
  final bool preferencesOnly;
  final VoidCallback onEdit,
      onHistory,
      onSaved,
      onDna,
      onPreferences,
      onSettings,
      onPrivacy,
      onSignOut;
  final VoidCallback? onSetup, onRefresh;

  Widget _avatar() {
    final words = name.trim().split(RegExp(r'\s+'));
    final initials = [
      words.first,
      if (words.length > 1) words.last,
    ].map((word) => word.characters.take(1).toString()).join().toUpperCase();
    final fallback = Center(
      child: Text(
        initials,
        style: const TextStyle(
          fontFamily: 'Showcase Playfair Display',
          fontSize: 21,
          fontWeight: FontWeight.bold,
          color: _burgundy,
        ),
      ),
    );
    final url = photoUrl?.trim();
    return CircleAvatar(
      radius: 29,
      backgroundColor: dashboardPaper,
      child: ClipOval(
        child: SizedBox.square(
          dimension: 54,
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
    );
  }

  Widget _cover() => DecoratedBox(
    decoration: BoxDecoration(
      color: _burgundy,
      borderRadius: BorderRadius.circular(22),
      boxShadow: const [_shadow],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Stack(
        children: [
          const Positioned(
            right: 0,
            bottom: 0,
            width: 154,
            height: 72,
            child: CustomPaint(painter: _MountainAccent()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  button: true,
                  label: 'Traveler Type',
                  child: Material(
                    textStyle: const TextStyle(fontFamily: 'Showcase Poppins'),
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onDna,
                      child: Row(
                        children: [
                          _avatar(),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Showcase Playfair Display',
                                    fontSize: 21,
                                    fontWeight: FontWeight.bold,
                                    height: 1.15,
                                    color: _card,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  travelerType,
                                  style: const TextStyle(
                                    color: dashboardPaper,
                                    fontSize: 13,
                                  ),
                                ),
                                if (preferencesOnly)
                                  const Text(
                                    'Preferences only',
                                    style: TextStyle(
                                      color: Color(0xFFFFDEA0),
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: dashboardPaper,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Divider(height: 16, color: Color(0x48FCF7E8)),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text(
                      progress,
                      style: const TextStyle(
                        color: dashboardPaper,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _card,
                        side: const BorderSide(color: Color(0x99FCF7E8)),
                        textStyle: const TextStyle(
                          fontFamily: 'Showcase Poppins',
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(48, 36),
                        tapTargetSize: MaterialTapTargetSize.padded,
                      ),
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit Profile'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PaperPage(
      child: SingleChildScrollView(
        key: const PageStorageKey('passport'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'My Travel Passport',
              style: TextStyle(
                fontFamily: 'Showcase Playfair Display',
                fontWeight: FontWeight.bold,
                fontSize: 26,
                color: _ink,
              ),
            ),
            const SizedBox(height: 12),
            _cover(),
            const SizedBox(height: 18),
            const PaperHeading('My Travels'),
            const SizedBox(height: 10),
            PaperGroup(
              children: [
                PaperAction(
                  'Travel History',
                  Icons.route_outlined,
                  onHistory,
                  accent: _gold,
                ),
                PaperAction('Favourites', Icons.favorite_border, onSaved),
                if (onSetup case final setup?)
                  PaperAction(
                    'Set Up Visited Districts',
                    Icons.pin_drop_outlined,
                    setup,
                    accent: _olive,
                  ),
                PaperAction(
                  'View Travel Preferences',
                  Icons.tune_outlined,
                  onPreferences,
                  accent: _lavender,
                ),
              ],
            ),
            const SizedBox(height: 18),
            const PaperHeading('Account & Settings'),
            const SizedBox(height: 10),
            PaperGroup(
              children: [
                PaperAction('Settings', Icons.settings_outlined, onSettings),
                PaperAction(
                  'Privacy Policy',
                  Icons.privacy_tip_outlined,
                  onPrivacy,
                  accent: _lavender,
                ),
                if (onRefresh case final refresh?)
                  PaperAction(
                    'Refresh Authorization',
                    Icons.refresh,
                    refresh,
                    accent: _olive,
                  ),
              ],
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _burgundy,
                side: const BorderSide(color: _burgundy),
                minimumSize: const Size(0, 48),
                textStyle: const TextStyle(
                  fontFamily: 'Showcase Poppins',
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: onSignOut,
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
            ),
          ],
        ),
      ),
    );
  }
}
