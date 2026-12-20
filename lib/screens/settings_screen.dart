import 'package:flutter/material.dart';
import '../services/ble_watch_service.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/connection_badge.dart';

class SettingsScreen extends StatelessWidget {
  final AppController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = controller.s;
    final c = context.nero;
    final isDark = context.isDarkMode;
    final isConnected =
        controller.connectionState == WatchConnectionState.connected ||
            controller.connectionState == WatchConnectionState.simulator;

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
          // Title
          Text(
            s.settingsTitle,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 18),

          // Top LILYGO T-Watch Device Card
          GestureDetector(
            onTap: () => _openBleSheet(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                color: c.cardBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: c.cardBorder),
                boxShadow: cardShadow,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NeroBand',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ConnectionBadge(
                          state: controller.connectionState,
                          strings: s,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${controller.metrics.batteryLevel}%',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: c.success,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.battery_5_bar_rounded,
                              color: c.success,
                              size: 22,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Real isolated transparent LILYGO T-Watch PNG
                  SizedBox(
                    width: 108,
                    height: 118,
                    child: Image.asset(
                      'assets/images/neroband_watch.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Main Grouped Settings Card
          Container(
            decoration: BoxDecoration(
              color: c.cardBg,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.cardBorder),
              boxShadow: cardShadow,
            ),
            child: Column(
              children: [
                // 1. App Theme (فاتح | داكن)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.appTheme,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      _SegmentedPill(
                        firstLabel: s.light,
                        firstIcon: Icons.wb_sunny_outlined,
                        secondLabel: s.dark,
                        secondIcon: Icons.nightlight_outlined,
                        isSecondSelected: controller.isDark,
                        onSelectFirst: () => controller.setDarkMode(false),
                        onSelectSecond: () => controller.setDarkMode(true),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: c.divider, indent: 16, endIndent: 16),

                // 2. Language (العربية | English)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.language,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      _SegmentedPill(
                        firstLabel: 'العربية',
                        secondLabel: 'English',
                        isSecondSelected: !controller.isArabic,
                        onSelectFirst: () => controller.setArabic(true),
                        onSelectSecond: () => controller.setArabic(false),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: c.divider, indent: 16, endIndent: 16),

                // 3. Read replies aloud
                _SettingsToggleRow(
                  icon: Icons.mic_none_rounded,
                  iconColor: c.primary,
                  label: s.readRepliesAloud,
                  value: controller.readAloud,
                  onChanged: controller.setReadAloud,
                ),
                Divider(height: 1, color: c.divider, indent: 16, endIndent: 16),

                // 4. Reminder alerts
                _SettingsToggleRow(
                  icon: Icons.notifications_none_rounded,
                  iconColor: c.purple,
                  label: s.reminderAlerts,
                  value: controller.reminderAlerts,
                  onChanged: controller.setReminderAlerts,
                ),
                Divider(height: 1, color: c.divider, indent: 16, endIndent: 16),

                // 5. Watch vibration
                _SettingsToggleRow(
                  icon: Icons.vibration_rounded,
                  iconColor: c.cyan,
                  label: s.watchVibration,
                  value: controller.watchVibration,
                  onChanged: controller.setWatchVibration,
                ),
                Divider(height: 1, color: c.divider, indent: 16, endIndent: 16),

                // 6. Disconnect / Connect watch
                _SettingsNavRow(
                  icon: Icons.link_rounded,
                  iconColor: c.success,
                  label: isConnected ? s.disconnectWatch : s.connectWatch,
                  onTap: () => _openBleSheet(context),
                ),
                Divider(height: 1, color: c.divider, indent: 16, endIndent: 16),

                // 7. Privacy & Advanced (Gemini API key + Simulator Mode)
                _SettingsNavRow(
                  icon: Icons.verified_user_outlined,
                  iconColor: c.purple,
                  label: s.privacyShort,
                  onTap: () => _openAdvancedSheet(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          Text(
            s.settingsFooter,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: c.textSecondary),
          ),
        ],
      ),
    );
  }

