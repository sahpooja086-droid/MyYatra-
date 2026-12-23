import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/user_profile.dart';
import '../../models/journey_record_model.dart';
import '../../models/journey_models.dart';
import '../../models/visit_model.dart';
import '../../services/account_deletion_service.dart';
import '../../services/personal_travel_service.dart';
import '../../services/travel_habits_service.dart';
import '../../services/travel_interest_service.dart';
import '../../services/user_profile_service.dart';
import '../../theme/app_theme.dart';
import '../auth/auth_widgets.dart';
import '../settings/settings_screen.dart';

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
  static const _maroon = Color(0xFF86263B);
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
  late final PersonalTravelService _travel = PersonalTravelService(
    auth: widget.auth,
    firestore: widget.firestore,
    photoStorage: FirebasePhotoStorage(storage: widget.storage),
  );

  UserProfile? _profile;
  Object? _loadError;
  bool _loading = true;
  bool _deleting = false;
  bool _uploadingPhoto = false;
  bool _savingJourney = false;
  String? _photoUrl;
  Uint8List? _selectedPhotoBytes;
  double? _photoUploadProgress;
  late final Stream<int> _visitedCount = _watchVisitedCount();
  late final Stream<List<VisitModel>> _visits = _watchVisits();
  late final Stream<List<JourneyRecordModel>> _trips = _travel.watchTrips();
  late final Stream<List<JourneyRecordModel>> _treks = _travel.watchTreks();
  late final Stream<JourneyDnaModel?> _journeyDna = _travel.watchJourneyDna();

  Stream<List<VisitModel>> _watchVisits() {
    final uid = widget.auth.currentUser?.uid;
    if (uid == null) return Stream<List<VisitModel>>.value(const []);
    return widget.firestore
        .collection('users/$uid/visits')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(VisitModel.fromFirestore)
              .toList(growable: false),
        );
  }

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
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      final image = result.files.single;
      const maxPhotoBytes = 10 * 1024 * 1024;
      const supportedExtensions = {
        'jpg',
        'jpeg',
        'png',
        'gif',
        'webp',
        'heic',
        'heif',
        'bmp',
      };
      final extension = (image.extension ?? '').toLowerCase();
      if (!supportedExtensions.contains(extension)) {
        throw const _ProfilePhotoException(
          'Choose a JPG, PNG, GIF, WebP, HEIC, or BMP image.',
        );
      }
      if (image.size <= 0 || image.size > maxPhotoBytes) {
        throw const _ProfilePhotoException(
          'Choose an image smaller than 10 MB.',
        );
      }
      final imageBytes = image.bytes;
      if (imageBytes == null || imageBytes.isEmpty) {
        throw const _ProfilePhotoException(
          'The selected image could not be read. Try another image.',
        );
      }
      if (!mounted) return;
      setState(() {
        _selectedPhotoBytes = imageBytes;
        _photoUploadProgress = 0;
      });
      final user = widget.auth.currentUser;
      if (user == null) throw StateError('Sign in to update your photo.');
      setState(() => _uploadingPhoto = true);
      final reference = widget.storage.ref(
        'users/${user.uid}/photos/profile-${DateTime.now().millisecondsSinceEpoch}.$extension',
      );
      final upload = reference.putData(
        imageBytes,
        SettableMetadata(contentType: _imageContentType(image.name)),
      );
      final subscription = upload.snapshotEvents.listen((snapshot) {
        if (mounted && snapshot.totalBytes > 0) {
          setState(
            () => _photoUploadProgress =
                snapshot.bytesTransferred / snapshot.totalBytes,
          );
        }
      });
      try {
        await upload;
      } finally {
        await subscription.cancel();
      }
      final url = await reference.getDownloadURL();
      await _profiles.updatePhotoUrl(url);
      try {
        final oldProfilePhotos = await widget.storage
            .ref('users/${user.uid}/photos')
            .listAll();
        for (final oldPhoto in oldProfilePhotos.items.where(
          (item) =>
              item.name.startsWith('profile-') &&
              item.fullPath != reference.fullPath,
        )) {
          await oldPhoto.delete();
        }
      } on FirebaseException {
        // Keep the saved profile photo even if legacy-file cleanup fails.
      }
      try {
        await user.updatePhotoURL(url);
      } on FirebaseAuthException {
        // Firestore is the profile photo source of truth; Auth photoURL is a
        // compatibility mirror and must not invalidate a successful save.
      }
      if (!mounted) return;
      setState(() {
        _photoUrl = url;
        _selectedPhotoBytes = null;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _selectedPhotoBytes = null);
      _photoUploadProgress = null;
      final message = _profilePhotoErrorMessage(error);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() {
          _uploadingPhoto = false;
          _photoUploadProgress = null;
        });
      }
    }
  }

  String _imageContentType(String fileName) {
    switch (fileName.split('.').last.toLowerCase()) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'heic':
      case 'heif':
        return 'image/heic';
      case 'bmp':
        return 'image/bmp';
      default:
        return 'image/jpeg';
    }
  }

  String _profilePhotoErrorMessage(Object error) {
    if (error is _ProfilePhotoException) return error.message;
    if (error is StateError) return error.message.toString();
    if (error is! FirebaseException) {
      return 'Could not update your photo. Please try again.';
    }

    if (error.plugin == 'firebase_storage') {
      return switch (error.code) {
        'unauthorized' => 'Firebase Storage denied this upload for your account. Check the Storage rules.',
        'unauthenticated' => 'Sign in again before updating your photo.',
        'bucket-not-found' =>
          'The configured MyYatra Storage bucket could not be found.',
        'retry-limit-exceeded' || 'unknown' => 'The photo upload could not reach Firebase Storage. Check your connection and try again.',
        _ => 'Firebase Storage could not upload this photo. Please try again.',
      };
    }

    if (error.plugin == 'cloud_firestore') {
      return switch (error.code) {
        'permission-denied' => 'The photo uploaded, but Firestore denied saving its URL to your profile.',
        'unauthenticated' => 'Sign in again before updating your photo.',
        'unavailable' || 'deadline-exceeded' => 'The photo uploaded, but Firestore could not save its URL. Check your connection and try again.',
        _ =>
          'The photo uploaded, but its URL could not be saved to your profile.',
      };
    }

    return 'Could not update your photo. Please try again.';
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
        _photoUrl = profile.photoUrl ?? widget.auth.currentUser?.photoURL;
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

  Future<void> _createYatra() async {
    final type = await showModalBottomSheet<JourneyRecordType>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.luggage_outlined),
              title: const Text('Plan a trip'),
              onTap: () => Navigator.pop(context, JourneyRecordType.trip),
            ),
            ListTile(
              leading: const Icon(Icons.landscape_outlined),
              title: const Text('Plan a trek'),
              onTap: () => Navigator.pop(context, JourneyRecordType.trek),
            ),
          ],
        ),
      ),
    );
    if (type == null || !mounted) return;
    final record = await showDialog<JourneyRecordModel>(
      context: context,
      builder: (_) => _JourneyRecordForm(type: type),
    );
    if (record == null || !mounted) return;
    await _saveJourney(record, created: true);
  }

  Future<void> _openJourney(JourneyRecordModel record) async {
    final action = await showDialog<_JourneyDetailAction>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(record.destination),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(record.type == JourneyRecordType.trip ? 'Trip' : 'Trek'),
              const SizedBox(height: 8),
              Text(
                '${_dateLabel(record.startDate)} – ${_dateLabel(record.endDate)}',
              ),
              Text(
                '${record.durationDays} ${record.durationDays == 1 ? 'day' : 'days'} · ${record.status.name}',
              ),
              if (record.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(record.description),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _JourneyDetailAction.close),
            child: const Text('Close'),
          ),
          TextButton.icon(
            onPressed: _savingJourney
                ? null
                : () => Navigator.pop(context, _JourneyDetailAction.delete),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
          FilledButton.icon(
            onPressed: _savingJourney
                ? null
                : () => Navigator.pop(context, _JourneyDetailAction.edit),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == _JourneyDetailAction.edit) {
      await _editJourney(record);
    } else if (action == _JourneyDetailAction.delete) {
      await _confirmDeleteJourney(record);
    }
  }

  Future<void> _editJourney(JourneyRecordModel record) async {
    final updated = await showDialog<JourneyRecordModel>(
      context: context,
      builder: (_) => _JourneyRecordForm(type: record.type, initial: record),
    );
    if (updated == null || !mounted) return;
    await _saveJourney(updated);
  }

  Future<void> _confirmDeleteJourney(JourneyRecordModel record) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this journey?'),
        content: Text(
          '“${record.destination}” will be removed from your travel history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep journey'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade800),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (shouldDelete != true || !mounted) return;
    setState(() => _savingJourney = true);
    try {
      if (record.type == JourneyRecordType.trip) {
        await _travel.deleteTrip(record.id);
      } else {
        await _travel.deleteTrek(record.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Journey deleted.')));
    } catch (error) {
      _showJourneyError(error);
    } finally {
      if (mounted) setState(() => _savingJourney = false);
    }
  }

  Future<void> _saveJourney(
    JourneyRecordModel record, {
    bool created = false,
  }) async {
    setState(() => _savingJourney = true);
    try {
      if (record.type == JourneyRecordType.trip) {
        if (created) {
          await _travel.addTrip(record);
        } else {
          await _travel.updateTrip(record);
        }
      } else if (created) {
        await _travel.addTrek(record);
      } else {
        await _travel.updateTrek(record);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(created ? 'Journey saved.' : 'Journey updated.'),
        ),
      );
    } catch (error) {
      _showJourneyError(error);
    } finally {
      if (mounted) setState(() => _savingJourney = false);
    }
  }

  void _showJourneyError(Object error) {
    if (!mounted) return;
    final message = error is PersonalTravelException
        ? error.message
        : 'The journey could not be saved. Please try again.';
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
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Expanded(
                  child: _loading
                      ? Center(
                          child: CircularProgressIndicator(
                            color: Theme.of(context).colorScheme.primary,
                          ),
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
        SizedBox(
          height: 50,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Image.asset('assets/images/myyatra_logo.png', height: 34),
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.maybePop(context),
                  icon: Icon(
                    Icons.arrow_back,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Settings',
                  onPressed: _showSettings,
                  icon: Icon(
                    Icons.settings_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        StreamBuilder<JourneyDnaModel?>(
          stream: _journeyDna,
          builder: (context, dnaSnapshot) => _ProfileHero(
            profile: profile,
            photoUrl: _photoUrl,
            photoBytes: _selectedPhotoBytes,
            travellerLabel: _travellerType(profile, dnaSnapshot.data),
            uploading: _uploadingPhoto,
            uploadProgress: _photoUploadProgress,
            onChangePhoto: _changePhoto,
          ),
        ),
        const SizedBox(height: 14),
        StreamBuilder<List<JourneyRecordModel>>(
          stream: _trips,
          builder: (context, tripsSnapshot) =>
              StreamBuilder<List<JourneyRecordModel>>(
                stream: _treks,
                builder: (context, treksSnapshot) => StreamBuilder<int>(
                  stream: _visitedCount,
                  builder: (context, districtsSnapshot) => Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          icon: Icons.luggage_outlined,
                          title: 'Total trips',
                          value: _statValue(
                            tripsSnapshot,
                            (records) => records.length,
                          ),
                          accent: Theme.of(context).colorScheme.primary,
                          background: const Color(0xFFF8E4E8),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatCard(
                          icon: Icons.place_rounded,
                          title: 'Districts visited',
                          value: districtsSnapshot.hasError
                              ? '—'
                              : districtsSnapshot.hasData
                              ? districtsSnapshot.data!.toString()
                              : '…',
                          accent: _purple,
                          background: const Color(0xFFFFF0D2),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatCard(
                          icon: Icons.landscape_outlined,
                          title: 'Total treks',
                          value: _statValue(
                            treksSnapshot,
                            (records) => records.length,
                          ),
                          accent: const Color(0xFF788B49),
                          background: const Color(0xFFE8EDDC),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<JourneyRecordModel>>(
          stream: _trips,
          builder: (context, snapshot) => _MonthlyVisitsCard(
            trips: snapshot.data ?? const [],
            loading: !snapshot.hasData && !snapshot.hasError,
            error: snapshot.hasError,
          ),
        ),
        const SizedBox(height: 14),
        StreamBuilder<List<JourneyRecordModel>>(
          stream: _trips,
          builder: (context, tripsSnapshot) =>
              StreamBuilder<List<JourneyRecordModel>>(
                stream: _treks,
                builder: (context, treksSnapshot) =>
                    StreamBuilder<List<VisitModel>>(
                      stream: _visits,
                      builder: (context, visitsSnapshot) => _RecentVisitsCard(
                        trips: tripsSnapshot.data ?? const [],
                        treks: treksSnapshot.data ?? const [],
                        visits: visitsSnapshot.data ?? const [],
                        onOpenJourney: _openJourney,
                        loading:
                            !tripsSnapshot.hasData ||
                            !treksSnapshot.hasData ||
                            !visitsSnapshot.hasData,
                        error:
                            tripsSnapshot.hasError ||
                            treksSnapshot.hasError ||
                            visitsSnapshot.hasError,
                      ),
                    ),
              ),
        ),
        const SizedBox(height: 14),
        _UnavailablePlanButton(
          onPressed: _deleting || _savingJourney ? null : _createYatra,
          isLoading: _savingJourney,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 50,
          child: OutlinedButton.icon(
            onPressed: _deleting ? null : _editProfile,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit profile'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.primary,
              side: BorderSide(color: Theme.of(context).colorScheme.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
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
        const SizedBox(height: 12),
        Opacity(
          opacity: .45,
          child: Image.asset(
            'assets/showcase/himalayan-temple.png',
            height: 118,
            fit: BoxFit.contain,
            alignment: Alignment.bottomCenter,
            semanticLabel:
                'Himalayan mountains, pine forest and Nepalese temple',
          ),
        ),
      ],
    ),
  );

  String _statValue<T>(AsyncSnapshot<T> snapshot, int Function(T value) count) {
    if (snapshot.hasError) return '—';
    if (!snapshot.hasData) return '…';
    return '${count(snapshot.data as T)}';
  }

  Widget _sectionHeading(String title) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 10, top: 4),
    child: Text(
      title,
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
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

  void _showSettings() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          email: widget.auth.currentUser?.email,
          travelHabits: FirestoreTravelHabitsService(
            auth: widget.auth,
            firestore: widget.firestore,
          ),
          travelInterests: FirestoreTravelInterestService(
            auth: widget.auth,
            firestore: widget.firestore,
          ),
        ),
      ),
    );
  }

  void _showAbout() => showAboutDialog(
    context: context,
    applicationName: 'MyYatra',
    applicationVersion: '1.0.0',
    applicationIcon: Icon(
      Icons.landscape_rounded,
      color: Theme.of(context).colorScheme.primary,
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
    required this.photoBytes,
    required this.travellerLabel,
    required this.uploading,
    required this.uploadProgress,
    required this.onChangePhoto,
  });
  final UserProfile profile;
  final String? photoUrl;
  final Uint8List? photoBytes;
  final String travellerLabel;
  final bool uploading;
  final double? uploadProgress;
  final VoidCallback onChangePhoto;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 250,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _MountainPainter(
              Theme.of(context).scaffoldBackgroundColor,
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Stack(
                alignment: Alignment.bottomRight,
                children: [
                  GestureDetector(
                    onTap: uploading ? null : onChangePhoto,
                    child: Container(
                      width: 112,
                      height: 112,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 1.5,
                        ),
                      ),
                      child: ClipOval(
                        child: photoBytes != null
                            ? Image.memory(
                                photoBytes!,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    const _DefaultAvatar(),
                              )
                            : photoUrl == null
                            ? const _DefaultAvatar()
                            : Image.network(
                                photoUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    const _DefaultAvatar(),
                              ),
                      ),
                    ),
                  ),
                  Material(
                    color: Theme.of(context).colorScheme.primary,
                    shape: CircleBorder(
                      side: BorderSide(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        width: 2,
                      ),
                    ),
                    child: InkWell(
                      onTap: uploading ? null : onChangePhoto,
                      customBorder: const CircleBorder(),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: uploading
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(context).colorScheme.surface,
                                  value: uploadProgress,
                                ),
                              )
                            : Icon(
                                Icons.camera_alt_outlined,
                                color: Theme.of(context).colorScheme.surface,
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
                  _profileName(profile),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.place_outlined,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$travellerLabel · ${profile.location ?? 'Location not set'}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _ProfilePhotoException implements Exception {
  const _ProfilePhotoException(this.message);
  final String message;
}

String _profileName(UserProfile profile) => profile.fullName.trim().isNotEmpty
    ? profile.fullName.trim()
    : 'Name not set';

String _travellerType(UserProfile profile, JourneyDnaModel? dna) {
  final savedType = profile.travellerType?.trim();
  if (savedType != null && savedType.isNotEmpty) return savedType;
  final dnaType = dna?.summary.trim();
  if (dnaType != null && dnaType.isNotEmpty) return dnaType;
  return 'Yatri';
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
  const _MountainPainter(this.background);
  final Color background;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = background);
    final back = Path()
      ..moveTo(0, size.height * .62)
      ..lineTo(size.width * .22, size.height * .22)
      ..lineTo(size.width * .39, size.height * .54)
      ..lineTo(size.width * .59, size.height * .25)
      ..lineTo(size.width * .82, size.height * .60)
      ..lineTo(size.width, size.height * .36)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      back,
      Paint()..color = const Color(0xFFAB8BB9).withValues(alpha: .18),
    );
    final front = Path()
      ..moveTo(0, size.height * .73)
      ..lineTo(size.width * .27, size.height * .42)
      ..lineTo(size.width * .49, size.height * .72)
      ..lineTo(size.width * .72, size.height * .44)
      ..lineTo(size.width, size.height * .76)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      front,
      Paint()..color = const Color(0xFFF4B4BF).withValues(alpha: .22),
    );
    for (final x in [0.06, 0.12, 0.88, 0.94]) {
      final center = Offset(size.width * x, size.height * .77);
      final tree = Path()
        ..moveTo(center.dx, center.dy - size.height * .12)
        ..lineTo(center.dx - size.width * .025, center.dy + size.height * .02)
        ..lineTo(center.dx + size.width * .025, center.dy + size.height * .02)
        ..close();
      canvas.drawPath(
        tree,
        Paint()..color = const Color(0xFF788B49).withValues(alpha: .22),
      );
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(center.dx, center.dy + size.height * .035),
          width: size.width * .008,
          height: size.height * .07,
        ),
        Paint()..color = const Color(0xFF788B49).withValues(alpha: .22),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MountainPainter oldDelegate) =>
      oldDelegate.background != background;
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.accent,
    required this.background,
  });
  final IconData icon;
  final String title;
  final String value;
  final Color accent;
  final Color background;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.dark
          ? Theme.of(context).colorScheme.surface
          : background,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
      border: Border.all(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: .10),
      ),
    ),
    child: Column(
      children: [
        Icon(icon, color: accent, size: 22),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

Future<JourneyRecordModel?> showTripPlannerForm(
  BuildContext context,
  String destination,
) => showDialog<JourneyRecordModel>(
  context: context,
  builder: (_) => _JourneyRecordForm(
    type: JourneyRecordType.trip,
    destination: destination,
  ),
);

class _JourneyRecordForm extends StatefulWidget {
  const _JourneyRecordForm({
    required this.type,
    this.initial,
    this.destination,
  });
  final String? destination;
  final JourneyRecordType type;
  final JourneyRecordModel? initial;

  @override
  State<_JourneyRecordForm> createState() => _JourneyRecordFormState();
}

class _JourneyRecordFormState extends State<_JourneyRecordForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _destination;
  late final TextEditingController _description;
  late DateTime _startDate;
  late DateTime _endDate;
  late JourneyRecordStatus _status;

  @override
  void initState() {
    super.initState();
    final record = widget.initial;
    _destination = TextEditingController(
      text: record?.destination ?? widget.destination ?? '',
    );
    _description = TextEditingController(text: record?.description ?? '');
    _startDate = record?.startDate ?? DateUtils.dateOnly(DateTime.now());
    _endDate = record?.endDate ?? _startDate;
    _status = record?.status ?? JourneyRecordStatus.planned;
  }

  @override
  void dispose() {
    _destination.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final current = start ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: start ? DateTime(2000) : _startDate,
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _startDate = picked;
        if (_endDate.isBefore(picked)) _endDate = picked;
      } else {
        _endDate = picked;
      }
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      JourneyRecordModel(
        id: widget.initial?.id ?? '',
        type: widget.type,
        destination: _destination.text.trim(),
        description: _description.text.trim(),
        startDate: _startDate,
        endDate: _endDate,
        status: _status,
        createdAt: widget.initial?.createdAt,
        updatedAt: widget.initial?.updatedAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.initial != null
          ? 'Edit ${widget.type == JourneyRecordType.trip ? 'trip' : 'trek'}'
          : widget.type == JourneyRecordType.trip
          ? 'Plan a trip'
          : 'Plan a trek',
    ),
    content: SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _destination,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Destination'),
              validator: (value) {
                final text = (value ?? '').trim();
                if (text.isEmpty) return 'Enter a destination';
                if (text.length > 120) return 'Use 120 characters or fewer';
                return null;
              },
            ),
            TextFormField(
              controller: _description,
              maxLines: 2,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => _pickDate(start: true),
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text('From ${_dateLabel(_startDate)}'),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => _pickDate(start: false),
                    icon: const Icon(Icons.event_outlined),
                    label: Text('To ${_dateLabel(_endDate)}'),
                  ),
                ),
              ],
            ),
            DropdownButtonFormField<JourneyRecordStatus>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Journey status'),
              items: const [
                DropdownMenuItem(
                  value: JourneyRecordStatus.planned,
                  child: Text('Planned'),
                ),
                DropdownMenuItem(
                  value: JourneyRecordStatus.completed,
                  child: Text('Completed'),
                ),
              ],
              onChanged: (value) => setState(() => _status = value ?? _status),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _save,
        child: Text(widget.initial == null ? 'Save' : 'Save changes'),
      ),
    ],
  );
}

