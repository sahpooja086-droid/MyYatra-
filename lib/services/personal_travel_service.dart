import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models/journal_entry_model.dart';
import '../models/place_model.dart';
import '../models/journey_record_model.dart';
import '../models/journey_models.dart';
import '../models/photo_model.dart';
import '../models/user_profile_model.dart';
import '../models/visit_model.dart';
import 'place_service.dart';
import 'traveler_district_catalog.dart';

class PersonalTravelException implements Exception {
  const PersonalTravelException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Uploads and deletes photo binaries for the signed-in owner.
abstract interface class PhotoStorage {
  Future<String> upload({
    required String uid,
    required String path,
    required Uint8List bytes,
    required String contentType,
  });

  Future<void> delete(String path);
}

class FirebasePhotoStorage implements PhotoStorage {
  FirebasePhotoStorage({FirebaseStorage? storage})
    : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  @override
  Future<String> upload({
    required String uid,
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final reference = _storage.ref(path);
    if (!path.startsWith('users/$uid/photos/')) {
      throw const PersonalTravelException(
        'Photos can only be uploaded to your own private folder.',
      );
    }
    await reference.putData(bytes, SettableMetadata(contentType: contentType));
    return reference.getDownloadURL();
  }

  @override
  Future<void> delete(String path) => _storage.ref(path).delete();
}

/// Reads and writes records that live under `users/{uid}`.
///
/// Every query is scoped to the current user, so the app never asks Firestore
/// for another person's private data. Firestore rules enforce the same rule
/// independently of this service.
class PersonalTravelService {
  PersonalTravelService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    PhotoStorage? photoStorage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _photoStorage =
           photoStorage ??
           FirebasePhotoStorage(
             storage: auth == null
                 ? null
                 : FirebaseStorage.instanceFor(app: auth.app),
           );

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final PhotoStorage _photoStorage;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw const PersonalTravelException('Please sign in again.');
    }
    return uid;
  }

  DocumentReference<Map<String, dynamic>> get _userDocument =>
      _firestore.collection('users').doc(_uid);

  CollectionReference<Map<String, dynamic>> _privateCollection(String name) =>
      _userDocument.collection(name);

  Stream<List<VisitModel>> watchVisits() {
    return _privateCollection('visits')
        .orderBy('visitedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(VisitModel.fromFirestore)
              .toList(growable: false),
        )
        .handleError(_mapError);
  }

  Stream<List<JourneyRecordModel>> watchTrips() =>
      _watchJourneys('trips', JourneyRecordType.trip);

  Stream<List<JourneyRecordModel>> watchTreks() =>
      _watchJourneys('treks', JourneyRecordType.trek);

