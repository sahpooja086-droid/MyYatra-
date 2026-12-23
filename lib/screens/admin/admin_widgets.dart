import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/showcase_widgets.dart';

TextStyle adminHeading(BuildContext context, double size) =>
    ShowcaseTheme.heading(size: size)
        .copyWith(color: Theme.of(context).colorScheme.primary);

AppBar adminAppBar(
  BuildContext context,
  String title, {
  List<Widget>? actions,
}) => AppBar(
  title: Text(title, style: adminHeading(context, 22)),
  centerTitle: true,
  backgroundColor: Theme.of(context).scaffoldBackgroundColor,
  foregroundColor: Theme.of(context).colorScheme.primary,
  actions: actions,
);

const adminCardShape = RoundedRectangleBorder(
  borderRadius: AppShape.card,
  side: BorderSide(color: AppColors.fieldBorder),
);

class AdminPaper extends StatelessWidget {
  const AdminPaper({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ShowcasePaper(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Theme.of(context).scaffoldBackgroundColor,
        Theme.of(context).colorScheme.surface,
      ],
    ),
    child: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: child,
        ),
      ),
    ),
  );
}

class AdminLandscape extends StatelessWidget {
  const AdminLandscape({super.key, this.height = 112});
  final double height;

  @override
  Widget build(BuildContext context) =>
      ShowcaseHimalayanArtwork(height: height);
}

class AdminThumbnail extends StatelessWidget {
  const AdminThumbnail({super.key, this.imageUrl});
  final String? imageUrl;

  @override
  Widget build(BuildContext context) =>
      ShowcaseThumbnail(imageUrl: imageUrl, width: 52, height: 48);
}
