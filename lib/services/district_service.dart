import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/nepal_district_directory.dart';
import '../models/district_model.dart';
import 'district_data_validator.dart';
import 'district_mutation_service.dart';

abstract interface class DistrictRepository {
  Stream<List<DistrictModel>> watchAll();

  Stream<DistrictModel?> watchById(String id);

  Future<DistrictModel?> getById(String id);

  Future<DistrictCulturalInfo?> getCulturalInfoByDistrictId(String districtId);

  Stream<DistrictCulturalInfo?> watchCulturalInfoByDistrictId(
    String districtId,
  );

  Future<List<Festival>> getFestivalsByDistrictId(String districtId);

  Future<List<LocalDish>> getLocalDishesByDistrictId(String districtId);

  Future<bool> containsDistrict(
    NepalDistrict district, {
    String? excludingDocumentId,
  });

  Future<void> create(DistrictModel district);

  Future<void> update(DistrictModel district);

  Future<void> delete(String id);
}

class DistrictServiceException implements Exception {
  const DistrictServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DistrictDuplicateException extends DistrictServiceException {
  const DistrictDuplicateException(String districtName)
    : super('$districtName already exists. Existing data was not changed.');
}

class DistrictNotFoundException extends DistrictServiceException {
  const DistrictNotFoundException(String id)
    : super('District “$id” was not found.');
}

class DistrictLegacyRecordException extends DistrictServiceException {
  const DistrictLegacyRecordException(String districtName)
    : super(
        '$districtName uses a legacy document ID. An administrator must '
        'review this record before it can be updated.',
      );
}

class DistrictLegacyCultureDataException extends DistrictServiceException {
  const DistrictLegacyCultureDataException()
    : super(
        'This district still stores cultural information in its existing '
        'document. Review and migrate that data before editing its culture '
        'entries. No changes were made.',
      );
}

class FirestoreDistrictRepository implements DistrictRepository {
  FirestoreDistrictRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _districts =>
      _firestore.collection('districts');

  CollectionReference<Map<String, dynamic>> _festivals(String districtId) =>
      _districts.doc(districtId).collection('culturalFestivals');

  CollectionReference<Map<String, dynamic>> _localFoods(String districtId) =>
      _districts.doc(districtId).collection('localFoods');

  static String _cultureEntryId(int index) =>
      (index + 1).toString().padLeft(2, '0');