  Stream<List<JourneyRecordModel>> _watchJourneys(
    String collection,
    JourneyRecordType type,
  ) =>
      _privateCollection(collection)
          .orderBy('startDate', descending: true)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map(
                  (document) =>
                      JourneyRecordModel.fromFirestore(document, type: type),
                )
                .toList(growable: false),
          )
          .handleError(_mapError);

  Future<void> addTrip(JourneyRecordModel trip) =>
      _addJourney('trips', trip, JourneyRecordType.trip);

  Future<void> addTrek(JourneyRecordModel trek) =>
      _addJourney('treks', trek, JourneyRecordType.trek);

  Future<void> _addJourney(
    String collection,
    JourneyRecordModel record,
    JourneyRecordType expectedType,
  ) => _run(() async {
    _validateJourney(record, expectedType);
    await _privateCollection(collection).add(record.toFirestore());
  });

  Future<void> updateTrip(JourneyRecordModel trip) =>
      _updateJourney('trips', trip, JourneyRecordType.trip);

  Future<void> updateTrek(JourneyRecordModel trek) =>
      _updateJourney('treks', trek, JourneyRecordType.trek);

  Future<void> _updateJourney(
    String collection,
    JourneyRecordModel record,
    JourneyRecordType expectedType,
  ) => _run(() async {
    _validateJourney(record, expectedType);
    final data = record.toFirestore()..remove('createdAt');
    await _privateCollection(collection).doc(record.id).update(data);
  });

  Future<void> deleteTrip(String id) => _deleteJourney('trips', id);

  Future<void> deleteTrek(String id) => _deleteJourney('treks', id);

  Future<void> _deleteJourney(String collection, String id) =>
      _run(() => _privateCollection(collection).doc(id).delete());

  void _validateJourney(
    JourneyRecordModel record,
    JourneyRecordType expectedType,
  ) {
    if (record.type != expectedType ||
        record.destination.trim().isEmpty ||
        record.destination.trim().length > 120 ||
        record.description.length > 1000 ||
        record.startDate.isAfter(record.endDate)) {
      throw const PersonalTravelException(
        'Enter a destination and a valid date range for this journey.',
      );
    }
  }

  Future<void> addVisit(VisitModel visit) {
    return _run(() async {
      await _privateCollection('visits').add(visit.toFirestore());
    });
  }

  Future<void> deleteVisit(String id) {
    return _run(() async {
      await _privateCollection('visits').doc(id).delete();
    });
  }

  // Bind open journal routes to their original account across session changes.
  late final String? _journalOwner = _auth.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> _journalCollection() {
    if (_uid != _journalOwner) {
      throw const PersonalTravelException(
        'Your session changed. Reopen your journal.',
      );
    }
    return _privateCollection('journalEntries');
  }

  Future<bool> hasJournalVisit(String district) async {
    _journalCollection();
    final visits = await _privateCollection('visits')
        .where('districtId', isEqualTo: district)
        .limit(1)
        .get(const GetOptions(source: Source.server));
    return visits.docs.isNotEmpty;
  }

  Future<void> markJournalDistrictVisited(String district) {
    _journalCollection();
    return TravelerDistrictCatalog(
      auth: _auth,
      firestore: _firestore,
      allowVisitWrites: true,
    ).markVisited(district);
  }

  Future<List<PlaceModel>> journalPlaces(String district) =>
      PlaceService(repository: FirestorePlaceRepository(firestore: _firestore))
          .getPlacesForDistrict(district)
          .first;

  void _validateJournal(JournalEntryModel entry) {
    if (entry.title.trim().isEmpty ||
        entry.title != entry.title.trim() ||
        entry.title.length > 120 ||
        (entry.body.trim().isEmpty && entry.districtId.isEmpty) ||
        entry.activities.length > 500 ||
        entry.body.length > 5000 ||
        entry.entryDate.isAfter(DateTime.now()) ||
        entry.entryDate.isBefore(DateTime.utc(1900)) ||
        (entry.districtId.isNotEmpty &&
            !RegExp(r'^[a-z0-9-]{1,80}$').hasMatch(entry.districtId)) ||
        (entry.placeId.isNotEmpty &&
            (entry.districtId.isEmpty ||
                !entry.placeId.startsWith('${entry.districtId}--') ||
                entry.placeId.length > 160))) {
      throw const PersonalTravelException(
        'Check your journal text, travel date and location.',
      );
    }
  }

  Stream<List<JournalEntryModel>> watchJournalEntries() async* {
    if (_auth.currentUser == null) {
      throw const PersonalTravelException('Please sign in again.');
    }
    yield* _entries();
  }

  Stream<List<JournalEntryModel>> _entries() {
    return _journalCollection()
        .orderBy('entryDate', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(JournalEntryModel.fromFirestore)
              .toList(growable: false),
        )
        .handleError(_mapError);
  }

  Future<void> addJournalEntry(JournalEntryModel entry) {
    return _run(() async {
      _validateJournal(entry);
      await _journalCollection().add(
        entry.toFirestore()..['createdAt'] = FieldValue.serverTimestamp(),
      );
    });
  }

  Future<void> updateJournalEntry(JournalEntryModel entry) {
    return _run(() async {
      _validateJournal(entry);
      final ref = _journalRef(entry.id);
      final changes = entry.toFirestore()..remove('createdAt');
      if (entry.activities.isEmpty) changes['activities'] = FieldValue.delete();
      await ref.update(changes);
    });
  }

  DocumentReference<Map<String, dynamic>> _journalRef(String id) {
    if (id.isEmpty || id.contains('/')) {
      throw const PersonalTravelException('Invalid journal entry.');
    }
    return _journalCollection().doc(id);
  }

  Future<void> deleteJournalEntry(String id) {
    return _run(() async {
      final ref = _journalRef(id);
      await _firestore.runTransaction((tx) async {
        if (!(await tx.get(ref)).exists) {
          throw const PersonalTravelException('This entry no longer exists.');
        }
        tx.delete(ref);
      });
    });
  }

  Stream<List<PhotoModel>> watchPhotos() {
    return _privateCollection('photos')
        .orderBy('capturedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(PhotoModel.fromFirestore)
              .toList(growable: false),
        )
        .handleError(_mapError);
  }

  Future<void> addPhoto({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    required String caption,
    required String placeId,
    required String districtId,
    DateTime? capturedAt,
  }) {
    return _run(() async {
      final uid = _uid;
      final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path =
          'users/$uid/photos/${DateTime.now().microsecondsSinceEpoch}-$safeName';
      final downloadUrl = await _photoStorage.upload(
        uid: uid,
        path: path,
        bytes: bytes,
        contentType: contentType,
      );
      final photo = PhotoModel(
        id: '',
        downloadUrl: downloadUrl,
        storagePath: path,
        caption: caption.trim(),
        placeId: placeId,
        districtId: districtId,
        capturedAt: capturedAt ?? DateTime.now(),
      );
      await _privateCollection('photos').add(photo.toFirestore());
    });
  }

  Future<void> deletePhoto(PhotoModel photo) {
    return _run(() async {
      await _privateCollection('photos').doc(photo.id).delete();
      if (photo.storagePath.isNotEmpty) {
        try {
          await _photoStorage.delete(photo.storagePath);
        } catch (_) {
          // The metadata is the source of truth; a missing binary is harmless.
        }
      }
    });
  }

  Future<UserProfileModel?> getProfile() {
    return _run(() async {
      final document = await _userDocument.get();
      if (!document.exists) return null;
      return UserProfileModel.fromFirestore(document);
    });
  }

  Stream<JourneyDnaModel?> watchJourneyDna() {
    return _privateCollection('journeyDna')
        .doc('current')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.exists ? JourneyDnaModel.fromMap(snapshot.data()) : null,
        )
        .handleError(_mapError);
  }

  Future<void> saveJourneyDna(JourneyDnaModel dna) {
    return _run(() async {
      await _privateCollection('journeyDna')
          .doc('current')
          .set(dna.toFirestore());
    });
  }

  Future<List<VisitModel>> getVisitsOnce({bool serverOnly = false}) {
    return _run(() async {
      final collection = _privateCollection('visits');
      final snapshot = serverOnly
          ? await collection.get(const GetOptions(source: Source.server))
          : await collection.get();
      return snapshot.docs
          .map(VisitModel.fromFirestore)
          .toList(growable: false);
    });
  }

  Future<List<JournalEntryModel>> getJournalEntriesOnce({
    bool serverOnly = false,
  }) {
    return _run(() async {
      final collection = _privateCollection('journalEntries');
      final snapshot = serverOnly
          ? await collection.get(const GetOptions(source: Source.server))
          : await collection.get();
      return snapshot.docs
          .map(JournalEntryModel.fromFirestore)
          .toList(growable: false);
    });
  }

  Future<List<PhotoModel>> getPhotosOnce({bool serverOnly = false}) {
    return _run(() async {
      final collection = _privateCollection('photos');
      final snapshot = serverOnly
          ? await collection.get(const GetOptions(source: Source.server))
          : await collection.get();
      return snapshot.docs
          .map(PhotoModel.fromFirestore)
          .toList(growable: false);
    });
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PersonalTravelException {
      rethrow;
    } on FirebaseException catch (error) {
      throw PersonalTravelException(_messageFor(error));
    }
  }

  Never _mapError(Object error) {
    if (error is FirebaseException) {
      throw PersonalTravelException(_messageFor(error));
    }
    throw error;
  }

  String _messageFor(FirebaseException error) {
    switch (error.code) {
      case 'not-found':
        return 'This record no longer exists.';
      case 'permission-denied':
        return 'This personal record is not available to the current account.';
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'Could not reach your private records. Check your connection.';
      default:
        return 'Your private records could not be loaded. Please try again.';
    }
  }
}
