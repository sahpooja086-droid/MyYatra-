import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/user_profile.dart';

void main() {
  test('loads the profile fields stored on the authenticated user document', () {
    final profile = UserProfile.fromFirestore('uid-123', {
      'fullName': 'L. B. Gurung',
      'email': 'traveler@example.test',
      'ageRange': '18-25',
      'occupation': 'Employed',
      'travelCompanions': ['Family', 'Friends'],
      'policyAccepted': true,
    });

    expect(profile.uid, 'uid-123');
    expect(profile.fullName, 'L. B. Gurung');
    expect(profile.email, 'traveler@example.test');
    expect(profile.ageRange, '18-25');
    expect(profile.occupation, 'Employed');
    expect(profile.travelCompanions, ['Family', 'Friends']);
  });

  test('detects recommendation preference changes without considering order', () {
    const original = UserProfile(
      uid: 'uid-123',
      fullName: 'Traveler',
      email: 'traveler@example.test',
      ageRange: '18-25',
      occupation: 'Employed',
      travelCompanions: ['Family', 'Friends'],
    );
    final sameChoicesReordered = original.copyWith(
      travelCompanions: ['Friends', 'Family'],
    );
    final changedChoices = original.copyWith(occupation: 'Student');

    expect(original.sameRecommendationPreferences(sameChoicesReordered), isTrue);
    expect(original.sameRecommendationPreferences(changedChoices), isFalse);
  });
}