  Future<DistrictModel> _withCulture(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) async {
    final festivalSnapshot = await _festivals(document.id).get();
    final foodSnapshot = await _localFoods(document.id).get();
    return DistrictModel.fromFirestoreWithCulture(
      document,
      festivals: _orderedEntries(festivalSnapshot.docs)
          .map((entry) => Festival.fromMap(entry.data()))
          .toList(growable: false),
      localFoods: _orderedEntries(foodSnapshot.docs)
          .map((entry) => LocalDish.fromMap(entry.data()))
          .toList(growable: false),
    );
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _orderedEntries(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> entries,
  ) => [...entries]..sort((left, right) => left.id.compareTo(right.id));

  @override
  Stream<List<DistrictModel>> watchAll() {
    return _districts.snapshots().map(
      (snapshot) => snapshot.docs
          .map(DistrictModel.fromFirestore)
          .toList(growable: false),
    );
  }

  @override
  Stream<DistrictModel?> watchById(String id) => _districts
      .doc(id)
      .snapshots()
      .map(
        (document) =>
            document.exists ? DistrictModel.fromFirestore(document) : null,
      );

  @override
  Future<DistrictModel?> getById(String id) async {
    final document = await _districts.doc(id).get();
    if (!document.exists) return null;
    return DistrictModel.fromFirestore(document);
  }

  @override
  Future<DistrictCulturalInfo?> getCulturalInfoByDistrictId(
    String districtId,
  ) async {
    final document = await _districts.doc(districtId).get();
    if (!document.exists) return null;
    final district = await _withCulture(document);
    return DistrictCulturalInfo.fromDistrict(district);
  }

  @override
  Stream<DistrictCulturalInfo?> watchCulturalInfoByDistrictId(
    String districtId,
  ) => _districts.doc(districtId).snapshots().asyncMap((document) async {
    if (!document.exists) return null;
    final district = await _withCulture(document);
    return DistrictCulturalInfo.fromDistrict(district);
  });

  @override
  Future<List<Festival>> getFestivalsByDistrictId(String districtId) async {
    final snapshot = await _festivals(districtId).get();
    return _orderedEntries(snapshot.docs)
        .map((entry) => Festival.fromMap(entry.data()))
        .toList(growable: false);
  }

  @override
  Future<List<LocalDish>> getLocalDishesByDistrictId(String districtId) async {
    final snapshot = await _localFoods(districtId).get();
    return _orderedEntries(snapshot.docs)
        .map((entry) => LocalDish.fromMap(entry.data()))
        .toList(growable: false);
  }

  @override
  Future<bool> containsDistrict(
    NepalDistrict district, {
    String? excludingDocumentId,
  }) async {
    final snapshot = await _districts.get();
    for (final document in snapshot.docs) {
      if (document.id == excludingDocumentId) continue;
      final existing = DistrictModel.fromFirestore(document);
      final canonical =
          NepalDistrictDirectory.byId(document.id) ??
          NepalDistrictDirectory.byName(existing.name);
      if (canonical?.id == district.id) return true;
    }
    return false;
  }

  @override
  Future<void> create(DistrictModel district) async {
    final reference = _districts.doc(district.id);
    await _firestore.runTransaction<void>((transaction) async {
      final existing = await transaction.get(reference);
      if (existing.exists) {
        final canonical = NepalDistrictDirectory.byId(district.id);
        throw DistrictDuplicateException(canonical?.name ?? district.name);
      }
      transaction.set(reference, district.toFirestore(forCreate: true));
      for (var index = 0; index < district.festivals.length; index++) {
        transaction.set(
          _festivals(district.id).doc(_cultureEntryId(index)),
          district.festivals[index].toMap(),
        );
      }
      for (var index = 0; index < district.localFoods.length; index++) {
        transaction.set(
          _localFoods(district.id).doc(_cultureEntryId(index)),
          district.localFoods[index].toMap(),
        );
      }
    });
  }

  @override
  Future<void> update(DistrictModel district) async {
    final reference = _districts.doc(district.id);
    await _firestore.runTransaction<void>((transaction) async {
      final existing = await transaction.get(reference);
      if (!existing.exists) throw DistrictNotFoundException(district.id);
      final existingData = existing.data()!;
      final replaceFestivals =
          district.replaceTravelDetails || district.festivals.isNotEmpty;
      final replaceFoods =
          district.replaceTravelDetails || district.localFoods.isNotEmpty;
      final hasLegacyCulture =
          (existingData['culturalFestivals'] is List &&
              (existingData['culturalFestivals'] as List).isNotEmpty) ||
          (existingData['localFoods'] is List &&
              (existingData['localFoods'] as List).isNotEmpty);
      if (existingData['cultureStorageVersion'] != 2 &&
          hasLegacyCulture &&
          (replaceFestivals || replaceFoods)) {
        throw const DistrictLegacyCultureDataException();
      }

      final districtData = district.toFirestore();
      if (!replaceFestivals && !replaceFoods) {
        districtData.remove('cultureStorageVersion');
      }
      transaction.update(reference, {
        ...districtData,
        if (district.replaceTravelDetails && district.lessExplored == null)
          'lessExplored': FieldValue.delete(),
        if (district.replaceTravelDetails)
          for (final key in DistrictModel.travelDetailLabels.keys)
            if (!district.travelDetails.containsKey(key))
              key: FieldValue.delete(),
      });
      if (replaceFestivals) {
        for (var index = 0; index < 30; index++) {
          final reference = _festivals(district.id).doc(_cultureEntryId(index));
          if (index < district.festivals.length) {
            transaction.set(reference, district.festivals[index].toMap());
          } else {
            transaction.delete(reference);
          }
        }
      }
      if (replaceFoods) {
        for (var index = 0; index < 30; index++) {
          final reference = _localFoods(district.id)
              .doc(_cultureEntryId(index));
          if (index < district.localFoods.length) {
            transaction.set(reference, district.localFoods[index].toMap());
          } else {
            transaction.delete(reference);
          }
        }
      }
    });
  }

  @override
  Future<void> delete(String id) async {
    final reference = _districts.doc(id);
    await _firestore.runTransaction<void>((transaction) async {
      final existing = await transaction.get(reference);
      if (!existing.exists) throw DistrictNotFoundException(id);
      final index = await transaction.get(
        _firestore.doc('internal/placeReferenceIndex'),
      );
      final counter = await transaction.get(
        _firestore.doc('districtPlaceCounts/$id'),
      );
      final count = counter.exists ? counter.data()!['count'] : 0;
      if (!index.exists || count is! int || count < 0) {
        throw const DistrictServiceException(
          'Place references need verification before this district can be '
          'deleted. No changes were made.',
        );
      }
      if (count > 0) {
        throw const DistrictServiceException(
          'This district cannot be deleted because one or more places '
          'reference it.',
        );
      }
      for (var slot = 0; slot < 30; slot++) {
        transaction.delete(_festivals(id).doc(_cultureEntryId(slot)));
        transaction.delete(_localFoods(id).doc(_cultureEntryId(slot)));
      }
      transaction.delete(reference);
    });
  }
}

class DistrictService implements DistrictMutationService {
  DistrictService({DistrictRepository? repository})
    : _repository = repository ?? FirestoreDistrictRepository();

