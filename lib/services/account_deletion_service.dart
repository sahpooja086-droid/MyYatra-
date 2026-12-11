import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Deletes only the currently authenticated user's known private data paths.
///
/// Deletion is intentionally retryable rather than represented as atomic:
/// Firebase Auth, Firestore, and Storage do not share a client transaction.
/// Auth is deleted last, so a failed data-cleanup step leaves the user able to
/// sign in and retry. Already-removed documents and objects are safe to retry.
class AccountDeletionService {
  AccountDeletionService({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required FirebaseStorage storage,
  }) : _auth = auth,
       _firestore = firestore,
       _storage = storage {
    if (auth.app.name != firestore.app.name ||
        auth.app.name != storage.app.name ||
        auth.app.options.projectId != firestore.app.options.projectId ||
        auth.app.options.projectId != storage.app.options.projectId) {
      throw ArgumentError('Account services must use the same Firebase app.');
    }
  }

  static const _privateCollections = ['visits', 'journalEntries', 'journeyDna'];
  static const _pageSize = 350;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  Future<void> deleteCurrentAccount({required String password}) async {
    if (password.trim().isEmpty) {
      throw ArgumentError.value(password, 'password', 'Password is required.');
    }
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      throw StateError(
        'Sign in with an email and password to delete your account.',
      );
    }
    final uid = user.uid;

    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
    _ensureSameUser(uid);

    final userDocument = _firestore.collection('users').doc(uid);
    await _deletePhotoRecords(uid, userDocument.collection('photos'));

    // Also remove orphaned files whose Firestore photo record is missing.
    await _deleteStorageFolder(_storage.ref('users/$uid/photos'));
    _ensureSameUser(uid);

    for (final name in _privateCollections) {
      await _deleteCollection(userDocument.collection(name));
      _ensureSameUser(uid);
    }

    await _deleteOwnedReviews(uid);
    _ensureSameUser(uid);

    final onboardingMarker = userDocument
        .collection('onboarding')
        .doc('visitedDistricts');
    final markerSnapshot = await onboardingMarker.get(
      const GetOptions(source: Source.server),
    );
    if (markerSnapshot.exists) await onboardingMarker.delete();

    // This is the final Firestore operation. Its rule permits only the owner.
    final profile = await userDocument.get(
      const GetOptions(source: Source.server),
    );
    if (profile.exists) await userDocument.delete();
    _ensureSameUser(uid);

    // Firebase Auth deletion is last so any preceding failure can be retried.
    try {
      await user.delete();
    } on FirebaseAuthException catch (error) {
      throw AccountDeletionAuthFailure(error);
    }
    try {
      await _auth.signOut();
    } on FirebaseAuthException {
      // Deleting the current Firebase user already invalidates its session.
    }
  }

  Future<void> _deleteCollection(
    CollectionReference<Map<String, dynamic>> collection,
  ) async {
    while (true) {
      final page = await collection
          .limit(_pageSize)
          .get(const GetOptions(source: Source.server));
      if (page.docs.isEmpty) return;
      final batch = _firestore.batch();
      for (final document in page.docs) {
        batch.delete(document.reference);
      }
      await batch.commit();
    }
  }

  Future<void> _deleteOwnedReviews(String uid) async {
    final reviews = _firestore.collection('reviews');
    while (true) {
      final page = await reviews
          .where('ownerUid', isEqualTo: uid)
          .limit(_pageSize)
          .get(const GetOptions(source: Source.server));
      if (page.docs.isEmpty) return;
      final batch = _firestore.batch();
      for (final review in page.docs) {
        batch.delete(review.reference);
      }
      await batch.commit();
    }
  }

  Future<void> _deletePhotoRecords(
    String uid,
    CollectionReference<Map<String, dynamic>> photos,
  ) async {
    final ownedPhotoPrefix = 'users/$uid/photos/';
    while (true) {
      final page = await photos
          .limit(_pageSize)
          .get(const GetOptions(source: Source.server));
      if (page.docs.isEmpty) return;
      for (final photo in page.docs) {
        final storagePath = photo.data()['storagePath'];
        if (storagePath is! String ||
            !storagePath.startsWith(ownedPhotoPrefix)) {
          throw StateError(
            'A photo record has an unrecognized storage path. Contact support before retrying deletion.',
          );
        }
        await _deleteStorageObject(_storage.ref(storagePath));
      }
      final batch = _firestore.batch();
      for (final photo in page.docs) {
        batch.delete(photo.reference);
      }
      await batch.commit();
    }
  }

  Future<void> _deleteStorageFolder(Reference folder) async {
    String? pageToken;
    do {
      late final ListResult result;
      try {
        result = await folder.list(
          ListOptions(maxResults: 100, pageToken: pageToken),
        );
      } on FirebaseException catch (error) {
        throw AccountDeletionStorageFailure(error);
      }
      for (final item in result.items) {
        await _deleteStorageObject(item);
      }
      for (final prefix in result.prefixes) {
        await _deleteStorageFolder(prefix);
      }
      pageToken = result.nextPageToken;
    } while (pageToken != null);
  }

  Future<void> _deleteStorageObject(Reference reference) async {
    try {
      await reference.delete();
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') {
        throw AccountDeletionStorageFailure(error);
      }
    }
  }

  void _ensureSameUser(String expectedUid) {
    if (_auth.currentUser?.uid != expectedUid) {
      throw StateError('The signed-in account changed. Deletion stopped.');
    }
  }
}

class AccountDeletionAuthFailure implements Exception {
  const AccountDeletionAuthFailure(this.cause);

  final FirebaseAuthException cause;
}

class AccountDeletionStorageFailure implements Exception {
  const AccountDeletionStorageFailure(this.cause);

  final FirebaseException cause;
}