  void _openBleSheet(BuildContext context) {
    final s = controller.s;
    final c = context.nero;
    controller.startBleScan();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return AnimatedBuilder(
          animation: controller,
          builder: (ctx, _) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.cardBorder,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.scanForWatch,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                      TextButton(
                        onPressed: controller.isScanning
                            ? null
                            : controller.startBleScan,
                        child: Text(s.rescan),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (controller.ble.isConnected) ...[
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              await controller.testWatchVibration();
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(s.vibrationSent)),
                                );
                              }
                            },
                            child: Text(s.testVibration),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: c.danger,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () async {
                              await controller.disconnectWatch();
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            child: Text(s.disconnectWatch),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (controller.isScanning)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: c.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(s.scanning, style: TextStyle(color: c.textSecondary)),
                        ],
                      ),
                    ),
                  if (controller.scanResults.isEmpty && !controller.isScanning)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(
                        s.noDevicesFound,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.textSecondary, fontSize: 13.5),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: controller.scanResults.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final r = controller.scanResults[i];
                          final name = r.device.platformName.isNotEmpty
                              ? r.device.platformName
                              : r.advertisementData.advName;
                          return ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: c.cardBorder),
                            ),
                            tileColor: c.surfaceAlt,
                            leading: Icon(Icons.watch_rounded, color: c.primary),
                            title: Text(name, style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                            subtitle: Text(r.device.remoteId.str, style: TextStyle(color: c.textSecondary, fontSize: 11.5)),
                            trailing: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: c.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                              ),
                              onPressed: () async {
                                await controller.connectToDevice(r.device);
                                if (ctx.mounted) Navigator.pop(ctx);
                              },
                              child: Text(s.connect),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openAdvancedSheet(BuildContext context) {
    final s = controller.s;
    final c = context.nero;
    final keyCtrl = TextEditingController(text: controller.geminiApiKey);
    final elKeyCtrl = TextEditingController(text: controller.elevenLabsApiKey);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return AnimatedBuilder(
          animation: controller,
          builder: (ctx, _) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 26,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.cardBorder,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    s.advancedTitle,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.privacyNote,
                    style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: keyCtrl,
                    obscureText: true,
                    style: TextStyle(color: c.textPrimary, fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: s.geminiKeyLabel,
                      hintText: s.geminiKeyHint,
                      filled: true,
                      fillColor: c.surfaceAlt,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: elKeyCtrl,
                    obscureText: true,
                    style: TextStyle(color: c.textPrimary, fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: s.elevenLabsKeyLabel,
                      hintText: s.elevenLabsKeyHint,
                      filled: true,
                      fillColor: c.surfaceAlt,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.voiceStyleLabel,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _SegmentedPill(
                        firstLabel: s.voiceMale,
                        secondLabel: s.voiceFemale,
                        isSecondSelected: controller.voiceName == 'Kore',
                        onSelectFirst: () => controller.setVoiceName('Puck'),
                        onSelectSecond: () => controller.setVoiceName('Kore'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.primary,
                      side: BorderSide(color: c.primary.withValues(alpha: 0.65)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: Icon(
                      controller.isTestingVoice
                          ? Icons.graphic_eq_rounded
                          : Icons.volume_up_rounded,
                      size: 18,
                    ),
                    label: Text(
                      controller.isTestingVoice
                          ? s.testingVoiceBtn
                          : s.testVoiceBtn,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onPressed: controller.isTestingVoice
                        ? null
                        : () async {
                            await controller.setGeminiApiKey(keyCtrl.text);
                            await controller
                                .setElevenLabsApiKey(elKeyCtrl.text);
                            await controller.testEgyptianVoice();
                          },
                  ),
                  if (controller.lastVoiceEngine.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: (controller.lastVoiceUsedNeural
                                ? c.success
                                : c.danger)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: (controller.lastVoiceUsedNeural
                                  ? c.success
                                  : c.danger)
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            controller.lastVoiceUsedNeural
                                ? '${s.voiceStatusNeural}: ${controller.lastVoiceEngine}'
                                : s.voiceStatusOffline,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: controller.lastVoiceUsedNeural
                                  ? c.success
                                  : c.danger,
                            ),
                          ),
                          if (!controller.lastVoiceUsedNeural &&
                              controller.lastVoiceDiagnostic.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                controller.lastVoiceDiagnostic,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.simulatorModeLabel, style: TextStyle(color: c.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(s.simulatorModeSub, style: TextStyle(color: c.textSecondary, fontSize: 12)),
                    value: controller.simulatorMode,
                    activeTrackColor: c.primary,
                    onChanged: controller.setSimulatorMode,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.hrThresholdLabel, style: TextStyle(color: c.textSecondary, fontSize: 13)),
                      Text('${controller.hrThreshold} BPM', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  Slider(
                    value: controller.hrThreshold.toDouble(),
                    min: 100,
                    max: 160,
                    divisions: 12,
                    activeColor: c.primary,
                    onChanged: (v) => controller.setHrThreshold(v.round()),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.danger,
                            side: BorderSide(color: c.danger.withValues(alpha: 0.6)),
                          ),
                          onPressed: () {
                            controller.simulateHighHeartRate(true);
                            Navigator.pop(ctx);
                            controller.setTab(1);
                          },
                          child: Text(s.simulateHighHr, style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.success,
                            side: BorderSide(color: c.success.withValues(alpha: 0.6)),
                          ),
                          onPressed: () {
                            controller.simulateHighHeartRate(false);
                            Navigator.pop(ctx);
                          },
                          child: Text(s.resetNormalHr, style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () async {
                      await controller.setGeminiApiKey(keyCtrl.text);
                      await controller.setElevenLabsApiKey(elKeyCtrl.text);
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(s.savedSuccess)),
                        );
                      }
                    },
                    child: Text(s.save, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SegmentedPill extends StatelessWidget {
  final String firstLabel;
  final IconData? firstIcon;
  final String secondLabel;
  final IconData? secondIcon;
  final bool isSecondSelected;
  final VoidCallback onSelectFirst;
  final VoidCallback onSelectSecond;

  const _SegmentedPill({
    required this.firstLabel,
    this.firstIcon,
    required this.secondLabel,
    this.secondIcon,
    required this.isSecondSelected,
    required this.onSelectFirst,
    required this.onSelectSecond,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    final isDark = context.isDarkMode;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _opt(
            label: firstLabel,
            icon: firstIcon,
            selected: !isSecondSelected,
            c: c,
            isDark: isDark,
            onTap: onSelectFirst,
          ),
          _opt(
            label: secondLabel,
            icon: secondIcon,
            selected: isSecondSelected,
            c: c,
            isDark: isDark,
            onTap: onSelectSecond,
          ),
        ],
      ),
    );
  }

  Widget _opt({
    required String label,
    IconData? icon,
    required bool selected,
    required NeroColors c,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final activeBg = isDark ? c.primary.withValues(alpha: 0.32) : Colors.white;
    final activeFg = isDark ? Colors.white : c.primary;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: selected && isDark
              ? Border.all(color: c.primary.withValues(alpha: 0.5))
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: selected ? activeFg : c.textSecondary),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? activeFg : c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsToggleRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsToggleRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ),
          Switch.adaptive(
            value: value,
            thumbColor: WidgetStateProperty.all(Colors.white),
            activeTrackColor: c.primary,
            inactiveTrackColor: c.toggleTrackOff,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  const _SettingsNavRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: c.textSecondary, size: 22),
          ],
        ),
      ),
    );
  }
}
