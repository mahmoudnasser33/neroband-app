import 'package:flutter/material.dart';
import '../services/ble_watch_service.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/connection_badge.dart';
import '../widgets/steps_ring_painter.dart';
import '../widgets/wave_chart_painter.dart';

class MetricsScreen extends StatelessWidget {
  final AppController controller;

  const MetricsScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = controller.s;
    final c = context.nero;
    final m = controller.metrics;
    final isDark = context.isDarkMode;

    final String syncFooter;
    switch (controller.connectionState) {
      case WatchConnectionState.connected:
        final t = s.formatTime(m.lastUpdated.hour, m.lastUpdated.minute);
        syncFooter = s.lastSyncLive(t);
      case WatchConnectionState.simulator:
        syncFooter = s.lastSyncSim;
      case WatchConnectionState.connecting:
        syncFooter = s.connectingWatch;
      case WatchConnectionState.disconnected:
        syncFooter = s.lastSyncDisconnected;
    }

    final cardShadow = isDark
        ? null
        : [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.metricsTitle,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              ConnectionBadge(
                state: controller.connectionState,
                strings: s,
                onTap: () => controller.setTab(3),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // High Heart Rate Alert Banner (when triggered)
          if (controller.isHighHeartRate) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.danger.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: c.danger.withValues(alpha: 0.7)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: c.danger, size: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.highHrAlertTitle,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: c.danger,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.highHrAlertBody(m.heartRate),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Steps Hero Card
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            decoration: BoxDecoration(
              color: c.cardBg,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.cardBorder),
              boxShadow: cardShadow,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.directions_walk_rounded, color: c.primary, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      s.steps,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: 178,
                  height: 178,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(178, 178),
                        painter: StepsRingPainter(
                          progress: m.stepsProgress,
                          trackColor: c.ringTrack,
                          startColor: c.primary,
                          endColor: c.cyan,
                          strokeWidth: 13,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.directions_walk_rounded,
                            color: c.textSecondary,
                            size: 24,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.formatNumber(m.steps),
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.stepUnit,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: c.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.dailyGoal(s.formatNumber(m.dailyGoal)),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Heart Rate Card
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              color: c.cardBg,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.cardBorder),
              boxShadow: cardShadow,
            ),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.monitor_heart_outlined, color: c.heart, size: 20),
                        const SizedBox(width: 6),
                        Text(
                          s.heartRate,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${m.heartRate}',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.bpmUnit,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: SizedBox(
                    height: 68,
                    child: CustomPaint(
                      painter: WaveChartPainter(
                        values: m.heartRateHistory,
                        lineColor: c.heart,
                        strokeWidth: 2.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Oxygen + Sleep Side-by-Side Cards
          Row(
            children: [
              Expanded(
                child: _SmallMetricCard(
                  icon: Icons.water_drop_outlined,
                  title: s.oxygen,
                  value: '${m.spo2}%',
                  accentColor: c.cyan,
                  waveValues: m.spo2History,
                  shadow: cardShadow,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _SmallMetricCard(
                  icon: Icons.nightlight_round_outlined,
                  title: s.sleep,
                  value: m.sleepFormatted,
                  accentColor: c.purple,
                  waveValues: m.sleepHistory,
                  shadow: cardShadow,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Dynamic Sync Footer (not hardcoded mockup text!)
          Text(
            syncFooter,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallMetricCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color accentColor;
  final List<double> waveValues;
  final List<BoxShadow>? shadow;

  const _SmallMetricCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.accentColor,
    required this.waveValues,
    this.shadow,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.cardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.cardBorder),
        boxShadow: shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: accentColor, size: 19),
                    const SizedBox(width: 6),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                      height: 1.05,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: CustomPaint(
              painter: WaveChartPainter(
                values: waveValues,
                lineColor: accentColor,
                strokeWidth: 2.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
