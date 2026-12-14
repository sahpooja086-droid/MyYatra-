import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/theme/app_theme.dart';
import 'package:myyatra/theme/showcase_theme.dart';
import 'package:myyatra/widgets/showcase_widgets.dart';

void main() {
  test('category labels preserve the six canonical catalog keys', () {
    expect(
      ShowcaseCategory.values.map((category) => category.catalogKey),
      unorderedEquals(NepalDistrictDirectory.experienceCategories),
    );
    expect(ShowcaseCategory.fromCatalogKey('Historical')?.label, 'Heritage');
    expect(ShowcaseCategory.fromCatalogKey('Unknown'), isNull);
  });

  testWidgets('showcase styling stays inside its subtree', (tester) async {
    const outside = Key('outside');
    const inside = Key('inside');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Column(
          children: [
            const Text('Shared screen', key: outside),
            const ShowcaseTheme(child: Text('Assigned screen', key: inside)),
          ],
        ),
      ),
    );

    final outsideTheme = Theme.of(tester.element(find.byKey(outside)));
    final insideTheme = Theme.of(tester.element(find.byKey(inside)));
    expect(outsideTheme.colorScheme.primary, AppColors.maroon);
    expect(outsideTheme.scaffoldBackgroundColor, AppColors.cream);
    expect(insideTheme.colorScheme.primary, ShowcaseColors.burgundy);
    expect(insideTheme.scaffoldBackgroundColor, ShowcaseColors.paperCream);
    expect(
      insideTheme.textTheme.titleLarge?.fontFamily,
      'Showcase Playfair Display',
    );
    expect(insideTheme.textTheme.bodyMedium?.fontFamily, 'Showcase Poppins');
  });

  testWidgets('narrow cards, buttons, chips and local image fallback render', (
    tester,
  ) async {
    var selected = false;
    var applied = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ShowcaseTheme(
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 220,
                child: ShowcasePaper(
                  child: ShowcaseCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const ShowcaseThumbnail(imageUrl: 'invalid-image'),
                        const ShowcaseHimalayanArtwork(),
                        StatefulBuilder(
                          builder: (context, setState) => ShowcaseFilterChip(
                            label: 'Heritage',
                            selected: selected,
                            category: ShowcaseCategory.historical,
                            onSelected: (value) =>
                                setState(() => selected = value),
                          ),
                        ),
                        ShowcaseButton(
                          label: 'Apply recommendation filters',
                          icon: Icons.filter_alt_outlined,
                          onPressed: () => applied = true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(2));
    expect(
      (await rootBundle.load(ShowcaseHimalayanArtwork.asset)).lengthInBytes,
      greaterThan(0),
    );
    await tester.tap(find.byType(FilterChip));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).selected, isTrue);
    await tester.tap(find.byType(FilledButton));
    expect(applied, isTrue);
    expect(tester.takeException(), isNull);
  });
}
