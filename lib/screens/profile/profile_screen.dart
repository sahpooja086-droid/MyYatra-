import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/user_profile.dart';
import '../../services/account_deletion_service.dart';
import '../../services/user_profile_service.dart';
import '../../theme/app_theme.dart';
import '../auth/auth_widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.auth,
    required this.firestore,
    required this.storage,
    this.onAccountDeleted,
    this.onSignOut,
  });

  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final FirebaseStorage storage;
  final VoidCallback? onAccountDeleted;
  final Future<void> Function()? onSignOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _maroon = Color(0xFF8E2442);
  static const _cream = Color(0xFFFFF8EF);
  static const _purple = Color(0xFFA482B7);

  late final UserProfileService _profiles = UserProfileService(
    auth: widget.auth,
    firestore: widget.firestore,
  );
  late final AccountDeletionService _deletion = AccountDeletionService(
    auth: widget.auth,
    firestore: widget.firestore,
    storage: widget.storage,
  );

  UserProfile? _profile;
  Object? _loadError;
  bool _loading = true;
  bool _deleting = false;
  bool _uploadingPhoto = false;
  String? _photoUrl;
  late final Stream<int> _visitedCount = _watchVisitedCount();

  Stream<int> _watchVisitedCount() {
    final uid = widget.auth.currentUser?.uid;
    if (uid == null) {
      return Stream<int>.error(
        StateError('Sign in to view travel statistics.'),
      );
    }
    return widget.firestore
        .collection('users/$uid/visits')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => doc.data()['districtId'])
              .whereType<String>()
              .where((id) => NepalDistrictDirectory.byId(id) != null)
              .toSet()
              .length,
        );
  }

  @override
  void initState() {
    super.initState();
    _photoUrl = widget.auth.currentUser?.photoURL;
    _loadProfile();
  }

  Future<void> _changePhoto() async {
    if (_uploadingPhoto || _deleting) return;
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 88,
      );
      if (image == null || !mounted) return;
      final user = widget.auth.currentUser;
      if (user == null) throw StateError('Sign in to update your photo.');
      setState(() => _uploadingPhoto = true);
      final reference = widget.storage.ref(
        'users/${user.uid}/photos/profile-${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await reference.putData(
        await image.readAsBytes(),
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final url = await reference.getDownloadURL();
      await user.updatePhotoURL(url);
      if (!mounted) return;
      setState(() => _photoUrl = url);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update your photo. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final profile = await _profiles.loadCurrentProfile();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  Future<void> _editProfile() async {
    final profile = _profile;
    if (profile == null || _deleting) return;
    final result = await Navigator.of(context).push<ProfileUpdateResult>(
      MaterialPageRoute<ProfileUpdateResult>(
        builder: (_) =>
            EditProfileScreen(initialProfile: profile, profiles: _profiles),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _profile = result.profile);
    final message = result.recommendationPreferencesChanged
        ? 'Profile saved. Journey DNA and recommendations do not have a refresh service connected yet.'
        : 'Profile updated.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _deleteAccount() async {
    if (_deleting) return;
    final shouldContinue = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permanently delete account?'),
        content: const SingleChildScrollView(
          child: Text(
            'This permanently deletes your MyYatra account, profile details, '
            'visited districts and travel history, journal entries, uploaded '
            'photos, authored reviews and ratings, Journey DNA data, and saved '
            'preferences. This action cannot be undone.\n\n'
            'Your password will be requested before deletion starts.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade800),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (shouldContinue != true || !mounted) return;

    final password = await _requestPassword();
    if (password == null || password.isEmpty || !mounted) return;

    setState(() => _deleting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _deletion.deleteCurrentAccount(password: password);
      widget.onAccountDeleted?.call();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      messenger.showSnackBar(
        const SnackBar(content: Text('Your MyYatra account was deleted.')),
      );
    } on AccountDeletionAuthFailure catch (failure) {
      if (!mounted) return;
      setState(() => _deleting = false);
      final message = failure.cause.code == 'requires-recent-login'
          ? 'Your account data was removed, but Firebase requires a fresh sign-in before it can remove the login. Sign in again and retry deletion.'
          : 'Your account data was removed, but Firebase could not remove the login. Sign in again and retry deletion.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_authDeletionMessage(error))));
    } on AccountDeletionStorageFailure {
      _showRetryableDeletionFailure(
        'Photo cleanup stopped. Some account data may already have been removed; your login is still available. Retry deletion when you are online.',
      );
    } on FirebaseException {
      _showRetryableDeletionFailure(
        'Data cleanup stopped. Some account data may already have been removed; your login is still available. Retry deletion when you are online.',
      );
    } catch (error) {
      _showRetryableDeletionFailure(
        error is StateError || error is ArgumentError
            ? error.toString().replaceFirst('Bad state: ', '')
            : 'Deletion did not finish. Your account is still available; retry account deletion when you are online.',
      );
    }
  }

  Future<String?> _requestPassword() async {
    final controller = TextEditingController();
    var obscure = true;
    try {
      return await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Confirm your password'),
            content: TextField(
              controller: controller,
              autofocus: true,
              obscureText: obscure,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (value) {
                if (value.isNotEmpty) Navigator.pop(context, value);
              },
              onChanged: (_) => setDialogState(() {}),
              decoration: InputDecoration(
                labelText: 'Current password',
                suffixIcon: IconButton(
                  tooltip: obscure ? 'Show password' : 'Hide password',
                  onPressed: () => setDialogState(() => obscure = !obscure),
                  icon: Icon(
                    obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _maroon),
                onPressed: controller.text.isEmpty
                    ? null
                    : () => Navigator.pop(context, controller.text),
                child: const Text('Verify and delete'),
              ),
            ],
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  String _authDeletionMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'That password is incorrect. No account data was deleted.';
      case 'requires-recent-login':
        return 'Please sign in again, then retry account deletion.';
      case 'network-request-failed':
        return 'Could not reach Firebase. Your account is still available; retry when you are online.';
      case 'operation-not-allowed':
        return 'Password confirmation is not available for this sign-in method. Contact support to delete your account.';
      default:
        return 'Account deletion could not finish. Your account is still available; please retry.';
    }
  }

  void _showRetryableDeletionFailure(String message) {
    if (!mounted) return;
    setState(() => _deleting = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _cream,
      appBar: AppBar(
        title: const Text('Your profile'),
        backgroundColor: _maroon,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Expanded(
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(color: _maroon),
                        )
                      : _loadError != null
                      ? _ProfileLoadError(onRetry: _loadProfile)
                      : _buildProfile(_profile!),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfile(UserProfile profile) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProfileHero(
          profile: profile,
          photoUrl: _photoUrl,
          uploading: _uploadingPhoto,
          onChangePhoto: _changePhoto,
          onSettings: _showSettings,
        ),
        const SizedBox(height: 20),
        StreamBuilder<int>(
          stream: _visitedCount,
          builder: (context, snapshot) {
            final count = snapshot.data;
            final percent = count == null
                ? null
                : (count * 100 / NepalDistrictDirectory.districts.length)
                      .round();
            return Row(
              children: [
                Expanded(
                  child: _StatCard(
                    icon: Icons.place_rounded,
                    title: 'Visited',
                    value: count?.toString() ?? '—',
                    accent: _maroon,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    icon: Icons.explore_rounded,
                    title: 'Explored',
                    value: percent == null ? '—' : '$percent%',
                    accent: _purple,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: _StatCard(
                    icon: Icons.emoji_events_rounded,
                    title: 'Badges',
                    value: '—',
                    accent: _maroon,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        _sectionHeading('Account & Settings'),
        _ProfileMenuCard(
          icon: Icons.person_outline_rounded,
          title: 'Edit Profile',
          subtitle: 'Update your personal information.',
          onTap: _deleting ? null : _editProfile,
        ),
        _ProfileMenuCard(
          icon: Icons.delete_outline_rounded,
          title: 'Delete Account',
          subtitle: 'Permanently delete your account.',
          destructive: true,
          onTap: _deleting ? null : _deleteAccount,
        ),
        _ProfileMenuCard(
          icon: Icons.tune_rounded,
          title: 'Settings',
          subtitle: 'Manage your app preferences.',
          onTap: _showSettings,
        ),
        _ProfileMenuCard(
          icon: Icons.shield_outlined,
          title: 'Privacy & Security',
          subtitle: 'Control your personal information.',
          onTap: () => _showUnavailable(
            'Privacy & Security',
            'Your profile is private to your account. You can permanently remove your account and its private travel data below.',
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeading('My Travel'),
        _ProfileMenuCard(
          icon: Icons.fingerprint_rounded,
          title: 'My Journey DNA',
          subtitle: 'Discover your travel personality.',
          onTap: () => _showUnavailable(
            'Journey DNA',
            'Your travel personality experience will appear here when it is available.',
          ),
        ),
        _ProfileMenuCard(
          icon: Icons.emoji_events_outlined,
          title: 'My Achievements',
          subtitle: 'View your travel milestones.',
          onTap: () => _showUnavailable(
            'Achievements',
            'Travel milestones are not available yet.',
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeading('Support'),
        _ProfileMenuCard(
          icon: Icons.help_outline_rounded,
          title: 'Help & Support',
          subtitle: 'Get help with your MyYatra account.',
          onTap: () => _showUnavailable(
            'Help & Support',
            'For help, contact the MyYatra team through your usual support channel.',
          ),
        ),
        _ProfileMenuCard(
          icon: Icons.info_outline_rounded,
          title: 'About MyYatra',
          subtitle: 'A little about your travel companion.',
          onTap: _showAbout,
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            onPressed: _deleting || _uploadingPhoto || widget.onSignOut == null
                ? null
                : widget.onSignOut,
            icon: const Icon(Icons.logout_rounded),
            label: const Text(
              'Log out',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: _maroon,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _sectionHeading(String title) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 10, top: 4),
    child: Text(
      title,
      style: const TextStyle(
        color: _maroon,
        fontSize: 19,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  void _showUnavailable(String title, String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  void _showSettings() =>
      _showUnavailable('Settings', 'App preferences are not available yet.');

  void _showAbout() => showAboutDialog(
    context: context,
    applicationName: 'MyYatra',
    applicationVersion: '1.0.0',
    applicationIcon: const Icon(
      Icons.landscape_rounded,
      color: _maroon,
      size: 36,
    ),
    children: const [
      Text(
        'MyYatra helps you explore Nepal, keep track of the districts you have visited, and plan your next journey.',
      ),
    ],
  );
}

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.profile,
    required this.photoUrl,
    required this.uploading,
    required this.onChangePhoto,
    required this.onSettings,
  });
  final UserProfile profile;
  final String? photoUrl;
  final bool uploading;
  final VoidCallback onChangePhoto;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 300,
    child: ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _MountainPainter()),
          Positioned(
            top: 12,
            right: 12,
            child: IconButton.filledTonal(
              onPressed: onSettings,
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Settings',
              style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: .86),
                foregroundColor: const Color(0xFF8E2442),
              ),
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Stack(
                alignment: Alignment.bottomRight,
                children: [
                  Container(
                    width: 110,
                    height: 110,
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: ClipOval(
                      child: photoUrl == null
                          ? const _DefaultAvatar()
                          : Image.network(
                              photoUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  const _DefaultAvatar(),
                            ),
                    ),
                  ),
                  Material(
                    color: const Color(0xFF8E2442),
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: uploading ? null : onChangePhoto,
                      customBorder: const CircleBorder(),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: uploading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.camera_alt_outlined,
                                color: Colors.white,
                                size: 18,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  profile.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF54283A),
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Text(
                  profile.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF684D5A),
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _DefaultAvatar extends StatelessWidget {
  const _DefaultAvatar();
  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF4E4E8),
    child: Center(
      child: Icon(Icons.person_rounded, size: 64, color: Color(0xFFA482B7)),
    ),
  );
}

class _MountainPainter extends CustomPainter {
  const _MountainPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF3D5DE), Color(0xFFFFF8EF), Color(0xFFE9DDF0)],
        ).createShader(rect),
    );
    final back = Path()
      ..moveTo(0, size.height * .58)
      ..lineTo(size.width * .22, size.height * .18)
      ..lineTo(size.width * .39, size.height * .53)
      ..lineTo(size.width * .58, size.height * .25)
      ..lineTo(size.width * .82, size.height * .58)
      ..lineTo(size.width, size.height * .34)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      back,
      Paint()..color = const Color(0xFFA482B7).withValues(alpha: .28),
    );
    final front = Path()
      ..moveTo(0, size.height * .72)
      ..lineTo(size.width * .27, size.height * .39)
      ..lineTo(size.width * .49, size.height * .72)
      ..lineTo(size.width * .72, size.height * .42)
      ..lineTo(size.width, size.height * .75)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      front,
      Paint()..color = const Color(0xFF8E2442).withValues(alpha: .16),
    );
  }

  @override
  bool shouldRepaint(covariant _MountainPainter oldDelegate) => false;
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.accent,
  });
  final IconData icon;
  final String title;
  final String value;
  final Color accent;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF54283A).withValues(alpha: .07),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      children: [
        Icon(icon, color: accent, size: 22),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: Color(0xFF392630),
          ),
        ),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF806F77),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _ProfileMenuCard extends StatelessWidget {
  const _ProfileMenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool destructive;
  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? const Color(0xFFB3261E)
        : const Color(0xFF8E2442);
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF54283A).withValues(alpha: .045),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: destructive
                ? const Color(0xFFFFEEEE)
                : const Color(0xFFF7EEF1),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: destructive ? color : const Color(0xFF362A30),
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: Color(0xFF887B81), fontSize: 12),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: destructive ? color : const Color(0xFFA99CA2),
        ),
      ),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.initialProfile,
    required this.profiles,
  });

  final UserProfile initialProfile;
  final UserProfileService profiles;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const _maroon = Color(0xFF8E2442);
  static const _ageRanges = [
    '13-17',
    '18-25',
    '26-35',
    '36-45',
    '46-55',
    '56+',
  ];
  static const _occupations = [
    'Employed',
    'Student',
    'Self-employed',
    'Business owner',
    'Homemaker',
    'Retired',
    'Other',
  ];
  static const _companions = [
    'Solo',
    'Family',
    'Friends',
    'Partner',
    'Organized group',
    'Other',
  ];

  late final TextEditingController _nameController = TextEditingController(
    text: widget.initialProfile.fullName,
  );
  late String? _ageRange = widget.initialProfile.ageRange;
  late String? _occupation = widget.initialProfile.occupation;
  late final Set<String> _travelCompanions = {
    ...widget.initialProfile.travelCompanions,
  };
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  bool _companionError = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState!.validate();
    setState(() {
      _companionError = _travelCompanions.isEmpty;
      _errorMessage = null;
    });
    if (!valid || _travelCompanions.isEmpty) return;

    setState(() => _saving = true);
    final updated = widget.initialProfile.copyWith(
      fullName: _nameController.text.trim(),
      ageRange: _ageRange,
      occupation: _occupation,
      travelCompanions: _companions
          .where(_travelCompanions.contains)
          .toList(growable: false),
    );
    try {
      final result = await widget.profiles.save(updated);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.code == 'unavailable'
            ? 'Connection problem. Check your internet and try again.'
            : 'Could not save your profile. Please try again.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error is StateError
            ? error.message.toString()
            : 'Could not save your profile. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const Text('Edit Profile'),
        backgroundColor: _maroon,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Update your traveler profile',
                      style: TextStyle(
                        color: AppColors.mutedText,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 22),
                    const AuthFieldLabel('Full name'),
                    TextFormField(
                      controller: _nameController,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      decoration: authInputDecoration(
                        hint: 'Your name',
                        icon: Icons.person_outline,
                      ),
                      validator: (value) {
                        final name = (value ?? '').trim();
                        if (name.isEmpty) return 'Enter your full name';
                        if (name.length > 120) {
                          return 'Name must be 120 characters or fewer';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    _dropdown(
                      label: 'Age range',
                      value: _ageRange,
                      values: _ageRanges,
                      onChanged: (value) => setState(() => _ageRange = value),
                    ),
                    const SizedBox(height: 20),
                    _dropdown(
                      label: 'Occupation',
                      value: _occupation,
                      values: _occupations,
                      onChanged: (value) => setState(() => _occupation = value),
                    ),
                    const SizedBox(height: 22),
                    const AuthFieldLabel('Usual travel companions'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        for (final companion in _companions)
                          FilterChip(
                            label: Text(companion),
                            selected: _travelCompanions.contains(companion),
                            onSelected: _saving
                                ? null
                                : (selected) => setState(() {
                                    if (selected) {
                                      _travelCompanions.add(companion);
                                    } else {
                                      _travelCompanions.remove(companion);
                                    }
                                    _companionError = false;
                                  }),
                            selectedColor: const Color(0xFFF1E0E4),
                            checkmarkColor: _maroon,
                          ),
                      ],
                    ),
                    if (_companionError)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          'Choose at least one travel companion option',
                          style: TextStyle(color: AppColors.errorText),
                        ),
                      ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 14),
                      AuthErrorBanner(message: _errorMessage!),
                    ],
                    const SizedBox(height: 26),
                    AuthPrimaryButton(
                      label: 'Save changes',
                      trailingIcon: Icons.check,
                      isLoading: _saving,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String? value,
    required List<String> values,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthFieldLabel(label),
        DropdownButtonFormField<String>(
          initialValue: values.contains(value) ? value : null,
          items: [
            for (final option in values)
              DropdownMenuItem(value: option, child: Text(option)),
          ],
          onChanged: _saving ? null : onChanged,
          validator: (selected) => selected == null ? 'Choose $label' : null,
          decoration: authInputDecoration(
            hint: 'Select $label',
            icon: label == 'Age range'
                ? Icons.cake_outlined
                : Icons.work_outline,
          ),
        ),
      ],
    );
  }
}

class _ProfileLoadError extends StatelessWidget {
  const _ProfileLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 44,
            color: _ProfileScreenState._purple,
          ),
          const SizedBox(height: 12),
          const Text(
            'Your profile could not be loaded. Check your connection and retry.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.mutedText),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
