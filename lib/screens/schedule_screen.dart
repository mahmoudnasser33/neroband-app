import 'package:flutter/material.dart';
import '../models/reminder_item.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';

class ScheduleScreen extends StatelessWidget {
  final AppController controller;

  const ScheduleScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = controller.s;
    final c = context.nero;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selected = controller.selectedDate;
    final isDark = context.isDarkMode;

    // 7-day horizontal strip starting from today
    final days = List.generate(7, (i) => today.add(Duration(days: i)));

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: المواعيد + Blue '+' button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.scheduleTitle,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              GestureDetector(
                onTap: () => _openReminderSheet(context),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: c.primary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: c.primary.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 24),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Real Date + "اليوم" button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.formatDate(selected),
                style: TextStyle(
                  fontSize: 13.5,
                  color: c.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              GestureDetector(
                onTap: () => controller.setSelectedDate(today),
                child: Text(
                  s.today,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: c.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 7-Day Horizontal Strip
          SizedBox(
            height: 70,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: days.map((d) {
                final isSelected = d.year == selected.year &&
                    d.month == selected.month &&
                    d.day == selected.day;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => controller.setSelectedDate(d),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      decoration: BoxDecoration(
                        color: isSelected ? c.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            s.weekdayShort(d.weekday),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isSelected ? Colors.white.withValues(alpha: 0.9) : c.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${d.day}',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: isSelected ? Colors.white : c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),

          // Reminder Cards List
          Expanded(
            child: controller.reminders.isEmpty
                ? Center(
                    child: Text(
                      s.noReminders,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.textSecondary, fontSize: 14),
                    ),
                  )
                : ListView.separated(
                    itemCount: controller.reminders.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final item = controller.reminders[i];
                      final style = _categoryStyle(item.category, c);
                      final sub =
                          '${s.formatTime(item.hour, item.minute)} • ${item.repeatDaily ? s.everyDay : s.once}';
                      return Material(
                        color: c.cardBg,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          onTap: () => _openReminderSheet(context, existing: item),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: c.cardBorder),
                              boxShadow: isDark
                                  ? null
                                  : [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.03),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: style.$2.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: Icon(style.$1, color: style.$2, size: 22),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                          color: item.enabled
                                              ? c.textPrimary
                                              : c.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        sub,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: c.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch.adaptive(
                                  value: item.enabled,
                                  thumbColor: WidgetStateProperty.all(Colors.white),
                                  activeTrackColor: c.primary,
                                  inactiveTrackColor: c.toggleTrackOff,
                                  onChanged: (v) =>
                                      controller.toggleReminder(item.id, v),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),

          const SizedBox(height: 8),
          Text(
            s.tapToEditOrDelete,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: c.textSecondary),
          ),
        ],
      ),
    );
  }

  (IconData, Color) _categoryStyle(ReminderCategory cat, NeroColors c) {
    switch (cat) {
      case ReminderCategory.alarm:
        return (Icons.alarm_rounded, c.primary);
      case ReminderCategory.work:
        return (Icons.event_note_rounded, c.purple);
      case ReminderCategory.water:
        return (Icons.water_drop_outlined, c.cyan);
      case ReminderCategory.walk:
        return (Icons.directions_walk_rounded, c.success);
      case ReminderCategory.medicine:
        return (Icons.medication_outlined, c.heart);
    }
  }

  void _openReminderSheet(BuildContext context, {ReminderItem? existing}) {
    final s = controller.s;
    final c = context.nero;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    var time = TimeOfDay(
      hour: existing?.hour ?? 9,
      minute: existing?.minute ?? 0,
    );
    var repeatDaily = existing?.repeatDaily ?? true;
    var category = existing?.category ?? ReminderCategory.alarm;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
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
                    existing == null ? s.addReminder : s.editReminder,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    style: TextStyle(color: c.textPrimary),
                    decoration: InputDecoration(
                      labelText: s.reminderTitleLabel,
                      hintText: s.reminderTitleHint,
                      filled: true,
                      fillColor: c.surfaceAlt,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: c.cardBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: c.cardBorder),
                    ),
                    tileColor: c.surfaceAlt,
                    title: Text(s.timeLabel, style: TextStyle(color: c.textPrimary, fontSize: 14)),
                    trailing: Text(
                      s.formatTime(time.hour, time.minute),
                      style: TextStyle(
                        color: c.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: time,
                      );
                      if (picked != null) setState(() => time = picked);
                    },
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile.adaptive(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: Text(s.repeatDailyLabel, style: TextStyle(color: c.textPrimary, fontSize: 14)),
                    value: repeatDaily,
                    activeTrackColor: c.primary,
                    onChanged: (v) => setState(() => repeatDaily = v),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ReminderCategory.values.map((cat) {
                      final style = _categoryStyle(cat, c);
                      final selected = cat == category;
                      final label = switch (cat) {
                        ReminderCategory.alarm => s.catAlarm,
                        ReminderCategory.work => s.catWork,
                        ReminderCategory.water => s.catWater,
                        ReminderCategory.walk => s.catWalk,
                        ReminderCategory.medicine => s.catMed,
                      };
                      return ChoiceChip(
                        selected: selected,
                        label: Text(label),
                        avatar: Icon(style.$1, size: 16, color: selected ? Colors.white : style.$2),
                        selectedColor: c.primary,
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : c.textPrimary,
                          fontSize: 12.5,
                        ),
                        onSelected: (_) => setState(() => category = cat),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (existing != null) ...[
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: c.danger,
                              side: BorderSide(color: c.danger),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () {
                              controller.deleteReminder(existing.id);
                              Navigator.pop(ctx);
                            },
                            child: Text(s.delete, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: c.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () {
                            final title = titleCtrl.text.trim();
                            if (title.isEmpty) return;
                            if (existing == null) {
                              controller.addReminder(ReminderItem(
                                id: DateTime.now().millisecondsSinceEpoch % 100000,
                                title: title,
                                hour: time.hour,
                                minute: time.minute,
                                repeatDaily: repeatDaily,
                                category: category,
                                enabled: true,
                              ));
                            } else {
                              controller.updateReminder(existing.copyWith(
                                title: title,
                                hour: time.hour,
                                minute: time.minute,
                                repeatDaily: repeatDaily,
                                category: category,
                              ));
                            }
                            Navigator.pop(ctx);
                          },
                          child: Text(s.save, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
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
