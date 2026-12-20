import 'package:flutter/material.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'metrics_screen.dart';
import 'nero_screen.dart';
import 'schedule_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatelessWidget {
  final AppController controller;

  const HomeShell({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = controller.s;
    final c = context.nero;
    final idx = controller.currentTab;

    final screens = [
      NeroScreen(controller: controller),
      MetricsScreen(controller: controller),
      ScheduleScreen(controller: controller),
      SettingsScreen(controller: controller),
    ];

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      backgroundColor: c.scaffoldBg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: IndexedStack(index: idx, children: screens),
      ),
      bottomNavigationBar: keyboardOpen
          ? null
          : Container(
        decoration: BoxDecoration(
          color: c.navBg,
          border: Border(top: BorderSide(color: c.navBorder, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _NavItem(
                  icon: Icons.graphic_eq_rounded,
                  label: s.navNero,
                  active: idx == 0,
                  onTap: () => controller.setTab(0),
                ),
                _NavItem(
                  icon: Icons.monitor_heart_outlined,
                  label: s.navMetrics,
                  active: idx == 1,
                  onTap: () => controller.setTab(1),
                ),
                _NavItem(
                  icon: Icons.calendar_today_outlined,
                  label: s.navSchedule,
                  active: idx == 2,
                  onTap: () => controller.setTab(2),
                ),
                _NavItem(
                  icon: Icons.settings_outlined,
                  label: s.navSettings,
                  active: idx == 3,
                  onTap: () => controller.setTab(3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    final color = active ? c.primary : c.textSecondary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
