import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum MyYatraLogoSize { full, medium, compact }

class MyYatraLogo extends StatelessWidget {
  const MyYatraLogo({
    super.key,
    this.size = MyYatraLogoSize.full,
    this.decorative = false,
  });

  static const tagline = 'Explore • Track • Discover';
  static const _logo = 'assets/images/myyatra_logo.png';
  static const _symbol = 'assets/images/myyatra_symbol.png';

  final MyYatraLogoSize size;
  final bool decorative;

  @override
  Widget build(BuildContext context) {
    final compact = size == MyYatraLogoSize.compact;
    final width = switch (size) {
      MyYatraLogoSize.full => 136.0,
      MyYatraLogoSize.medium => 92.0,
      MyYatraLogoSize.compact => 36.0,
    };

    return Semantics(
      image: !decorative,
      label: decorative
          ? null
          : size == MyYatraLogoSize.full
          ? 'MyYatra. $tagline'
          : 'MyYatra',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: width,
            child: AspectRatio(
              aspectRatio: compact ? 1 : 72 / 67,
              child: Image.asset(
                compact ? _symbol : _logo,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
          if (size == MyYatraLogoSize.full) ...[
            const SizedBox(height: 6),
            const Text(
              tagline,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.maroon,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
