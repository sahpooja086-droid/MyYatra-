import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/widgets/myyatra_logo.dart';

void main() {
  testWidgets('brand variants preserve aspect ratio in constrained layouts', (
    tester,
  ) async {
    for (final size in MyYatraLogoSize.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(width: 80, child: MyYatraLogo(size: size)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final image = tester.widget<Image>(find.byType(Image));
      final compact = size == MyYatraLogoSize.compact;
      expect(
        (image.image as AssetImage).assetName,
        compact
            ? 'assets/images/myyatra_symbol.png'
            : 'assets/images/myyatra_logo.png',
      );
      expect(image.fit, BoxFit.contain);
      expect(image.filterQuality, FilterQuality.high);
      expect(
        find.text(MyYatraLogo.tagline),
        size == MyYatraLogoSize.full ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
