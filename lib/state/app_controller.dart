import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../l10n/app_strings.dart';
import '../models/chat_message.dart';
import '../models/health_metrics.dart';
import '../models/reminder_item.dart';
import '../services/ai_service.dart';
import '../services/ble_watch_service.dart';
import '../services/device_action_service.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../services/voice_service.dart';

enum NeroVoiceState { idle, listening, thinking, speaking }

/// Central application state connecting all 4 screens, BLE, AI, voice, and storage.
class AppController extends ChangeNotifier {
  final StorageService storage;
  final NotificationService notifications;
  final BleWatchService ble;
  final AiService ai;
  final VoiceService voice;
  final DeviceActionService deviceActions;

  final SpeechToText _stt = SpeechToText();
  final Random _rng = Random();

  bool _isDark = true;
  bool _isArabic = true;
  bool _readAloud = true;
  bool _reminderAlerts = true;
  bool _watchVibration = true;
  bool _simulatorMode = true;
  String _geminiApiKey = '';
  String _voiceName = 'Puck';
  int _hrThreshold = 120;

  int _currentTab = 0;
  DateTime _selectedDate = DateTime.now();
  HealthMetrics _metrics = HealthMetrics.initial();
  List<ReminderItem> _reminders = [];
  final List<ChatMessage> _messages = [];
  List<ScanResult> _scanResults = [];
  bool _isScanning = false;
  WatchConnectionState _connectionState = WatchConnectionState.simulator;
  NeroVoiceState _voiceState = NeroVoiceState.idle;
  String _liveTranscript = '';
  final ValueNotifier<double> soundLevelNotifier = ValueNotifier<double>(0.0);
  bool _highHrSimulated = false;

  Timer? _simTimer;
  Timer? _minuteTimer;
  Timer? _voiceFinishTimer;
  String _lastFiredMinuteKey = '';
  bool _sttInitialized = false;
  bool _submittedCurrentSpeech = false;

  AppController({
    required this.storage,
    required this.notifications,
    required this.ble,
    required this.ai,
    required this.voice,
    required this.deviceActions,
  });

  // Getters
  bool get isDark => _isDark;
  bool get isArabic => _isArabic;
  bool get readAloud => _readAloud;
  bool get reminderAlerts => _reminderAlerts;
  bool get watchVibration => _watchVibration;
  bool get simulatorMode => _simulatorMode;
  String get geminiApiKey => _geminiApiKey;
  bool get hasBuiltInApiKey => storage.hasBuiltInApiKey;
  String get voiceName => _voiceName;
  int get hrThreshold => _hrThreshold;
  int get currentTab => _currentTab;
  DateTime get selectedDate => _selectedDate;
  HealthMetrics get metrics => _metrics;
  List<ReminderItem> get reminders => List.unmodifiable(_reminders);
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  List<ScanResult> get scanResults => List.unmodifiable(_scanResults);
  bool get isScanning => _isScanning;
  WatchConnectionState get connectionState => _connectionState;
  NeroVoiceState get voiceState => _voiceState;
  String get liveTranscript => _liveTranscript;
  double get soundLevel => soundLevelNotifier.value;
  bool get isHighHeartRate => _metrics.heartRate >= _hrThreshold;
  AppStrings get s => AppStrings(_isArabic);

  Future<void> init() async {
    await storage.init();
    _isDark = storage.isDark;
    _isArabic = storage.isArabic;
    _readAloud = storage.readAloud;
    _reminderAlerts = storage.reminderAlerts;
    _watchVibration = storage.watchVibration;
    _simulatorMode = storage.simulatorMode;
    _geminiApiKey = storage.geminiApiKey;
    _voiceName = storage.voiceName;
    _hrThreshold = storage.hrThreshold;
    _reminders =
        storage.loadReminders() ?? ReminderItem.defaults(isArabic: _isArabic);
    _connectionState = _simulatorMode
        ? WatchConnectionState.simulator
        : WatchConnectionState.disconnected;

    await notifications.init();
    await _configureTts();
    _bindBleStreams();
    _startSimulatorIfNeeded();
    _startMinuteChecker();
    // Pre-warm STT engine and Gemini model discovery in background for instant first response.
    unawaited(_preWarmVoiceAndAi());
    notifyListeners();
  }

  Future<void> _preWarmVoiceAndAi() async {
    if (_geminiApiKey.isNotEmpty) {
      unawaited(ai.warmUp(_geminiApiKey));
      unawaited(voice.warmUp(_geminiApiKey));
    }
    try {
      if (await Permission.microphone.isGranted && !_sttInitialized) {
        _sttInitialized = await _initStt();
      }
    } catch (_) {}
  }

