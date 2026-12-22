import 'package:flutter/material.dart';

class AnimatedNumber extends StatelessWidget {
  final double value;
  final String prefix;
  final TextStyle? style;

  const AnimatedNumber({
    super.key,
    required this.value,
    this.prefix = '₹',
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final sign = v < 0 ? '-' : '';
        return Text(
          '$sign$prefix${v.abs().toStringAsFixed(0)}',
          style: (style ?? const TextStyle()).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
      },
    );
  }
}
