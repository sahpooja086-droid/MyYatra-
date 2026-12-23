import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/screens/admin/district_management_screen.dart';
import 'package:myyatra/screens/admin/place_management_screen.dart';
import 'package:myyatra/theme/app_theme.dart';

final _kaski = DistrictModel(
  id: 'kaski',
  name: 'Kaski',
  province: 'Gandaki',
  description: 'District fixture',
  experienceTypes: const ['Nature'],
);

const _longDistrictName = 'A District Name That Is Deliberately Very Long';
final _longDistrict = DistrictModel(
  id: 'long-district',
  name: _longDistrictName,
  province: 'Gandaki',
  description: 'Layout fixture',
  experienceTypes: const ['Culture'],
);

const _place = PlaceModel(
  id: 'long-district--temple',
  name: 'Temple fixture',
  districtId: 'long-district',
  category: 'Culture',
  description: 'Place fixture',
);

void main() {
  for (final (label, size, scale) in [
    ('compact with large text', const Size(320, 640), 1.5),
    ('standard', const Size(412, 915), 1.0),
  ]) {
    testWidgets(
      'District controls scroll at $label with and without keyboard',
      (tester) async {
        await _mount(
          tester,
          size,
          scale,
          DistrictManagementScreen(
            isAdministrator: true,
            districtsStreamFactory: () => Stream.value([_kaski]),
          ),
        );
        await _checkKeyboardLayouts(
          tester,
          searchKey: 'district-search-field',
          filterKey: 'district-province-filter',
          search: 'kaski',
          record: 'Kaski',
          addLabel: 'Add District',
        );
      },
    );

    testWidgets('Place controls scroll at $label and long names fit', (
      tester,
    ) async {
      await _mount(
        tester,
        size,
        scale,
        PlaceManagementScreen(
          isAdministrator: true,
          initialDistricts: [_kaski, _longDistrict],
          initialPlaces: const [_place],
        ),
      );
      await _checkKeyboardLayouts(
        tester,
        searchKey: 'place-search-field',
        filterKey: 'place-district-filter',
        search: 'temple',
        record: 'Temple fixture',
        addLabel: 'Add Place',
        category: 'Culture',
      );
      final filter = find.byKey(const Key('place-district-filter'));
      tester.state<ScrollableState>(_verticalList).position.jumpTo(0);
      await tester.pumpAndSettle();
      await _reveal(tester, filter);
      await tester.tap(filter);
      await tester.pumpAndSettle();
      final option = find.text(_longDistrictName).hitTestable();
      expect(option, findsOneWidget);
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<Text>(find.text(_longDistrictName)).overflow,
        TextOverflow.ellipsis,
      );
      expect(find.text('Temple fixture'), findsOneWidget);
    });
  }
}

Future<void> _mount(
  WidgetTester tester,
  Size size,
  double scale,
  Widget screen,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: screen,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _checkKeyboardLayouts(
  WidgetTester tester, {
  required String searchKey,
  required String filterKey,
  required String search,
  required String record,
  required String addLabel,
  String? category,
}) async {
  final searchField = find.byKey(Key(searchKey));
  final filter = find.byKey(Key(filterKey));

  expect(tester.takeException(), isNull);
  expect(find.text(addLabel), findsOneWidget);
  await tester.showKeyboard(searchField);
  tester.view.viewInsets = const FakeViewPadding(bottom: 300);
  await tester.enterText(searchField, search);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(find.text(addLabel), findsNothing);
  if (category != null) {
    final chip = find.widgetWithText(ChoiceChip, category);
    await tester.ensureVisible(chip);
    expect(chip.hitTestable(), findsOneWidget);
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }
  await _reveal(tester, filter);
  expect(filter.hitTestable(), findsOneWidget);
  await _reveal(tester, find.text(record));
  expect(find.text(record).hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);

  tester.view.resetViewInsets();
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
  expect(find.text(addLabel), findsOneWidget);
  expect(find.text(record), findsOneWidget);
  expect(tester.takeException(), isNull);
}

final _verticalList = find.byWidgetPredicate(
  (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
);

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.dragUntilVisible(target, _verticalList, const Offset(0, -70));
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
}
