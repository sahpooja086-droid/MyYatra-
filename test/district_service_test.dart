import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/services/district_data_validator.dart';
import 'package:myyatra/services/district_service.dart';

void main() {
  group('DistrictModel Firestore conversion', () {
    test('converts document fields and Firestore timestamp', () {
      final updatedAt = DateTime.utc(2026, 1, 2, 3, 4);
      final model = DistrictModel.fromMap('kaski', {
        'name': 'Kaski',
        'province': 'Gandaki',
        'description': 'Lake district',
        'experienceTypes': ['Nature', 'Photography'],
        'updatedAt': Timestamp.fromDate(updatedAt),
      });

      expect(model.id, 'kaski');
      expect(model.name, 'Kaski');
      expect(model.province, 'Gandaki');
      expect(model.description, 'Lake district');
      expect(model.experienceTypes, ['Nature', 'Photography']);
      expect(model.updatedAt!.isAtSameMomentAs(updatedAt), isTrue);
    });

    test('serializes district fields and requests a server timestamp', () {
      final data = _district(
        id: 'kaski',
        name: 'Kaski',
        province: 'Gandaki',
        description: 'Lake district',
        experienceTypes: const ['Nature'],
      ).toFirestore();

      expect(data, containsPair('name', 'Kaski'));
      expect(data, containsPair('province', 'Gandaki'));
      expect(data, containsPair('description', 'Lake district'));
      expect(data, containsPair('experienceTypes', ['Nature']));
      expect(data['updatedAt'], isA<FieldValue>());
      expect(
        data.containsKey('id'),
        isFalse,
      ); // Document ID is the district ID.
    });

    test('keeps culture entries out of district documents and retains legacy reads', () {
      final source = DistrictModel.fromMap('kaski', {
        'name': 'Kaski',
        'province': 'Gandaki',
        'description': 'District',
        'experienceTypes': ['Culture'],
        'culturalFestivals': [
          {
            'name': 'Festival A',
            'usualMonth': 'October',
            'description': 'Annual',
          },
          {'name': 'Festival A', 'usualMonth': 'October'},
          {'name': '', 'usualMonth': 'May'},
        ],
        'localFoods': [
          {'name': 'Dish A', 'description': 'Local dish'},
          {'name': 'Dish A'},
          {'name': null},
        ],
      });
      expect(source.festivals, hasLength(1));
      expect(source.festivals.single.usualMonth, 'October');
      expect(source.localFoods, hasLength(1));
      final serialized = source.toFirestore();
      expect(serialized, isNot(contains('culturalFestivals')));
      expect(serialized, isNot(contains('localFoods')));
      expect(serialized['cultureStorageVersion'], 2);
    });

    test('keeps legacy district fields compatible with cultural fields', () {
      final model = DistrictModel.fromMap('kaski', {
        'name': 'Kaski',
        'province': 'Gandaki',
        'description': 'District',
        'experienceTypes': ['Culture'],
        'bestSeason': 'Autumn',
        'estimatedCost': 'NPR 5,000–10,000',
        'transportNotes': 'Local buses',
        'safetyTips': 'Check the weather',
        'festivals': 'Legacy festival notes',
        'localFood': 'Legacy food notes',
        'culturalFestivals': [
          {'name': 'Festival A', 'usualMonth': 'October'},
        ],
        'localFoods': [
          {'name': 'Dish A'},
        ],
      });

      final serialized = model.toFirestore();

      expect(serialized['bestSeason'], 'Autumn');
      expect(serialized['estimatedCost'], 'NPR 5,000–10,000');
      expect(serialized['transportNotes'], 'Local buses');
      expect(serialized['safetyTips'], 'Check the weather');
      expect(serialized['festivals'], 'Legacy festival notes');
      expect(serialized['localFood'], 'Legacy food notes');
      expect(serialized, isNot(contains('culturalFestivals')));
      expect(serialized, isNot(contains('localFoods')));
    });

    test('omits unset legacy fields from merge update payloads', () {
      final serialized = DistrictModel.fromMap('kaski', {
        'name': 'Kaski',
        'province': 'Gandaki',
        'description': 'District',
        'experienceTypes': ['Culture'],
      }).toFirestore();

      expect(serialized, isNot(contains('bestSeason')));
      expect(serialized, isNot(contains('festivals')));
      expect(serialized, isNot(contains('localFood')));
    });

    test('missing and empty cultural lists remain empty', () {
      final missing = DistrictModel.fromMap('kaski', null);
      final empty = DistrictModel.fromMap('kaski', {
        'culturalFestivals': [],
        'localFoods': [],
      });
      expect(missing.festivals, isEmpty);
      expect(missing.localFoods, isEmpty);
      expect(empty.festivals, isEmpty);
      expect(empty.localFoods, isEmpty);
    });

    test('versioned subcollections replace legacy embedded culture reads', () {
      final snapshot = DistrictModel.fromMap('kaski', {
        'cultureStorageVersion': 2,
        'culturalFestivals': [
          {'name': 'Old festival', 'usualMonth': 'May'},
        ],
        'localFoods': [
          {'name': 'Old dish'},
        ],
      });
      expect(snapshot.festivals, hasLength(1));
      expect(snapshot.localFoods, hasLength(1));
    });

    test('reads malformed legacy fields safely without inventing values', () {
      final model = DistrictModel.fromMap('legacy', {
        'name': null,
        'province': 4,
        'description': null,
        'experienceTypes': ['Nature', 12],
        'updatedAt': 'unknown',
      });

      expect(model.id, 'legacy');
      expect(model.name, isEmpty);
      expect(model.province, isEmpty);
      expect(model.description, isEmpty);
      expect(model.experienceTypes, ['Nature']);
      expect(model.updatedAt, isNull);
    });
  });

  group('DistrictService validation and writes', () {
    test(
      'fetches festival and local dish lists together by district ID',
      () async {
        final festival = const Festival(
          name: 'Festival A',
          usualMonth: 'October',
          description: 'Annual celebration',
        );
        final dish = const LocalDish(name: 'Dish A', description: 'Local dish');
        final repository = _FakeDistrictRepository()
          ..documents['kaski'] = _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Lake district',
            experienceTypes: const ['Culture'],
            festivals: [festival],
            localFoods: [dish],
          );
        final service = DistrictService(repository: repository);

        final culturalInfo = await service.getCulturalInfo('kaski');

        expect(culturalInfo, isNotNull);
        expect(culturalInfo!.districtId, 'kaski');
        expect(culturalInfo.festivals, [festival]);
        expect(culturalInfo.localDishes, [dish]);
        expect(culturalInfo.isEmpty, isFalse);
      },
    );

    test(
      'fetches all festival and local dish entries separately by district ID',
      () async {
        final repository = _FakeDistrictRepository()
          ..documents['kaski'] = _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Lake district',
            experienceTypes: const ['Culture'],
            festivals: const [
              Festival(name: 'Festival A', usualMonth: 'May'),
              Festival(name: 'Festival B', usualMonth: 'October'),
            ],
            localFoods: const [
              LocalDish(name: 'Dish A'),
              LocalDish(name: 'Dish B'),
            ],
          );
        final service = DistrictService(repository: repository);

        final festivals = await service.getFestivalsByDistrictId('kaski');
        final localDishes = await service.getLocalDishesByDistrictId('kaski');

        expect(festivals.map((festival) => festival.name), [
          'Festival A',
          'Festival B',
        ]);
        expect(localDishes.map((dish) => dish.name), ['Dish A', 'Dish B']);
        expect(await service.getFestivalsByDistrictId('mustang'), isEmpty);
        expect(await service.getLocalDishesByDistrictId('mustang'), isEmpty);
      },
    );

    test(
      'returns empty lists for a district without culture and null if missing',
      () async {
        final repository = _FakeDistrictRepository()
          ..documents['kaski'] = _validKaski();
        final service = DistrictService(repository: repository);

        final empty = await service.getCulturalInfo('kaski');
        final missing = await service.getCulturalInfo('mustang');

        expect(empty, isNotNull);
        expect(empty!.festivals, isEmpty);
        expect(empty.localDishes, isEmpty);
        expect(empty.isEmpty, isTrue);
        expect(missing, isNull);
      },
    );

    test(
      'cultural read failures do not fail ordinary district reads',
      () async {
        final repository = _FakeDistrictRepository()
          ..documents['kaski'] = _validKaski()
          ..culturalReadError = FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          );
        final service = DistrictService(repository: repository);

        final districts = await service.getDistricts().first;
        final district = await service.getDistrict('kaski');

        expect(districts.map((item) => item.id), ['kaski']);
        expect(district?.id, 'kaski');
        await expectLater(
          service.getCulturalInfo('kaski'),
          throwsA(isA<DistrictServiceException>()),
        );
      },
    );

    test('watches both cultural lists through the district stream', () async {
      final repository = _FakeDistrictRepository()
        ..documents['kaski'] = _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'Lake district',
          experienceTypes: const ['Culture'],
          festivals: const [Festival(name: 'Festival A', usualMonth: 'May')],
          localFoods: const [LocalDish(name: 'Dish A')],
        );
      final service = DistrictService(repository: repository);

      final culturalInfo = await service.watchCulturalInfo('kaski').first;

      expect(culturalInfo!.festivals.single.name, 'Festival A');
      expect(culturalInfo.localDishes.single.name, 'Dish A');
    });

    test('maps cultural fetch and watch failures to service errors', () async {
      final fetchService = DistrictService(
        repository: _FakeDistrictRepository()
          ..readError = FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
          ),
      );
      await expectLater(
        fetchService.getCulturalInfo('kaski'),
        throwsA(
          isA<DistrictServiceException>().having(
            (error) => error.message,
            'message',
            contains('internet connection'),
          ),
        ),
      );
      await expectLater(
        fetchService.getFestivalsByDistrictId('kaski'),
        throwsA(isA<DistrictServiceException>()),
      );
      await expectLater(
        fetchService.getLocalDishesByDistrictId('kaski'),
        throwsA(isA<DistrictServiceException>()),
      );

      final watchService = DistrictService(
        repository: _FakeDistrictRepository()
          ..watchError = FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
      );
      await expectLater(
        watchService.watchCulturalInfo('kaski').first,
        throwsA(
          isA<DistrictServiceException>().having(
            (error) => error.message,
            'message',
            contains('permission'),
          ),
        ),
      );
    });

    test('creates only normalized data at the stable canonical ID', () async {
      final repository = _FakeDistrictRepository();
      final service = DistrictService(repository: repository);

      await service.addDistrict(
        _district(
          id: 'kaski',
          name: ' KASKI ',
          province: ' gandaki ',
          description: '  Lake district  ',
          experienceTypes: const [' Nature ', 'Food'],
        ),
      );

      final saved = repository.documents['kaski'];
      expect(saved, isNotNull);
      expect(saved!.name, 'Kaski');
      expect(saved.province, 'Gandaki');
      expect(saved.description, 'Lake district');
      expect(saved.experienceTypes, ['Nature', 'Food']);
      expect(repository.createCalls, 1);
    });

    test(
      'rejects duplicate canonical district without overwriting records',
      () async {
        final repository = _FakeDistrictRepository()
          ..documents['legacy-kaski'] = _district(
            id: 'legacy-kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Existing record',
            experienceTypes: const ['Nature'],
          );
        final service = DistrictService(repository: repository);

        await expectLater(
          service.addDistrict(
            _district(
              id: 'kaski',
              name: 'Kaski',
              province: 'Gandaki',
              description: 'New record',
              experienceTypes: const ['Culture'],
            ),
          ),
          throwsA(isA<DistrictDuplicateException>()),
        );

        expect(repository.documents, hasLength(1));
        expect(
          repository.documents['legacy-kaski']!.description,
          'Existing record',
        );
        expect(repository.createCalls, 0);
      },
    );

    test('rejects invalid district and province combinations', () async {
      final repository = _FakeDistrictRepository();
      final service = DistrictService(repository: repository);

      await expectLater(
        service.addDistrict(
          _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Bagmati',
            description: 'Description',
            experienceTypes: const ['Nature'],
          ),
        ),
        throwsA(isA<DistrictValidationException>()),
      );
      expect(repository.createCalls, 0);
    });

    test('rejects a noncanonical ID for a new district', () async {
      final repository = _FakeDistrictRepository();
      final service = DistrictService(repository: repository);

      await expectLater(
        service.addDistrict(
          _district(
            id: 'legacy-kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Description',
            experienceTypes: const ['Nature'],
          ),
        ),
        throwsA(isA<DistrictValidationException>()),
      );
      expect(repository.createCalls, 0);
    });

    test('accepts 30 culture entries and rejects more than 30', () async {
      final validRepository = _FakeDistrictRepository();
      final validService = DistrictService(repository: validRepository);
      await validService.addDistrict(
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          festivals: [
            for (var index = 0; index < 30; index++)
              DistrictFestival(name: 'Festival $index', usualMonth: 'May'),
          ],
          localFoods: [
            for (var index = 0; index < 30; index++)
              DistrictLocalFood(name: 'Dish $index'),
          ],
        ),
      );
      expect(validRepository.documents['kaski']!.festivals, hasLength(30));
      expect(validRepository.documents['kaski']!.localFoods, hasLength(30));

      final invalidRepository = _FakeDistrictRepository();
      final invalidService = DistrictService(repository: invalidRepository);
      final tooManyFestivals = [
        for (var index = 0; index < 31; index++)
          DistrictFestival(name: 'Festival $index', usualMonth: 'May'),
      ];
      final tooManyFoods = [
        for (var index = 0; index < 31; index++)
          DistrictLocalFood(name: 'Dish $index'),
      ];
      for (final culture in [
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          festivals: tooManyFestivals,
        ),
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          localFoods: tooManyFoods,
        ),
      ]) {
        await expectLater(
          invalidService.addDistrict(culture),
          throwsA(isA<DistrictValidationException>()),
        );
      }
      expect(invalidRepository.createCalls, 0);
    });

    test('rejects invalid festival and local food fields', () async {
      final service = DistrictService(repository: _FakeDistrictRepository());
      final invalidRecords = [
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          festivals: const [DistrictFestival(name: ' ', usualMonth: 'May')],
        ),
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          festivals: [
            DistrictFestival(
              name: List.filled(121, 'F').join(),
              usualMonth: 'May',
            ),
          ],
        ),
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          festivals: const [
            DistrictFestival(name: 'Festival', usualMonth: ' '),
          ],
        ),
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          festivals: [
            DistrictFestival(
              name: 'Festival',
              usualMonth: List.filled(81, 'M').join(),
            ),
          ],
        ),
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          festivals: [
            DistrictFestival(
              name: 'Festival',
              usualMonth: 'May',
              description: List.filled(501, 'x').join(),
            ),
          ],
        ),
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          localFoods: const [DistrictLocalFood(name: ' ')],
        ),
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          localFoods: [DistrictLocalFood(name: List.filled(121, 'D').join())],
        ),
        _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'District',
          experienceTypes: const ['Culture'],
          localFoods: [
            DistrictLocalFood(
              name: 'Dish',
              description: List.filled(501, 'x').join(),
            ),
          ],
        ),
      ];

      for (final record in invalidRecords) {
        await expectLater(
          service.addDistrict(record),
          throwsA(isA<DistrictValidationException>()),
        );
      }
    });

    test(
      'rejects unknown districts, empty required text, and unsupported types',
      () async {
        final repository = _FakeDistrictRepository();
        final service = DistrictService(repository: repository);

        final invalidRecords = [
          _district(
            id: 'not-a-district',
            name: 'Atlantis',
            province: 'Gandaki',
            description: 'Description',
            experienceTypes: const ['Nature'],
          ),
          _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: '  ',
            experienceTypes: const ['Nature'],
          ),
          _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Description',
            experienceTypes: const ['Other'],
          ),
          _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Description',
            experienceTypes: const ['Nature', 'Nature'],
          ),
        ];

        for (final invalidRecord in invalidRecords) {
          await expectLater(
            service.addDistrict(invalidRecord),
            throwsA(isA<DistrictValidationException>()),
          );
        }
        expect(repository.createCalls, 0);
      },
    );

    test(
      'rejects an update to a legacy document ID for administrator review',
      () async {
        final repository = _FakeDistrictRepository()
          ..documents['old-kaski-id'] = _district(
            id: 'old-kaski-id',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Old description',
            experienceTypes: const ['Nature'],
          );
        final service = DistrictService(repository: repository);

        await expectLater(
          service.updateDistrict(
            _district(
              id: 'old-kaski-id',
              name: 'Kaski',
              province: 'Gandaki',
              description: '  Updated description  ',
              experienceTypes: const ['Culture'],
            ),
          ),
          throwsA(
            isA<DistrictLegacyRecordException>().having(
              (error) => error.message,
              'message',
              allOf(contains('legacy document ID'), contains('administrator')),
            ),
          ),
        );

        expect(repository.documents.keys, ['old-kaski-id']);
        expect(
          repository.documents['old-kaski-id']!.description,
          'Old description',
        );
        expect(repository.updateCalls, 0);
        expect(repository.createCalls, 0);
      },
    );

    test(
      'updates an existing canonical district without changing its ID',
      () async {
        final repository = _FakeDistrictRepository()
          ..documents['kaski'] = _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Old description',
            experienceTypes: const ['Nature'],
          );
        final service = DistrictService(repository: repository);

        await service.updateDistrict(
          _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: '  Updated description  ',
            experienceTypes: const ['Culture'],
          ),
        );

        expect(repository.documents.keys, ['kaski']);
        expect(
          repository.documents['kaski']!.description,
          'Updated description',
        );
        expect(repository.updateCalls, 1);
        expect(repository.createCalls, 0);
      },
    );

    test(
      'refuses to change the identity of an existing district record',
      () async {
        final repository = _FakeDistrictRepository()
          ..documents['kaski'] = _district(
            id: 'kaski',
            name: 'Kaski',
            province: 'Gandaki',
            description: 'Original record',
            experienceTypes: const ['Nature'],
          );
        final service = DistrictService(repository: repository);

        await expectLater(
          service.updateDistrict(
            _district(
              id: 'kaski',
              name: 'Kathmandu',
              province: 'Bagmati',
              description: 'Attempted reassignment',
              experienceTypes: const ['Culture'],
            ),
          ),
          throwsA(isA<DistrictValidationException>()),
        );

        expect(repository.documents.keys, ['kaski']);
        expect(repository.documents['kaski']!.name, 'Kaski');
        expect(repository.documents['kaski']!.description, 'Original record');
        expect(repository.updateCalls, 0);
      },
    );

    test('deletes a canonical district document', () async {
      final repository = _FakeDistrictRepository()
        ..documents['kaski'] = _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'Existing record',
          experienceTypes: const ['Nature'],
          updatedAt: DateTime.utc(2026),
        );
      final service = DistrictService(repository: repository);

      await service.deleteDistrict('kaski');

      expect(repository.documents, isEmpty);
      expect(repository.deleteCalls, 1);
    });

    test('refuses to delete a legacy document ID', () async {
      final repository = _FakeDistrictRepository()
        ..documents['legacy-kaski'] = _district(
          id: 'legacy-kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: 'Existing legacy record',
          experienceTypes: const ['Nature'],
        );
      final service = DistrictService(repository: repository);

      await expectLater(
        service.deleteDistrict('legacy-kaski'),
        throwsA(isA<DistrictLegacyRecordException>()),
      );

      expect(repository.documents.keys, ['legacy-kaski']);
      expect(repository.deleteCalls, 0);
    });

    test('refuses to delete a canonical ID with malformed identity', () async {
      final repository = _FakeDistrictRepository()
        ..documents['kaski'] = _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Bagmati',
          description: 'Malformed record',
          experienceTypes: const ['Nature'],
          updatedAt: DateTime.utc(2026),
        );
      final service = DistrictService(repository: repository);

      await expectLater(
        service.deleteDistrict('kaski'),
        throwsA(isA<DistrictValidationException>()),
      );

      expect(repository.documents['kaski']?.province, 'Bagmati');
      expect(repository.deleteCalls, 0);
    });

    test('refuses to delete a canonical record with invalid fields', () async {
      final repository = _FakeDistrictRepository()
        ..documents['kaski'] = _district(
          id: 'kaski',
          name: 'Kaski',
          province: 'Gandaki',
          description: '   ',
          experienceTypes: const ['Nature'],
          updatedAt: DateTime.utc(2026),
        );
      final service = DistrictService(repository: repository);

      await expectLater(
        service.deleteDistrict('kaski'),
        throwsA(isA<DistrictValidationException>()),
      );

      expect(repository.documents['kaski']?.description, '   ');
      expect(repository.deleteCalls, 0);
    });

    test('returns friendly permission and network messages', () async {
      final permissionRepository = _FakeDistrictRepository()
        ..createError = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
        );
      final permissionService = DistrictService(
        repository: permissionRepository,
      );
      await expectLater(
        permissionService.addDistrict(_validKaski()),
        throwsA(
          isA<DistrictServiceException>().having(
            (error) => error.message,
            'message',
            contains('permission'),
          ),
        ),
      );

      final networkRepository = _FakeDistrictRepository()
        ..createError = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
        );
      final networkService = DistrictService(repository: networkRepository);
      await expectLater(
        networkService.addDistrict(_validKaski()),
        throwsA(
          isA<DistrictServiceException>().having(
            (error) => error.message,
            'message',
            contains('internet connection'),
          ),
        ),
      );
    });
  });
}

