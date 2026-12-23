// Requires the local demo emulators and seed-entry-demo.mjs.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:myyatra/theme/app_theme.dart';
import 'package:myyatra/theme/appearance.dart';
import 'package:myyatra/screens/settings/settings_screen.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/screens/districts/district_detail_screen.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/journal_entry_model.dart';
import 'package:myyatra/models/recommendation_filters.dart';
import 'package:myyatra/screens/recommendations/yatra_planner_screen.dart';
import 'package:myyatra/screens/journal/journal_screen.dart';
import 'package:myyatra/services/insights_service.dart';
import 'package:myyatra/services/personal_travel_service.dart';
import 'package:myyatra/services/traveler_district_catalog.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late FirebaseAuth auth;
  late FirebaseFirestore db;
  setUpAll(() async {
    final app = await Firebase.initializeApp(
      name: 'story-demo',
      options: const FirebaseOptions(
        apiKey: 'demo-api-key',
        appId: '1:123456789012:android:0123456789abcdef',
        messagingSenderId: '123456789012',
        projectId: 'demo-myyatra',
        storageBucket: 'demo-myyatra.appspot.com',
      ),
    );
    // Android Firestore also expects a default app in standalone test APKs.
    if (!Firebase.apps.any((a) => a.name == '[DEFAULT]')) {
      await Firebase.initializeApp(options: app.options);
    }
    auth = FirebaseAuth.instanceFor(app: app);
    await auth.useAuthEmulator(
      '10.0.2.2',
      const int.fromEnvironment('TEST_AUTH_PORT', defaultValue: 9099),
    );
    db = FirebaseFirestore.instanceFor(app: app);
    db.useFirestoreEmulator(
      '10.0.2.2',
      const int.fromEnvironment('TEST_FIRESTORE_PORT', defaultValue: 8080),
    );
    await auth.createUserWithEmailAndPassword(
      email: 'story${DateTime.now().microsecondsSinceEpoch}@example.test',
      password: 'DemoOnly974',
    );
    TravelProfileSync.instance.recalculateOverride = () async {};
  });
  tearDownAll(() async {
    TravelProfileSync.instance.recalculateOverride = null;
    await auth.signOut();
  });

  Future<void> waitFor(WidgetTester t, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(finder, findsWidgets);
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    await waitFor(t, finder);
    await t.ensureVisible(finder);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(finder);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('Android settings save and reload both appearances', (t) async {
    final appearance = Appearance.instance;
    await appearance.load();
    final original = appearance.value;
    addTearDown(() => appearance.select(original));
    await t.pumpWidget(
      ValueListenableBuilder(
        valueListenable: appearance,
        builder: (_, mode, child) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: const SettingsScreen(),
        ),
      ),
    );
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      await tap(t, find.text(mode == ThemeMode.dark ? 'Dark' : 'Paper'));
      final fresh = Appearance();
      await fresh.load();
      expect(fresh.value, mode);
      fresh.dispose();
      expect(
        Theme.of(t.element(find.byType(AppearancePicker))).brightness,
        mode == ThemeMode.dark ? Brightness.dark : Brightness.light,
      );
    }
  });

  testWidgets(
    'district information gaps and place-specific permits and tickets',
    (t) async {
      final catalog = TravelerDistrictCatalog(auth: auth, firestore: db);
      for (final id in ['kaski', 'kathmandu']) {
        await t.pumpWidget(
          MaterialApp(
            key: ValueKey(id),
            theme: id == "kaski" ? AppTheme.dark : AppTheme.light,
            home: DistrictDetailScreen(
              district: NepalDistrictDirectory.byId(id)!,
              watchDistrict: () => catalog.districts.watchDistrict(id),
              watchPlaces: () => catalog.places.getPlacesForDistrict(id),
              watchVisited: () => Stream.value(<String>{}),
            ),
          ),
        );
        final buttons = find.text('Tickets and permits');
        for (var i = 0; i < 100 && buttons.evaluate().length < 2; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(buttons, findsNWidgets(2));
        await tap(t, buttons.first);
        await waitFor(t, find.text('Information Unavailable'));
        expect(find.text('Information Unavailable'), findsNWidgets(2));
        await tap(t, find.byTooltip('Close'));
        await tap(t, buttons.at(1));
        await waitFor(t, find.textContaining('NPR 1000'));
        if (id == 'kaski') {
          expect(find.textContaining('NPR 3000'), findsOneWidget);
          expect(find.text('Not Required'), findsOneWidget);
        }
        await tap(t, find.byTooltip('Close'));
      }
    },
  );

  testWidgets('planner loads permits for a selected catalog place', (t) async {
    final district = DistrictModel.fromFirestore(
      await db
          .doc('districts/kaski')
          .get(const GetOptions(source: Source.server)),
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: YatraPlannerScreen(
          watchRanked: () =>
              Stream.value([RankedRecommendation(district: district)]),
        ),
      ),
    );
    await tap(t, find.text('Find My Yatra'));
    await tap(t, find.text('Tickets and permits'));
    await waitFor(t, find.text('Information Unavailable'));
    await tap(t, find.text('Choose a place'));
    await tap(t, find.byType(DropdownButton<int>));
    await tap(t, find.text('Annapurna Conservation Area').last);
    await waitFor(t, find.textContaining('NPR 3000'));
    expect(find.textContaining('NPR 1000'), findsOneWidget);
    expect(find.textContaining('SAARC'), findsWidgets);
    expect(find.text('Not Required'), findsOneWidget);
    await tap(t, find.byTooltip('Close'));
  });

  testWidgets('journal lifecycle with server persistence and cancel deletion', (
    t,
  ) async {
    final service = PersonalTravelService(auth: auth, firestore: db);
    final entries = db.collection(
      'users/${auth.currentUser!.uid}/journalEntries',
    );
    const server = GetOptions(source: Source.server);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: JournalScreen(service: service),
      ),
    );
    await waitFor(t, find.text('Your journal is empty'));
    await tap(t, find.byTooltip('Add journal entry'));
    final fields = find.byType(TextFormField);
    await t.enterText(fields.first, 'Sunrise');
    await t.enterText(fields.at(1), 'On the trail');
    await tap(t, find.text('Save entry'));
    await waitFor(t, find.byTooltip('Edit journal entry'));
    final doc = (await entries.get(server)).docs.single;
    expect(doc['body'], 'On the trail');
    await tap(t, find.widgetWithText(ListTile, 'Sunrise'));
    expect(find.text('On the trail'), findsOneWidget);
    await t.enterText(fields.first, 'Sunset');
    await tap(t, find.text('Save Changes'));
    await waitFor(t, find.byTooltip('Delete journal entry'));
    final updated = await doc.reference.get(server);
    expect(updated['title'], 'Sunset');
    expect(updated['createdAt'], doc['createdAt']);
    await tap(t, find.byTooltip('Delete journal entry'));
    await tap(t, find.text('Cancel'));
    expect((await doc.reference.get(server)).exists, isTrue);
    await tap(t, find.byTooltip('Delete journal entry'));
    await tap(t, find.text('Delete'));
    await waitFor(t, find.text('Entry deleted'));
    expect((await doc.reference.get(server)).exists, isFalse);
    expect(find.text('Your journal is empty'), findsOneWidget);
  });

  testWidgets('district activities and confirmed visit survive independently', (
    t,
  ) async {
    final service = PersonalTravelService(auth: auth, firestore: db);
    await service.addJournalEntry(
      JournalEntryModel(
        id: '',
        title: 'Lake',
        body: '',
        activities: 'Hiking',
        districtId: 'kaski',
        placeId: '',
        entryDate: DateTime(2024),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: JournalScreen(service: service),
      ),
    );
    await tap(t, find.byTooltip('Edit journal entry'));
    expect(find.text('Hiking'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).at(2), 'Boating');
    await tap(t, find.text('Save Changes'));
    await tap(t, find.text('Mark visited'));
    await waitFor(t, find.text('District marked visited'));
    expect(await service.hasJournalVisit('kaski'), isTrue);
    final entry = (await service.watchJournalEntries().first).single;
    expect(entry.activities, 'Boating');
    await service.deleteJournalEntry(entry.id);
    expect(await service.hasJournalVisit('kaski'), isTrue);
  });
}
