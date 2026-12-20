import 'package:shared_preferences/shared_preferences.dart';
import '../models/reminder_item.dart';

/// Persists all NeroBand preferences and reminders locally on the device.
class StorageService {
  static const _kIsDark = 'nero_is_dark';
  static const _kIsArabic = 'nero_is_arabic';
  static const _kReadAloud = 'nero_read_aloud';
  static const _kReminderAlerts = 'nero_reminder_alerts';
  static const _kWatchVibration = 'nero_watch_vibration';
  static const _kSimulatorMode = 'nero_simulator_mode';
  static const _kGeminiKey = 'nero_gemini_api_key';
  static const _kElevenLabsKey = 'nero_elevenlabs_api_key';
  static const _kVoiceName = 'nero_voice_name';
  static const _kHrThreshold = 'nero_hr_threshold';
  static const _kReminders = 'nero_reminders_json';

  /// Optional keys embedded securely at build time via `--dart-define`.
  static const _builtInApiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const _builtInElevenLabsKey =
      String.fromEnvironment('ELEVENLABS_API_KEY');

  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  bool get isDark => _prefs?.getBool(_kIsDark) ?? true;
  Future<void> setIsDark(bool v) async => _prefs?.setBool(_kIsDark, v);

  bool get isArabic => _prefs?.getBool(_kIsArabic) ?? true;
  Future<void> setIsArabic(bool v) async => _prefs?.setBool(_kIsArabic, v);

  bool get readAloud => _prefs?.getBool(_kReadAloud) ?? true;
  Future<void> setReadAloud(bool v) async => _prefs?.setBool(_kReadAloud, v);

  bool get reminderAlerts => _prefs?.getBool(_kReminderAlerts) ?? true;
  Future<void> setReminderAlerts(bool v) async => _prefs?.setBool(_kReminderAlerts, v);

  bool get watchVibration => _prefs?.getBool(_kWatchVibration) ?? true;
  Future<void> setWatchVibration(bool v) async => _prefs?.setBool(_kWatchVibration, v);

  bool get simulatorMode => _prefs?.getBool(_kSimulatorMode) ?? true;
  Future<void> setSimulatorMode(bool v) async => _prefs?.setBool(_kSimulatorMode, v);

  String get geminiApiKey {
    final saved = _prefs?.getString(_kGeminiKey)?.trim() ?? '';
    return saved.isNotEmpty ? saved : _builtInApiKey;
  }
  bool get hasBuiltInApiKey => _builtInApiKey.isNotEmpty;
  Future<void> setGeminiApiKey(String v) async => _prefs?.setString(_kGeminiKey, v.trim());

  String get elevenLabsApiKey {
    final saved = _prefs?.getString(_kElevenLabsKey)?.trim() ?? '';
    return saved.isNotEmpty ? saved : _builtInElevenLabsKey;
  }
  Future<void> setElevenLabsApiKey(String v) async =>
      _prefs?.setString(_kElevenLabsKey, v.trim());

  String get voiceName => _prefs?.getString(_kVoiceName) ?? 'Puck';
  Future<void> setVoiceName(String v) async => _prefs?.setString(_kVoiceName, v);

  int get hrThreshold => _prefs?.getInt(_kHrThreshold) ?? 120;
  Future<void> setHrThreshold(int v) async => _prefs?.setInt(_kHrThreshold, v);

  List<ReminderItem>? loadReminders() {
    final raw = _prefs?.getString(_kReminders);
    if (raw == null || raw.isEmpty) return null;
    try {
      return ReminderItem.decodeList(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveReminders(List<ReminderItem> items) async {
    await _prefs?.setString(_kReminders, ReminderItem.encodeList(items));
  }
}
