import 'dart:convert';

enum ReminderCategory { alarm, work, water, walk, medicine }

class ReminderItem {
  final int id;
  final String title;
  final int hour;
  final int minute;
  final bool repeatDaily;
  final ReminderCategory category;
  final bool enabled;

  const ReminderItem({
    required this.id,
    required this.title,
    required this.hour,
    required this.minute,
    required this.repeatDaily,
    required this.category,
    required this.enabled,
  });

  ReminderItem copyWith({
    int? id,
    String? title,
    int? hour,
    int? minute,
    bool? repeatDaily,
    ReminderCategory? category,
    bool? enabled,
  }) {
    return ReminderItem(
      id: id ?? this.id,
      title: title ?? this.title,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      repeatDaily: repeatDaily ?? this.repeatDaily,
      category: category ?? this.category,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'hour': hour,
        'minute': minute,
        'repeatDaily': repeatDaily,
        'category': category.name,
        'enabled': enabled,
      };

  factory ReminderItem.fromMap(Map<String, dynamic> map) {
    return ReminderItem(
      id: (map['id'] as num).toInt(),
      title: map['title'] as String? ?? '',
      hour: (map['hour'] as num?)?.toInt() ?? 8,
      minute: (map['minute'] as num?)?.toInt() ?? 0,
      repeatDaily: map['repeatDaily'] as bool? ?? true,
      category: ReminderCategory.values.firstWhere(
        (c) => c.name == map['category'],
        orElse: () => ReminderCategory.alarm,
      ),
      enabled: map['enabled'] as bool? ?? true,
    );
  }

  static String encodeList(List<ReminderItem> items) =>
      jsonEncode(items.map((e) => e.toMap()).toList());

  static List<ReminderItem> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => ReminderItem.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  static List<ReminderItem> defaults({required bool isArabic}) => [
        ReminderItem(
          id: 1001,
          title: isArabic ? 'الاستيقاظ' : 'Wake Up',
          hour: 7,
          minute: 0,
          repeatDaily: true,
          category: ReminderCategory.alarm,
          enabled: true,
        ),
        ReminderItem(
          id: 1002,
          title: isArabic ? 'اجتماع الفريق' : 'Team Meeting',
          hour: 10,
          minute: 30,
          repeatDaily: false,
          category: ReminderCategory.work,
          enabled: true,
        ),
        ReminderItem(
          id: 1003,
          title: isArabic ? 'شرب المياه' : 'Drink Water',
          hour: 14,
          minute: 0,
          repeatDaily: true,
          category: ReminderCategory.water,
          enabled: true,
        ),
        ReminderItem(
          id: 1004,
          title: isArabic ? 'المشي' : 'Evening Walk',
          hour: 18,
          minute: 0,
          repeatDaily: true,
          category: ReminderCategory.walk,
          enabled: true,
        ),
      ];
}
