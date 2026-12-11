import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/models/visit_model.dart';

void main() {
  test(
    'onboarding serializes an explicit unknown date and no place or rating',
    () {
      final visit = VisitModel.fromOnboarding(
        NepalDistrictDirectory.byId('kaski')!,
      );
      expect(visit.id, 'onboarding--kaski');
      final saved = visit.toFirestore();
      expect(saved['districtName'], 'Kaski');
      expect(saved.containsKey('visitedAt'), isTrue);
      expect(saved['visitedAt'], isNull);
      expect(saved['createdAt'], isA<FieldValue>());
      expect(saved.containsKey('placeId'), isFalse);
      expect(saved.containsKey('rating'), isFalse);
      expect(VisitModel.fromMap(visit.id, saved).visitedAt, isNull);
    },
  );

  test('dated visits retain their place, date, and rating', () {
    final date = DateTime.utc(2022, 2, 5);
    final visit = VisitModel.fromMap('manual', {
      'districtId': 'kaski',
      'placeId': 'kaski--sarangkot',
      'placeName': 'Sarangkot',
      'visitedAt': Timestamp.fromDate(date),
      'rating': 4,
    });
    expect(visit.isOnboardingVisit, isFalse);
    expect(visit.visitedAt?.isAtSameMomentAs(date), isTrue);
    expect(visit.toFirestore()['placeName'], 'Sarangkot');
    expect(visit.toFirestore()['rating'], 4);
  });

  test(
    'a selected Place is copied into a dated owner-private visit payload',
    () {
      final date = DateTime.utc(2026, 12, 1);
      final saved = VisitModel.forPlace(
        id: 'new-visit',
        place: const PlaceModel(
          id: 'kaski--phewa-lake',
          districtId: 'kaski',
          name: 'Phewa Lake',
          category: 'Nature',
          description: 'A lake in Pokhara.',
        ),
        visitedAt: date,
        rating: 4,
      ).toFirestore();
      expect(
        saved.keys,
        unorderedEquals([
          'districtId',
          'placeId',
          'placeName',
          'visitedAt',
          'rating',
          'notes',
          'createdAt',
          'updatedAt',
        ]),
      );
      final visit = VisitModel.fromMap('new-visit', saved);
      expect(visit.placeId, 'kaski--phewa-lake');
      expect(visit.placeName, 'Phewa Lake');
      expect(visit.districtId, 'kaski');
      expect(visit.visitedAt?.isAtSameMomentAs(date), isTrue);
      expect(visit.rating, 4);
      expect(visit.isDistrictOnlyVisit, isFalse);
    },
  );
}
