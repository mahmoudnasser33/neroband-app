import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Waveform icon + "NeroBand" wordmark matching the uploaded top header.
class NeroBandLogo extends StatelessWidget {
  const NeroBandLogo({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _bar(10, c.cyan),
              const SizedBox(width: 2.5),
              _bar(18, c.primary),
              const SizedBox(width: 2.5),
              _bar(24, c.cyan),
              const SizedBox(width: 2.5),
              _bar(16, c.primary),
              const SizedBox(width: 2.5),
              _bar(11, c.purple),
            ],
          ),
          const SizedBox(width: 10),
          Text(
            'NeroBand',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(double height, Color color) {
    return Container(
      width: 3.2,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}