DistrictModel _validKaski() => _district(
  id: 'kaski',
  name: 'Kaski',
  province: 'Gandaki',
  description: 'Lake district',
  experienceTypes: const ['Nature'],
);

DistrictModel _district({
  required String id,
  required String name,
  required String province,
  required String description,
  required List<String> experienceTypes,
  DateTime? updatedAt,
  List<DistrictFestival> festivals = const [],
  List<DistrictLocalFood> localFoods = const [],
}) {
  return DistrictModel(
    id: id,
    name: name,
    province: province,
    description: description,
    experienceTypes: experienceTypes,
    updatedAt: updatedAt,
    festivals: festivals,
    localFoods: localFoods,
  );
}

class _FakeDistrictRepository implements DistrictRepository {
  final Map<String, DistrictModel> documents = {};
  Object? createError;
  Object? readError;
  Object? watchError;
  Object? culturalReadError;
  int createCalls = 0;
  int updateCalls = 0;
  int deleteCalls = 0;

  @override
  Stream<List<DistrictModel>> watchAll() =>
      Stream.value(documents.values.toList());

  @override
  Stream<DistrictModel?> watchById(String id) => watchError == null
      ? Stream.value(documents[id])
      : Stream.error(watchError!);

  @override
  Future<DistrictModel?> getById(String id) async {
    final error = readError;
    if (error != null) throw error;
    return documents[id];
  }

