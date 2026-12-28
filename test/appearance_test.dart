import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/theme/app_theme.dart';
import 'package:myyatra/theme/appearance.dart';
import 'package:myyatra/screens/settings/settings_screen.dart';

void main() {
  testWidgets(
    'Settings switches immediately and restores either choice on startup',
    (tester) async {
      const channel = MethodChannel('myyatra/appearance');
      final messenger = tester.binding.defaultBinaryMessenger;
      bool? stored;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'read') return stored;
        expect(call.method, 'write');
        stored = call.arguments as bool;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        Appearance.instance.value = ThemeMode.light;
      });
      await Appearance.instance.load();
      await tester.pumpWidget(
        ValueListenableBuilder(
          valueListenable: Appearance.instance,
          builder: (_, mode, child) => MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            home: const SettingsScreen(),
          ),
        ),
      );
      ThemeData theme() =>
          Theme.of(tester.element(find.byType(AppearancePicker)));
      expect(theme().scaffoldBackgroundColor, const Color(0xFFFCF7E8));
      expect(find.byType(SegmentedButton<ThemeMode>), findsOneWidget);
      for (final dark in [true, false]) {
        await tester.tap(find.text(dark ? 'Dark' : 'Paper'));
        await tester.pumpAndSettle();
        expect(
          theme().colorScheme.surface,
          dark ? const Color(0xFF25252D) : const Color(0xFFEFE5CF),
        );
        expect(
          theme().colorScheme.primary,
          dark ? const Color(0xFFC77C91) : const Color(0xFF86263B),
        );
        expect(stored, dark);
        final restarted = Appearance();
        await restarted.load();
        expect(restarted.value, dark ? ThemeMode.dark : ThemeMode.light);
        restarted.dispose();
      }
    },
  );
}