  Future<bool> _initStt() {
    return _stt.initialize(
      onStatus: (status) {
        // Wait briefly on 'done' so trailing finalResult words arrive first.
        if (status == 'done' && _voiceState == NeroVoiceState.listening) {
          _scheduleVoiceSubmit(delayMs: 260);
        }
      },
      onError: (_) {
        if (_voiceState == NeroVoiceState.listening) {
          _scheduleVoiceSubmit(delayMs: 250);
        }
      },
    );
  }

  void _scheduleVoiceSubmit({int delayMs = 350}) {
    _voiceFinishTimer?.cancel();
    _voiceFinishTimer = Timer(Duration(milliseconds: delayMs), () {
      if (_submittedCurrentSpeech || _voiceState != NeroVoiceState.listening) {
        return;
      }
      _submittedCurrentSpeech = true;
      final spoken = _liveTranscript.trim();
      _liveTranscript = '';
      soundLevelNotifier.value = 0.0;
      _voiceState = NeroVoiceState.idle;
      notifyListeners();
      if (spoken.isNotEmpty) {
        sendPrompt(spoken);
      }
    });
  }

  void _bindBleStreams() {
    ble.scanResults.listen((results) {
      _scanResults = results;
      notifyListeners();
    });
    ble.stateStream.listen((state) {
      if (state == WatchConnectionState.disconnected && _simulatorMode) {
        _connectionState = WatchConnectionState.simulator;
      } else {
        _connectionState = state;
      }
      notifyListeners();
    });
    ble.telemetryStream.listen((t) {
      final newHr = t.heartRate ?? _metrics.heartRate;
      final newHistory = List<double>.from(_metrics.heartRateHistory);
      if (t.heartRate != null) {
        newHistory.add(t.heartRate!.toDouble());
        if (newHistory.length > 14) newHistory.removeAt(0);
      }
      _metrics = _metrics.copyWith(
        heartRate: newHr,
        spo2: t.spo2 ?? _metrics.spo2,
        steps: t.steps ?? _metrics.steps,
        sleepMinutes: t.sleepMinutes ?? _metrics.sleepMinutes,
        batteryLevel: t.battery ?? _metrics.batteryLevel,
        heartRateHistory: newHistory,
        lastUpdated: DateTime.now(),
      );
      _checkHighHrAlert(newHr);
      notifyListeners();
    });
  }

  void _startSimulatorIfNeeded() {
    _simTimer?.cancel();
    if (!_simulatorMode || ble.isConnected) return;
    _simTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_simulatorMode || ble.isConnected) return;
      final baseHr = _highHrSimulated ? 132 : 76;
      final nextHr = (baseHr + _rng.nextInt(5) - 2).clamp(55, 165);
      final nextSteps = _metrics.steps + (_rng.nextBool() ? _rng.nextInt(3) : 0);
      final history = List<double>.from(_metrics.heartRateHistory)
        ..add(nextHr.toDouble());
      if (history.length > 14) history.removeAt(0);

