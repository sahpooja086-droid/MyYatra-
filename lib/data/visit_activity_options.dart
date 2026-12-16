/// Canonical activity types a traveller can attach to a visit.
///
/// These match the district experience categories so recorded activities can
/// contribute directly to Journey DNA without an extra mapping table.
const List<String> visitActivityOptions = [
  'Nature',
  'Adventure',
  'Culture',
  'Historical',
  'Food',
  'Religious/Spiritual',
];

String? normalizeVisitActivity(String value) {
  final normalized = value.trim().toLowerCase();
  return switch (normalized) {
    'nature' => 'Nature',
    'adventure' => 'Adventure',
    'culture' || 'cultural' => 'Culture',
    'history' || 'historical' => 'Historical',
    'food' => 'Food',
    'photography' => 'Photography',
    'religious/spiritual' || 'spiritual' || 'religion' =>
      'Religious/Spiritual',
    _ => null,
  };
}