  @override
  Future<DistrictCulturalInfo?> getCulturalInfoByDistrictId(
    String districtId,
  ) async {
    final error = culturalReadError ?? readError;
    if (error != null) throw error;
    final district = documents[districtId];
    return district == null
        ? null
        : DistrictCulturalInfo.fromDistrict(district);
  }

  @override
  Stream<DistrictCulturalInfo?> watchCulturalInfoByDistrictId(
    String districtId,
  ) {
    final error = culturalReadError ?? watchError;
    if (error != null) return Stream.error(error);
    final district = documents[districtId];
    return Stream.value(
      district == null ? null : DistrictCulturalInfo.fromDistrict(district),
    );
  }

  @override
  Future<List<Festival>> getFestivalsByDistrictId(String districtId) async {
    final error = readError;
    if (error != null) throw error;
    return documents[districtId]?.festivals ?? const [];
  }

  @override
  Future<List<LocalDish>> getLocalDishesByDistrictId(String districtId) async {
    final error = readError;
    if (error != null) throw error;
    return documents[districtId]?.localFoods ?? const [];
  }

  @override
  Future<bool> containsDistrict(
    NepalDistrict district, {
    String? excludingDocumentId,
  }) async {
    return documents.entries.any((entry) {
      if (entry.key == excludingDocumentId) return false;
      final canonical =
          NepalDistrictDirectory.byId(entry.key) ??
          NepalDistrictDirectory.byName(entry.value.name);
      return canonical?.id == district.id;
    });
  }

  @override
  Future<void> create(DistrictModel district) async {
    final error = createError;
    if (error != null) throw error;
    if (documents.containsKey(district.id)) {
      throw DistrictDuplicateException(district.name);
    }
    createCalls++;
    documents[district.id] = district;
  }

  @override
  Future<void> update(DistrictModel district) async {
    if (!documents.containsKey(district.id)) {
      throw DistrictNotFoundException(district.id);
    }
    updateCalls++;
    documents[district.id] = district;
  }

  @override
  Future<void> delete(String id) async {
    if (!documents.containsKey(id)) throw DistrictNotFoundException(id);
    deleteCalls++;
    documents.remove(id);
  }
}
