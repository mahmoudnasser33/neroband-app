import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../services/ble_watch_service.dart';
import '../theme/app_theme.dart';

class ConnectionBadge extends StatelessWidget {
  final WatchConnectionState state;
  final AppStrings strings;
  final VoidCallback? onTap;

  const ConnectionBadge({
    super.key,
    required this.state,
    required this.strings,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    final Color dotColor;
    final String label;

    switch (state) {
      case WatchConnectionState.connected:
        dotColor = c.success;
        label = strings.connectedToWatch;
      case WatchConnectionState.simulator:
        dotColor = c.success;
        label = strings.connectedToWatch;
      case WatchConnectionState.connecting:
        dotColor = c.warning;
        label = strings.connectingWatch;
      case WatchConnectionState.disconnected:
        dotColor = c.danger;
        label = strings.disconnectedWatch;
    }

    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7.5,
          height: 7.5,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: dotColor.withValues(alpha: 0.55),
                blurRadius: 6,
                spreadRadius: 1,
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color: c.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );

    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }
}
