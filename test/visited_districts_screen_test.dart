import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/screens/onboarding/visited_districts_screen.dart';

void main() {
  testWidgets('lists all 77 canonical districts with unchecked boxes', (
    tester,
  ) async {
    await openPicker(tester);
    expect(find.text('0 of 77 selected'), findsOneWidget);
    final seen = <String>{};
    final list = find.byKey(const Key('visited-districts-scroll'));
    for (var page = 0; page < 25 && seen.length < 77; page++) {
      for (final tile in tester.widgetList<CheckboxListTile>(
        find.byType(CheckboxListTile),
      )) {
        expect(tile.value, isFalse);
        seen.add((tile.key! as ValueKey<String>).value);
      }
      await tester.drag(list, const Offset(0, -280));
      await tester.pumpAndSettle();
    }
    expect(seen, hasLength(77));
    expect(seen, NepalDistrictDirectory.districts.map((d) => d.id).toSet());
  });

  testWidgets('search preserves selections and returns canonical IDs', (
    tester,
  ) async {
    Set<String>? submitted;
    await openPicker(tester, onFinish: (ids) => submitted = ids);
    final search = find.byType(TextField);
    await tester.enterText(search, '  kAsKi ');
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsOneWidget);
    await tester.tap(find.text('Kaski'));
    await tester.pumpAndSettle();

    await tester.enterText(search, 'nawalparasi east');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nawalpur'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 77 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 77 selected'), findsOneWidget);
    expect(find.text('Achham'), findsOneWidget);
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);

    await tester.enterText(search, 'Kaski');
    await tester.pumpAndSettle();
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    await tester.tap(find.text('Finish Setup'));
    expect(submitted, {'kaski', 'nawalparasi-east'});
    expect(() => submitted!.clear(), throwsUnsupportedError);

    await tester.tap(find.byKey(const ValueKey('kaski')));
    await tester.pumpAndSettle();
    expect(find.text('1 of 77 selected'), findsOneWidget);
    expect(submitted, {'kaski', 'nawalparasi-east'});
  });

  testWidgets('Finish Setup submits all 77 selected districts exactly once', (
    tester,
  ) async {
    final submissions = <Set<String>>[];
    await openPicker(tester, onFinish: submissions.add);
    final search = find.byType(TextField);
    for (final district in NepalDistrictDirectory.districts) {
      await tester.enterText(search, district.name);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(district.id)));
      await tester.pumpAndSettle();
    }

    expect(find.text('77 of 77 selected'), findsOneWidget);
    await tester.tap(find.text('Finish Setup'));
    expect(submissions, [
      NepalDistrictDirectory.districts.map((d) => d.id).toSet(),
    ]);
  });

  testWidgets('shows an empty result and can clear it', (tester) async {
    await openPicker(tester);
    await tester.enterText(find.byType(TextField), 'no such district');
    await tester.pumpAndSettle();
    expect(find.text('No districts match your search.'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsWidgets);
  });

  testWidgets('Skip calls only onSkip even with selected districts', (
    tester,
  ) async {
    var skips = 0;
    var finishes = 0;
    await openPicker(
      tester,
      onSkip: () => skips++,
      onFinish: (_) => finishes++,
    );
    await tester.tap(find.text('Achham'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    expect(skips, 1);
    expect(finishes, 0);
  });

  testWidgets('Finish Setup accepts zero selections', (tester) async {
    Set<String>? submitted;
    await openPicker(tester, onFinish: (ids) => submitted = ids);
    await tester.tap(find.text('Finish Setup'));
    expect(submitted, isEmpty);
  });

  testWidgets(
    'pending save blocks Skip and failure preserves selections for retry',
    (tester) async {
      var saves = 0;
      var skips = 0;
      final first = Completer<void>();
      await openPicker(
        tester,
        onSkip: () => skips++,
        onFinish: (ids) {
          expect(ids, {'achham'});
          saves++;
          if (saves == 1) return first.future;
        },
      );
      await tester.tap(find.text('Achham'));
      await tester.pump();
      await tester.tap(find.text('Finish Setup'));
      await tester.pump();
      await tester.tap(find.text('Skip'));
      expect(skips, 0);
      expect(saves, 1);
      first.completeError(StateError('network'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not finish setup'), findsOneWidget);
      expect(find.text('1 of 77 selected'), findsOneWidget);
      await tester.tap(find.text('Finish Setup'));
      await tester.pumpAndSettle();
      expect(saves, 2);
      expect(find.textContaining('Could not finish setup'), findsNothing);
    },
  );
}

Future<void> openPicker(
  WidgetTester tester, {
  VoidCallback? onSkip,
  FutureOr<void> Function(Set<String>)? onFinish,
}) async {
  // Pixel 8 portrait viewport in logical pixels.
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(412, 915);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      home: VisitedDistrictsScreen(
        onSkip: onSkip ?? () {},
        onFinish: onFinish ?? (_) {},
      ),
    ),
  );
}