String _dateLabel(DateTime date) => '${date.day}/${date.month}/${date.year}';

class _RecentJourneyItem {
  const _RecentJourneyItem({
    required this.title,
    required this.subtitle,
    required this.date,
    this.record,
  });
  final String title;
  final String subtitle;
  final DateTime date;
  final JourneyRecordModel? record;
}

enum _JourneyDetailAction { close, edit, delete }

class _MonthlyVisitsCard extends StatelessWidget {
  const _MonthlyVisitsCard({
    required this.trips,
    required this.loading,
    required this.error,
  });
  final List<JourneyRecordModel> trips;
  final bool loading;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final months = List<DateTime>.generate(
      6,
      (index) => DateTime(now.year, now.month - 5 + index),
    );
    final counts = List<int>.generate(
      6,
      (index) => trips.where((trip) {
        final date = trip.startDate;
        return trip.status == JourneyRecordStatus.completed &&
            date.year == months[index].year &&
            date.month == months[index].month;
      }).length,
    );
    final maxCount = counts.fold<int>(
      0,
      (max, value) => value > max ? value : max,
    );
    const labels = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return _PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle(
            icon: Icons.bar_chart_rounded,
            title: 'Trips per month',
          ),
          const SizedBox(height: 12),
          if (loading)
            const SizedBox(
              height: 90,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (error)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Trip activity could not be loaded.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else if (trips
              .where((r) => r.status == JourneyRecordStatus.completed)
              .isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Completed trip activity will appear here.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            SizedBox(
              height: 112,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 6; i++)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${counts[i]}',
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: maxCount == 0
                                ? 5
                                : 10 + (counts[i] / maxCount * 48),
                            width: 18,
                            decoration: BoxDecoration(
                              color: counts[i] >= (maxCount / 2)
                                  ? Theme.of(context).colorScheme.primary
                                  : const Color(0xFFAB8BB9),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(7),
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            labels[months[i].month - 1],
                            style: TextStyle(
                              fontSize: 10,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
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
  }
}

class _RecentVisitsCard extends StatelessWidget {
  const _RecentVisitsCard({
    required this.trips,
    required this.treks,
    required this.visits,
    required this.onOpenJourney,
    required this.loading,
    required this.error,
  });
  final List<JourneyRecordModel> trips;
  final List<JourneyRecordModel> treks;
  final List<VisitModel> visits;
  final ValueChanged<JourneyRecordModel> onOpenJourney;
  final bool loading;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final recent = <_RecentJourneyItem>[
      for (final trip in trips)
        _RecentJourneyItem(
          title: trip.destination,
          subtitle:
              '${trip.type == JourneyRecordType.trip ? 'Trip' : 'Trek'} · '
              '${trip.durationDays} ${trip.durationDays == 1 ? 'day' : 'days'} · '
              '${trip.status.name} · ${_dateLabel(trip.startDate)}–${_dateLabel(trip.endDate)}'
              '${trip.description.isEmpty ? '' : ' · ${trip.description}'}',
          date: trip.startDate,
          record: trip,
        ),
      for (final trek in treks)
        _RecentJourneyItem(
          title: trek.destination,
          subtitle:
              'Trek · ${trek.durationDays} '
              '${trek.durationDays == 1 ? 'day' : 'days'} · '
              '${trek.status.name} · ${_dateLabel(trek.startDate)}–${_dateLabel(trek.endDate)}'
              '${trek.description.isEmpty ? '' : ' · ${trek.description}'}',
          date: trek.startDate,
          record: trek,
        ),
      for (final visit in visits)
        _RecentJourneyItem(
          title: visit.placeName.isNotEmpty
              ? visit.placeName
              : (visit.districtName ??
                    NepalDistrictDirectory.byId(visit.districtId)?.name ??
                    'Visited place'),
          subtitle:
              'Visit · ${visit.visitedAt == null ? 'date not recorded' : '${visit.visitedAt!.day}/${visit.visitedAt!.month}/${visit.visitedAt!.year}'}',
          date: visit.visitedAt ?? visit.createdAt ?? DateTime(1900),
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return _PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle(icon: Icons.signpost_outlined, title: 'My Yatras'),
          const SizedBox(height: 6),
          if (error)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'Your journeys could not be loaded. Check your connection and retry.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else if (loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (recent.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'No trips, treks, or place visits have been recorded yet.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final (index, item) in recent.take(5).indexed) ...[
              Material(
                color: Colors.transparent,
                child: ListTile(
                  dense: true,
                  isThreeLine: true,
                  contentPadding: EdgeInsets.zero,
                  onTap: item.record == null
                      ? null
                      : () => onOpenJourney(item.record!),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  subtitle: Text(
                    item.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: item.record == null
                      ? null
                      : const Icon(Icons.chevron_right, size: 20),
                ),
              ),
              if (index < recent.take(5).length - 1) const Divider(height: 1),
            ],
          const SizedBox(height: 5),
          Text(
            'Trips and treks are shown separately from individual place or district visits.',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnavailablePlanButton extends StatelessWidget {
  const _UnavailablePlanButton({
    required this.onPressed,
    this.isLoading = false,
  });
  final VoidCallback? onPressed;
  final bool isLoading;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: isLoading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.add_circle_outline),
      label: Text(isLoading ? 'Saving yatra…' : 'Plan a new yatra'),
      style: FilledButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).scaffoldBackgroundColor,
        disabledBackgroundColor: Theme.of(context).colorScheme.primary,
        disabledForegroundColor: Theme.of(context).scaffoldBackgroundColor,
      ),
    ),
  );
}

class _PaperCard extends StatelessWidget {
  const _PaperCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFE9DDC9)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0C501B27),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: child,
  );
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.icon, required this.title});
  final IconData icon;
  final String title;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
      const SizedBox(width: 8),
      Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ],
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
        : Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: .045),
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
            color: destructive
                ? color
                : Theme.of(context).colorScheme.onSurface,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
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
  static const _maroon = Color(0xFF86263B);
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
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
                    Text(
                      'Update your traveler profile',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                            selectedColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            checkmarkColor: Theme.of(context)
                                .colorScheme
                                .primary,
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
          Text(
            'Your profile could not be loaded. Check your connection and retry.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