  final DistrictRepository _repository;

  Stream<List<DistrictModel>> getDistricts() async* {
    try {
      await for (final districts in _repository.watchAll()) {
        yield districts;
      }
    } on DistrictServiceException {
      rethrow;
    } on FirebaseException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _friendlyFirestoreError(error, 'read'),
        stackTrace,
      );
    }
  }

  Future<DistrictModel?> getDistrict(String id) {
    if (id.trim().isEmpty) {
      throw const DistrictValidationException('District ID is required.');
    }
    return _runFirestoreOperation('read', () => _repository.getById(id));
  }

  /// Fetches both cultural subcollections through the existing district read.
  /// An existing district with no entries returns an empty cultural model;
  /// an unknown district returns null.
  Future<DistrictCulturalInfo?> getCulturalInfo(String districtId) async {
    if (districtId.trim().isEmpty) {
      throw const DistrictValidationException('District ID is required.');
    }
    return _runFirestoreOperation(
      'read',
      () => _repository.getCulturalInfoByDistrictId(districtId),
    );
  }

  /// Fetches all festival entries with one collection query.
  Future<List<Festival>> getFestivalsByDistrictId(String districtId) {
    if (districtId.trim().isEmpty) {
      throw const DistrictValidationException('District ID is required.');
    }
    return _runFirestoreOperation(
      'read',
      () => _repository.getFestivalsByDistrictId(districtId),
    );
  }

  /// Fetches all local dish entries with one collection query.
  Future<List<LocalDish>> getLocalDishesByDistrictId(String districtId) {
    if (districtId.trim().isEmpty) {
      throw const DistrictValidationException('District ID is required.');
    }
    return _runFirestoreOperation(
      'read',
      () => _repository.getLocalDishesByDistrictId(districtId),
    );
  }