      _metrics = _metrics.copyWith(
        heartRate: nextHr,
        steps: nextSteps,
        heartRateHistory: history,
        lastUpdated: DateTime.now(),
      );
      notifyListeners();
    });
  }

  void _startMinuteChecker() {
    _minuteTimer?.cancel();
    _minuteTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!_reminderAlerts) return;
      final now = DateTime.now();
      final key = '${now.year}-${now.month}-${now.day}-${now.hour}:${now.minute}';
      if (key == _lastFiredMinuteKey) return;
      for (final r in _reminders) {
        if (r.enabled && r.hour == now.hour && r.minute == now.minute) {
          _lastFiredMinuteKey = key;
          notifications.showInstant(
            id: r.id,
            title: 'NeroBand • ${r.title}',
            body: _isArabic ? 'حان موعد: ${r.title}' : 'Time for: ${r.title}',
          );
          if (_watchVibration) {
            ble.sendVibrateCommand(pattern: 'ALARM');
          }
          if (!r.repeatDaily) {
            toggleReminder(r.id, false);
          }
        }
      }
    });
  }

  void _checkHighHrAlert(int hr) {
    if (hr >= _hrThreshold) {
      notifications.showInstant(
        id: 9999,
        title: s.highHrAlertTitle,
        body: s.highHrAlertBody(hr),
        isHealthAlert: true,
      );
      if (_watchVibration) {
        ble.sendVibrateCommand(pattern: 'ALERT');
      }
    }
  }

  // Navigation & Settings
  void setTab(int index) {
    _currentTab = index;
    notifyListeners();
  }

  void setSelectedDate(DateTime date) {
    _selectedDate = date;
    notifyListeners();
  }

  Future<void> setDarkMode(bool value) async {
    _isDark = value;
    await storage.setIsDark(value);
    notifyListeners();
  }

  Future<void> setArabic(bool value) async {
    if (_isArabic == value) return;
    _isArabic = value;
    await storage.setIsArabic(value);
    await _configureTts();
    await notifications.syncReminders(
      _reminders,
      enabled: _reminderAlerts,
      isArabic: _isArabic,
    );
    notifyListeners();
  }

  Future<void> setReadAloud(bool value) async {
    _readAloud = value;
    await storage.setReadAloud(value);
    if (!value) await voice.stop();
    notifyListeners();
  }

  Future<void> setReminderAlerts(bool value) async {
    _reminderAlerts = value;
    await storage.setReminderAlerts(value);
    if (value) {
      await Permission.notification.request();
    }
    await notifications.syncReminders(
      _reminders,
      enabled: _reminderAlerts,
      isArabic: _isArabic,
    );
    notifyListeners();
  }

  Future<void> setWatchVibration(bool value) async {
    _watchVibration = value;
    await storage.setWatchVibration(value);
    notifyListeners();
  }

  Future<void> setSimulatorMode(bool value) async {
    _simulatorMode = value;
    await storage.setSimulatorMode(value);
    if (value && !ble.isConnected) {
      _connectionState = WatchConnectionState.simulator;
      _startSimulatorIfNeeded();
    } else if (!value && !ble.isConnected) {
      _simTimer?.cancel();
      _connectionState = WatchConnectionState.disconnected;
    }
    notifyListeners();
  }

  Future<void> setGeminiApiKey(String key) async {
    _geminiApiKey = key.trim();
    await storage.setGeminiApiKey(_geminiApiKey);
    if (_geminiApiKey.isNotEmpty) {
      unawaited(ai.warmUp(_geminiApiKey));
      unawaited(voice.warmUp(_geminiApiKey));
    }
    notifyListeners();
  }

  Future<void> setVoiceName(String name) async {
    _voiceName = name;
    await storage.setVoiceName(name);
    notifyListeners();
  }

  Future<void> setHrThreshold(int val) async {
    _hrThreshold = val;
    await storage.setHrThreshold(val);
    notifyListeners();
  }

  void simulateHighHeartRate(bool high) {
    _highHrSimulated = high;
    final hr = high ? (_hrThreshold + 12) : 76;
    final history = high
        ? <double>[72, 78, 86, 98, 112, 124, hr.toDouble() - 3, hr.toDouble()]
        : <double>[66, 74, 70, 79, 75, 73, 84, 77, 74, 76];
    _metrics = _metrics.copyWith(
      heartRate: hr,
      heartRateHistory: history,
      lastUpdated: DateTime.now(),
    );
    if (high) _checkHighHrAlert(hr);
    notifyListeners();
  }

  // Reminders CRUD
  Future<void> addReminder(ReminderItem item) async {
    _reminders = [..._reminders, item];
    _sortReminders();
    await _persistReminders();
  }

  Future<void> updateReminder(ReminderItem updated) async {
    _reminders =
        _reminders.map((r) => r.id == updated.id ? updated : r).toList();
    _sortReminders();
    await _persistReminders();
  }

  Future<void> toggleReminder(int id, bool enabled) async {
    _reminders = _reminders
        .map((r) => r.id == id ? r.copyWith(enabled: enabled) : r)
        .toList();
    await _persistReminders();
  }

  Future<void> deleteReminder(int id) async {
    _reminders = _reminders.where((r) => r.id != id).toList();
    await _persistReminders();
  }

  void _sortReminders() {
    _reminders.sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
  }

  Future<void> _persistReminders() async {
    await storage.saveReminders(_reminders);
    await notifications.syncReminders(
      _reminders,
      enabled: _reminderAlerts,
      isArabic: _isArabic,
    );
    notifyListeners();
  }

  // BLE Actions
  Future<void> startBleScan() async {
    await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    _isScanning = true;
    notifyListeners();
    await ble.startScan();
    Future.delayed(const Duration(seconds: 8), () {
      _isScanning = false;
      notifyListeners();
    });
  }

  Future<bool> connectToDevice(BluetoothDevice device) async {
    _simTimer?.cancel();
    final ok = await ble.connect(device);
    if (!ok && _simulatorMode) {
      _connectionState = WatchConnectionState.simulator;
      _startSimulatorIfNeeded();
    }
    notifyListeners();
    return ok;
  }

  Future<void> disconnectWatch() async {
    await ble.disconnect();
    _connectionState = _simulatorMode
        ? WatchConnectionState.simulator
        : WatchConnectionState.disconnected;
    if (_simulatorMode) _startSimulatorIfNeeded();
    notifyListeners();
  }

  Future<bool> testWatchVibration() => ble.sendVibrateCommand(pattern: 'TEST');

  // Voice & AI Assistant
  Future<void> _configureTts() async {
    voice.setHandlers(
      onAudioStarted: () {
        if (_voiceState == NeroVoiceState.thinking) {
          _voiceState = NeroVoiceState.speaking;
          notifyListeners();
        }
      },
      onComplete: () {
        if (_voiceState == NeroVoiceState.speaking) {
          _voiceState = NeroVoiceState.idle;
          notifyListeners();
        }
      },
    );
    await voice.configureOffline(isArabic: _isArabic);
  }

  Future<String?> toggleVoiceListening() async {
    if (_voiceState == NeroVoiceState.listening) {
      _voiceFinishTimer?.cancel();
      _submittedCurrentSpeech = true;
      await _stt.stop();
      _voiceState = NeroVoiceState.idle;
      soundLevelNotifier.value = 0.0;
      final spoken = _liveTranscript.trim();
      _liveTranscript = '';
      notifyListeners();
      if (spoken.isNotEmpty) {
        await sendPrompt(spoken);
      }
      return null;
    }

    if (_voiceState == NeroVoiceState.speaking) {
      await voice.stop();
      _voiceState = NeroVoiceState.idle;
      notifyListeners();
      return null;
    }

    final micStatus = await Permission.microphone.request();
    if (!micStatus.isGranted) {
      return s.micPermissionDenied;
    }

    try {
      if (!_sttInitialized) {
        _sttInitialized = await _initStt();
      }
    } catch (_) {
      _sttInitialized = false;
    }

    if (!_sttInitialized) {
      return s.speechUnavailable;
    }

    _voiceFinishTimer?.cancel();
    _submittedCurrentSpeech = false;
    _liveTranscript = '';
    soundLevelNotifier.value = 0.0;
    _voiceState = NeroVoiceState.listening;
    notifyListeners();

    await _stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: _isArabic ? 'ar_EG' : 'en_US',
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(milliseconds: 1900),
        partialResults: true,
        cancelOnError: false,
        listenMode: ListenMode.dictation,
      ),
      onSoundLevelChange: (level) {
        soundLevelNotifier.value = ((level + 2.0) / 12.0).clamp(0.0, 1.0);
      },
      onResult: (result) {
        if (result.recognizedWords.isNotEmpty &&
            result.recognizedWords != _liveTranscript) {
          _liveTranscript = result.recognizedWords;
          notifyListeners();
        }
        if (result.finalResult && _liveTranscript.trim().isNotEmpty) {
          _scheduleVoiceSubmit(delayMs: 120);
        }
      },
    );
    return null;
  }

  Future<void> sendPrompt(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    await voice.stop();

    _messages.add(ChatMessage(
      id: '${DateTime.now().microsecondsSinceEpoch}_u',
      text: trimmed,
      isUser: true,
      timestamp: DateTime.now(),
    ));

    final aiMsgId = '${DateTime.now().microsecondsSinceEpoch}_a';
    _messages.add(ChatMessage(
      id: aiMsgId,
      text: '',
      isUser: false,
      timestamp: DateTime.now(),
      isStreaming: true,
    ));
    _voiceState = NeroVoiceState.thinking;
    notifyListeners();

    final aiIndex = _messages.indexWhere((m) => m.id == aiMsgId);

    // 2-clip low-latency pipelining:
    // Clip 1 = crisp opening clause (fires as soon as 20+ chars hit punctuation!)
    // Clip 2 = rest of reply (pre-fetched in parallel so there are no mid-reply gaps!)
    // While Clip 1 is synthesizing, keep the typing dots visible until audio starts
    // so text & voice arrive together seamlessly instead of text sitting silent!
    int spokenCursor = 0;
    bool firstClipEnqueued = false;
    bool voiceSessionStarted = false;
    bool audioHasStarted = false;
    String bufferedText = '';
    List<ChatSource> bufferedSources = const [];

    if (_readAloud) {
      await voice.beginSession();
      voiceSessionStarted = true;
      voice.setHandlers(
        onAudioStarted: () {
          audioHasStarted = true;
          _voiceState = NeroVoiceState.speaking;
          if (aiIndex >= 0 && aiIndex < _messages.length && bufferedText.isNotEmpty) {
            _messages[aiIndex] = _messages[aiIndex].copyWith(
              text: bufferedText,
              sources: bufferedSources,
            );
          }
          notifyListeners();
        },
        onComplete: () {
          if (_voiceState == NeroVoiceState.speaking) {
            _voiceState = NeroVoiceState.idle;
            notifyListeners();
          }
        },
      );
    }

    void maybeEnqueueFirstClause(String visibleText) {
      if (!_readAloud || !voiceSessionStarted || firstClipEnqueued) return;
      // Keep short 1-2 sentence replies as one single ultra-consistent clip;
      // only split early on longer replies at a strong sentence boundary.
      if (visibleText.length < 90) return;

      final match = RegExp(r'[.!?؟\n]').firstMatch(visibleText.substring(45));
      if (match == null) return;
      final cutAt = 45 + match.end;
      final firstClause = visibleText.substring(0, cutAt).trim();
      if (firstClause.isEmpty) return;

      firstClipEnqueued = true;
      spokenCursor = cutAt;
      voice.enqueueSentence(
        sentence: firstClause,
        apiKey: _geminiApiKey,
        isArabic: _isArabic,
        voiceName: _voiceName,
      );
    }

    final result = await ai.askStream(
      prompt: trimmed,
      apiKey: _geminiApiKey,
      isArabic: _isArabic,
      metrics: _metrics,
      reminders: _reminders,
      history: _messages,
      onChunk: (partial, sources) {
        bufferedText = partial;
        bufferedSources = sources;
        maybeEnqueueFirstClause(partial);
        // If readAloud is OFF or audio already started, stream text live immediately.
        if (!_readAloud || audioHasStarted) {
          if (aiIndex >= 0 && aiIndex < _messages.length) {
            _messages[aiIndex] = _messages[aiIndex].copyWith(
              text: partial,
              sources: sources,
              isStreaming: true,
            );
            notifyListeners();
          }
        }
      },
    );

    if (result.newReminder != null) {
      await addReminder(result.newReminder!);
      if (_watchVibration) {
        ble.sendVibrateCommand(pattern: 'NOTIFY');
      }
    }

    if (result.deviceAction != null) {
      unawaited(deviceActions.execute(result.deviceAction!));
    }

    bufferedText = result.reply;
    bufferedSources = result.sources;

    if (_readAloud && !result.isError && result.reply.isNotEmpty) {
      // Enqueue remaining text as one clean continuous clip (no multi-clip seams!)
      final tail = spokenCursor < result.reply.length
          ? result.reply.substring(spokenCursor).trim()
          : '';
      if (tail.isNotEmpty) {
        voice.enqueueSentence(
          sentence: tail,
          apiKey: _geminiApiKey,
          isArabic: _isArabic,
          voiceName: _voiceName,
        );
      }
      voice.finishSession();
      // Reveal text immediately if audio already started (or as safety after 1.4s)
      if (audioHasStarted) {
        if (aiIndex >= 0 && aiIndex < _messages.length) {
          _messages[aiIndex] = _messages[aiIndex].copyWith(
            text: result.reply,
            sources: result.sources,
            isStreaming: false,
            isError: false,
          );
        }
        notifyListeners();
      } else {
        Future.delayed(const Duration(milliseconds: 1400), () {
          if (aiIndex >= 0 && aiIndex < _messages.length) {
            _messages[aiIndex] = _messages[aiIndex].copyWith(
              text: result.reply,
              sources: result.sources,
              isStreaming: false,
              isError: false,
            );
            notifyListeners();
          }
        });
      }
    } else {
      if (voiceSessionStarted) {
        await voice.stop();
      }
      if (aiIndex >= 0 && aiIndex < _messages.length) {
        _messages[aiIndex] = _messages[aiIndex].copyWith(
          text: result.reply,
          sources: result.sources,
          isStreaming: false,
          isError: result.isError,
        );
      }
      _voiceState = NeroVoiceState.idle;
      notifyListeners();
    }
  }

  void clearMessages() {
    _messages.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _simTimer?.cancel();
    _minuteTimer?.cancel();
    _voiceFinishTimer?.cancel();
    _stt.stop();
    soundLevelNotifier.dispose();
    voice.dispose();
    ble.dispose();
    super.dispose();
  }
}
