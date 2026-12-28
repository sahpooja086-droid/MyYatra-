import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Appearance extends ValueNotifier<ThemeMode> {
  Appearance() : super(ThemeMode.light);

  static final instance = Appearance();
  static const _channel = MethodChannel('myyatra/appearance');

  Future<void> load() async {
    try {
      value = await _channel.invokeMethod<bool>('read') == true
          ? ThemeMode.dark
          : ThemeMode.light;
    } on MissingPluginException {
      value = ThemeMode.light;
    } on PlatformException {
      value = ThemeMode.light;
    }
  }

  Future<void> select(ThemeMode mode) async {
    if (mode == ThemeMode.system || value == mode) return;
    value = mode;
    await _channel.invokeMethod<void>('write', mode == ThemeMode.dark);
  }
}

class AppearancePicker extends StatelessWidget {
  const AppearancePicker({super.key});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ValueListenableBuilder(
            valueListenable: Appearance.instance,
            builder: (context, mode, _) => SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.light, label: Text('Paper')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {mode},
              onSelectionChanged: (selected) async {
                try {
                  await Appearance.instance.select(selected.single);
                } on Exception {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Could not save appearance on this device.',
                        ),
                      ),
                    );
                  }
                }
              },
            ),
          ),
        ],
      ),
    ),
  );
}