  /// Delivers current catalog data and later edits to traveler district pages.
  Stream<DistrictModel?> watchDistrict(String id) async* {
    if (NepalDistrictDirectory.byId(id) == null) {
      throw const DistrictValidationException('Select a canonical district.');
    }
    try {
      yield* _repository.watchById(id);
    } on FirebaseException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _friendlyFirestoreError(error, 'read'),
        stackTrace,
      );
    }
  }

  /// Watches the same district source and exposes both cultural collections.
  Stream<DistrictCulturalInfo?> watchCulturalInfo(String districtId) async* {
    if (NepalDistrictDirectory.byId(districtId) == null) {
      throw const DistrictValidationException('Select a canonical district.');
    }
    try {
      await for (final culturalInfo
          in _repository.watchCulturalInfoByDistrictId(districtId)) {
        yield culturalInfo;
      }
    } on DistrictServiceException {
      rethrow;
    } on FirebaseException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _friendlyFirestoreError(error, 'read'),
        stackTrace,
      );
    }
  }

  @override
  Future<void> addDistrict(DistrictModel district) async {
    final normalized = DistrictDataValidator.normalize(
      district,
      isCreate: true,
    );
    final canonical = NepalDistrictDirectory.byId(normalized.id)!;

    await _runFirestoreOperation('create', () async {
      if (await _repository.containsDistrict(canonical)) {
        throw DistrictDuplicateException(canonical.name);
      }
      await _repository.create(normalized);
    });
  }

  @override
  Future<void> updateDistrict(DistrictModel district) async {
    final normalized = DistrictDataValidator.normalize(
      district,
      isCreate: false,
    );
    final canonical = NepalDistrictDirectory.byName(normalized.name)!;

    await _runFirestoreOperation('update', () async {
      final existing = await _repository.getById(normalized.id);
      if (existing == null) throw DistrictNotFoundException(normalized.id);
      final existingCanonical = NepalDistrictDirectory.byId(existing.id);
      if (existingCanonical == null) {
        throw DistrictLegacyRecordException(canonical.name);
      }
      if (existing.name != existingCanonical.name ||
          existing.province != existingCanonical.province) {
        throw const DistrictValidationException(
          'The existing district name or province does not match its document '
          'ID. No changes were made.',
        );
      }
      if (existingCanonical.id != canonical.id) {
        throw const DistrictValidationException(
          'A district record’s canonical identity cannot be changed. No '
          'changes were made.',
        );
      }
      if (await _repository.containsDistrict(
        canonical,
        excludingDocumentId: normalized.id,
      )) {
        throw DistrictDuplicateException(canonical.name);
      }
      await _repository.update(normalized);
    });
  }

  @override
  Future<void> deleteDistrict(String id) {
    if (id.trim().isEmpty) {
      throw const DistrictValidationException('District ID is required.');
    }
    return _runFirestoreOperation('delete', () async {
      final existing = await _repository.getById(id);
      if (existing == null) throw DistrictNotFoundException(id);

      final canonical = NepalDistrictDirectory.byId(id);
      if (canonical == null) {
        throw DistrictLegacyRecordException(existing.name);
      }
      if (existing.name != canonical.name ||
          existing.province != canonical.province) {
        throw const DistrictValidationException(
          'The existing district name or province does not match its '
          'canonical document ID. No changes were made.',
        );
      }
      DistrictDataValidator.normalize(existing, isCreate: false);
      if (existing.updatedAt == null) {
        throw const DistrictValidationException(
          'The existing district record has no valid updated date. No '
          'changes were made.',
        );
      }

      await _repository.delete(id);
    });
  }

  Future<T> _runFirestoreOperation<T>(
    String operation,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on DistrictServiceException {
      rethrow;
    } on FirebaseException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _friendlyFirestoreError(error, operation),
        stackTrace,
      );
    }
  }

  DistrictServiceException _friendlyFirestoreError(
    FirebaseException error,
    String operation,
  ) {
    switch (error.code) {
      case 'permission-denied':
        return DistrictServiceException(
          'You do not have permission to $operation district data. Admin '
          'authorization may be required.',
        );
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return DistrictServiceException(
          'Could not connect to Firestore to $operation district data. '
          'Check your internet connection and try again.',
        );
      case 'not-found':
        return const DistrictServiceException(
          'The requested district record could not be found.',
        );
      default:
        return DistrictServiceException(
          'Could not $operation district data. Please try again.',
        );
    }
  }
}
