import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class _QueuedClip {
  final String text;
  final bool isArabic;
  final Future<String?> wavFileFuture;

  _QueuedClip({
    required this.text,
    required this.isArabic,
    required this.wavFileFuture,
  });
}

class _ParsedWav {
  final Uint8List pcm;
  final int sampleRate;
  final int channels;
  final int bitsPerSample;

  const _ParsedWav({
    required this.pcm,
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
  });
}

/// Low-latency natural speech synthesis using Gemini TTS (with optional ElevenLabs).
///
/// Fixes both walkie-talkie static ("شخشخشخ") AND mid-sentence cutoffs:
/// 1. Parses RIFF/WAV containers returned by Gemini TTS and extracts ONLY the
///    exact `data` chunk (discarding trailing metadata/INFO blocks).
/// 2. Uses a non-destructive digital-silence-only trimmer (RMS < 75, no ZCR or
///    mid-pause chopping) with generous 60ms trailing margin + gentle cosine fade
///    so soft Arabic consonants (س، ش، ت، ك، ه) and pauses are never cut off.
/// 3. Synthesizes normal replies as one continuous clip (splitting only >800 chars
///    on full sentence boundaries) and retries transient 429 limits once.
/// 4. Configures iOS AVAudioSession to route playback loudly to the speaker after
///    speech recognition while leaving Android audio routing untouched.
class VoiceService {
  final AudioPlayer _player = AudioPlayer();
  final FlutterTts _offlineTts = FlutterTts();

  void Function()? _onComplete;
  void Function()? _onAudioStarted;
  void Function()? _onStatusChanged;
  bool? _offlineConfiguredArabic;
  String? _cachedKey;
  List<String> _ttsModels = [];
  String? _workingTtsModel;
  final Map<String, DateTime> _modelCooldownUntil = {};

  String lastEngine = '';
  bool lastUsedNeural = false;
  String lastDiagnostic = '';

  int _sessionId = 0;
  int _clipSeq = 0;
  final List<_QueuedClip> _queue = [];
  bool _isDraining = false;
  bool _streamEnded = true;
  bool _notifiedStarted = false;
  Completer<void>? _activePlayCompleter;

  VoiceService() {
    _configureAudioContext();
    _player.onPlayerComplete.listen((_) => _completeActivePlay());
    _offlineTts.setCompletionHandler(() => _completeActivePlay());
  }

  Future<void> _configureAudioContext() async {
    if (kIsWeb || !Platform.isIOS) return;
    try {
      await _player.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playAndRecord,
            options: const {
              AVAudioSessionOptions.defaultToSpeaker,
              AVAudioSessionOptions.allowBluetooth,
              AVAudioSessionOptions.allowBluetoothA2DP,
            },
          ),
        ),
      );
    } catch (_) {}
  }

  void setHandlers({
    required void Function() onComplete,
    void Function()? onAudioStarted,
    void Function()? onStatusChanged,
  }) {
    _onComplete = onComplete;
    _onAudioStarted = onAudioStarted;
    if (onStatusChanged != null) {
      _onStatusChanged = onStatusChanged;
    }
  }

  void clearCooldowns() {
    _modelCooldownUntil.clear();
    _workingTtsModel = null;
    _cachedKey = null;
    _ttsModels = [];
  }

  void _recordStatus({
    required String engine,
    required bool usedNeural,
    required String diagnostic,
  }) {
    lastEngine = engine;
    lastUsedNeural = usedNeural;
    lastDiagnostic = diagnostic;
    _onStatusChanged?.call();
  }

  void _completeActivePlay() {
    final c = _activePlayCompleter;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }

  /// Pre-discovers active Gemini TTS models in the background during startup.
  Future<void> warmUp(String apiKey) async {
    final key = apiKey.trim();
    if (key.isEmpty) return;
    await _resolveTtsModels(key);
  }

  int _scoreOfflineVoice(String name, String locale, bool isArabic) {
    final n = name.toLowerCase();
    final l = locale.toLowerCase();
    if (isArabic) {
      if (!l.startsWith('ar')) return -1;
      int score = 20;
      if (l.contains('eg')) score += 45;
      if (l.contains('xa') || l.contains('sa') || l.contains('001')) score += 15;
      if (n.contains('network') ||
          n.contains('wavenet') ||
          n.contains('neural') ||
          n.contains('enhanced') ||
          n.contains('premium')) {
        score += 55;
      }
      if (n.contains('espeak') || n.contains('compact')) score -= 25;
      return score;
    } else {
      if (!l.startsWith('en')) return -1;
      int score = 20;
      if (l.contains('us')) score += 20;
      if (n.contains('network') ||
          n.contains('wavenet') ||
          n.contains('neural') ||
          n.contains('enhanced') ||
          n.contains('premium')) {
        score += 50;
      }
      return score;
    }
  }

  Future<void> configureOffline({required bool isArabic}) async {
    try {
      await _offlineTts.awaitSpeakCompletion(true);
      if (!kIsWeb && Platform.isIOS) {
        await _offlineTts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playAndRecord,
          [
            IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
            IosTextToSpeechAudioCategoryOptions.allowBluetooth,
            IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
          ],
        );
      }
      await _offlineTts.setLanguage(isArabic ? 'ar-EG' : 'en-US');
      await _offlineTts.setSpeechRate(isArabic ? 0.46 : 0.50);
      await _offlineTts.setPitch(1.0);

      final rawVoices = await _offlineTts.getVoices;
      if (rawVoices is List) {
        Map<String, String>? bestVoice;
        int bestScore = -1;
        for (final entry in rawVoices) {
          if (entry is! Map) continue;
          final name = (entry['name'] ?? '').toString();
          final locale = (entry['locale'] ?? '').toString();
          final score = _scoreOfflineVoice(name, locale, isArabic);
          if (score > bestScore) {
            bestScore = score;
            bestVoice = {'name': name, 'locale': locale};
          }
        }
        if (bestVoice != null) {
          await _offlineTts.setVoice(bestVoice);
        }
      }
      _offlineConfiguredArabic = isArabic;
    } catch (_) {}
  }

  Future<void> beginSession() async {
    await stop();
    _streamEnded = false;
    _notifiedStarted = false;
  }

  void enqueueSentence({
    required String sentence,
    required String apiKey,
    required bool isArabic,
    required String voiceName,
    String elevenLabsApiKey = '',
  }) {
    final cleaned = prepareTextForSpeech(sentence);
    if (cleaned.isEmpty) return;

    final chunks = _splitIntoSpeechChunks(cleaned, maxChunkLen: 800);
    final sid = _sessionId;
    final hasEleven = elevenLabsApiKey.trim().isNotEmpty;
    final hasGemini = apiKey.trim().isNotEmpty;

    for (final chunk in chunks) {
      final seq = ++_clipSeq;
      final Future<String?> audioFuture = (hasEleven || hasGemini)
          ? _synthesizeToAudioFile(
              text: chunk,
              apiKey: apiKey.trim(),
              elevenLabsApiKey: elevenLabsApiKey.trim(),
              voiceName: voiceName,
              sessionId: sid,
              seq: seq,
            )
          : Future<String?>.value(null);

      _queue.add(_QueuedClip(
        text: chunk,
        isArabic: isArabic,
        wavFileFuture: audioFuture,
      ));
    }

    if (!_isDraining) {
      unawaited(_drainQueue(sid));
    }
  }

  List<String> _splitIntoSpeechChunks(String text, {int maxChunkLen = 800}) {
    if (text.length <= maxChunkLen) return [text];

    final parts = text.split(RegExp(r'(?<=[.!?؟\n])\s+'));
    final chunks = <String>[];
    final current = StringBuffer();

    for (final rawPart in parts) {
      final part = rawPart.trim();
      if (part.isEmpty) continue;

      if (current.isEmpty) {
        if (part.length <= maxChunkLen) {
          current.write(part);
        } else {
          // Single sentence longer than maxChunkLen: break cleanly on spaces.
          int start = 0;
          while (start < part.length) {
            if (part.length - start <= maxChunkLen) {
              chunks.add(part.substring(start).trim());
              break;
            }
            final sliceEnd = start + maxChunkLen;
            final lastSpace = part.lastIndexOf(' ', sliceEnd);
            final cut = (lastSpace > start + 100) ? lastSpace : sliceEnd;
            chunks.add(part.substring(start, cut).trim());
            start = cut + 1;
          }
        }
      } else if (current.length + 1 + part.length <= maxChunkLen) {
        current.write(' ');
        current.write(part);
      } else {
        chunks.add(current.toString().trim());
        current.clear();
        current.write(part);
      }
    }

    if (current.isNotEmpty) {
      chunks.add(current.toString().trim());
    }
    return chunks.where((c) => c.isNotEmpty).toList();
  }

  void finishSession() {
    _streamEnded = true;
    if (!_isDraining && _queue.isEmpty) {
      _onComplete?.call();
    }
  }

  Future<void> speak({
    required String text,
    required String apiKey,
    required bool isArabic,
    required String voiceName,
    String elevenLabsApiKey = '',
  }) async {
    await beginSession();
    enqueueSentence(
      sentence: text,
      apiKey: apiKey,
      isArabic: isArabic,
      voiceName: voiceName,
      elevenLabsApiKey: elevenLabsApiKey,
    );
    finishSession();
  }

  Future<void> _drainQueue(int sid) async {
    _isDraining = true;
    try {
      while (_queue.isNotEmpty) {
        if (sid != _sessionId) return;
        final clip = _queue.removeAt(0);
        final filePath = await clip.wavFileFuture;
        if (sid != _sessionId) {
          _deleteFileQuietly(filePath);
          return;
        }

        if (!_notifiedStarted) {
          _notifiedStarted = true;
          _onAudioStarted?.call();
        }

        if (filePath != null) {
          await _playAudioFile(filePath, sid);
          _deleteFileQuietly(filePath);
        } else {
          await _speakOffline(clip.text, clip.isArabic, sid);
        }
      }
    } finally {
      _isDraining = false;
      if (sid == _sessionId && _streamEnded && _queue.isEmpty) {
        if (!_notifiedStarted) {
          _notifiedStarted = true;
          _onAudioStarted?.call();
        }
        _onComplete?.call();
      }
    }
  }

  Future<void> _playAudioFile(String path, int sid) async {
    if (sid != _sessionId) return;
    final completer = Completer<void>();
    _activePlayCompleter = completer;
    try {
      if (!kIsWeb && Platform.isIOS) {
        await _configureAudioContext();
      }
      await _player.play(DeviceFileSource(path));
      await completer.future.timeout(const Duration(seconds: 180));
    } catch (_) {
    } finally {
      if (_activePlayCompleter == completer) {
        _activePlayCompleter = null;
      }
    }
  }

  Future<void> _speakOffline(String text, bool isArabic, int sid) async {
    if (sid != _sessionId) return;
    final completer = Completer<void>();
    _activePlayCompleter = completer;
    try {
      if (_offlineConfiguredArabic != isArabic) {
        await configureOffline(isArabic: isArabic);
      }
      await _offlineTts.speak(text);
      await completer.future.timeout(const Duration(seconds: 25));
    } catch (_) {
    } finally {
      if (_activePlayCompleter == completer) {
        _activePlayCompleter = null;
      }
    }
  }

  void _deleteFileQuietly(String? path) {
    if (path == null) return;
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  int _rankTtsModel(String id) {
    final lower = id.toLowerCase();
    // Paid-only 'pro' TTS models return 429 (limit: 0) on Free Tier — always rank LAST!
    if (lower.contains('pro')) return 10;
    if (lower.contains('flash-lite')) return 100;
    if (lower.contains('3.8-flash')) return 92;
    if (lower.contains('2.5-flash')) return 88;
    if (lower.contains('flash')) return 80;
    return 50;
  }

  Future<List<String>> _resolveTtsModels(String apiKey) async {
    if (_cachedKey == apiKey && _ttsModels.isNotEmpty) return _ttsModels;
    if (_cachedKey != apiKey) {
      _workingTtsModel = null;
      _modelCooldownUntil.clear();
    }
    final merged = <String>{
      'gemini-3.8-flash-lite-tts',
      'gemini-3.8-flash-tts',
      'gemini-2.5-flash-preview-tts',
    };
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey&pageSize=100',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final rawList = body['models'] as List<dynamic>? ?? [];
        for (final item in rawList) {
          if (item is! Map) continue;
          final fullName = (item['name'] ?? '').toString();
          final id = fullName.startsWith('models/')
              ? fullName.substring(7)
              : fullName;
          if (id.toLowerCase().contains('tts')) {
            merged.add(id);
          }
        }
      }
    } catch (_) {}

    final sorted = merged.toList()
      ..sort((a, b) {
        final diff = _rankTtsModel(b).compareTo(_rankTtsModel(a));
        if (diff != 0) return diff;
        return b.compareTo(a);
      });

    _cachedKey = apiKey;
    _ttsModels = sorted;
    return sorted;
  }

  Future<String?> _synthesizeElevenLabsMp3({
    required String text,
    required String elevenLabsKey,
    required String voiceName,
    required int sessionId,
    required int seq,
  }) async {
    // Adam (most stable free-tier male for Arabic) vs Rachel (most stable free-tier female for Arabic)
    final voiceId = voiceName == 'Kore'
        ? '21m00Tcm4TlvDq8ikWAM'
        : 'pNInz6obpgDQGcFmaJgB';

    // Prefer eleven_multilingual_v2 for far more natural, authentic Arabic pronunciation;
    // fall back to eleven_flash_v2_5 if needed.
    String lastElErr = '';
    for (final modelId in const ['eleven_multilingual_v2', 'eleven_flash_v2_5']) {
      if (sessionId != _sessionId) return null;
      try {
        final uri = Uri.parse(
          'https://api.elevenlabs.io/v1/text-to-speech/$voiceId?output_format=mp3_44100_128',
        );
        final resp = await http
            .post(
              uri,
              headers: {
                'xi-api-key': elevenLabsKey,
                'Content-Type': 'application/json',
                'Accept': 'audio/mpeg',
              },
              body: jsonEncode({
                'text': text,
                'model_id': modelId,
                'voice_settings': {
                  'stability': 0.45,
                  'similarity_boost': 0.78,
                  'style': 0.30,
                  'use_speaker_boost': true,
                },
              }),
            )
            .timeout(const Duration(seconds: 12));

        if (sessionId != _sessionId) return null;
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          final tmpDir = await getTemporaryDirectory();
          final p = '${tmpDir.path}/neroband_el_${sessionId}_$seq.mp3';
          await File(p).writeAsBytes(resp.bodyBytes, flush: true);
          _recordStatus(
            engine: 'ElevenLabs ($modelId)',
            usedNeural: true,
            diagnostic: 'OK',
          );
          return p;
        }
        lastElErr = 'ElevenLabs HTTP ${resp.statusCode}';
        if (resp.statusCode == 401 || resp.statusCode == 402) break;
      } catch (e) {
        lastElErr = 'ElevenLabs timeout/network';
      }
    }
    if (lastElErr.isNotEmpty) {
      _recordStatus(
        engine: 'Offline TTS',
        usedNeural: false,
        diagnostic: lastElErr,
      );
    }
    return null;
  }

  Future<String?> _synthesizeToAudioFile({
    required String text,
    required String apiKey,
    required String elevenLabsApiKey,
    required String voiceName,
    required int sessionId,
    required int seq,
  }) async {
    final endsClean = RegExp(r'[.!?؟،]$').hasMatch(text);
    final promptText = endsClean ? text : '$text.';

    // 1. Prefer ElevenLabs Neural if configured
    if (elevenLabsApiKey.isNotEmpty) {
      final elPath = await _synthesizeElevenLabsMp3(
        text: promptText,
        elevenLabsKey: elevenLabsApiKey,
        voiceName: voiceName,
        sessionId: sessionId,
        seq: seq,
      );
      if (elPath != null) return elPath;
    }

    if (apiKey.isEmpty) {
      _recordStatus(
        engine: 'Offline TTS',
        usedNeural: false,
        diagnostic: 'No API Key',
      );
      return null;
    }
    if (sessionId != _sessionId) return null;

    final models = await _resolveTtsModels(apiKey);
    if (sessionId != _sessionId) return null;

    // Lock to the previously successful TTS model so voice timbre never drifts.
    final orderedModels = <String>[
      if (_workingTtsModel != null) _workingTtsModel!,
      ...models.where((m) => m != _workingTtsModel),
    ];

    final now = DateTime.now();
    String lastReason = 'Gemini TTS unavailable';

    for (final modelId in orderedModels.take(5)) {
      final coolUntil = _modelCooldownUntil[modelId];
      if (coolUntil != null && now.isBefore(coolUntil)) {
        lastReason = 'Gemini $modelId 429 (cooldown)';
        continue;
      }

      // Use the exact proven speechConfig from commit 8ced599 (no languageCode
      // injected inside speechConfig) so Gemini TTS renders natural Arabic prosody.
      for (int attempt = 0; attempt < 2; attempt++) {
        if (sessionId != _sessionId) return null;
        try {
          final uri = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent?key=$apiKey',
          );

          final resp = await http
              .post(
                uri,
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'contents': [
                    {
                      'parts': [
                        {'text': promptText}
                      ]
                    }
                  ],
                  'generationConfig': {
                    'responseModalities': ['AUDIO'],
                    'speechConfig': {
                      'voiceConfig': {
                        'prebuiltVoiceConfig': {'voiceName': voiceName}
                      }
                    }
                  }
                }),
              )
              .timeout(const Duration(seconds: 28));

          if (sessionId != _sessionId) return null;

          if (resp.statusCode == 429) {
            final lowerBody = resp.body.toLowerCase();
            final isZeroLimit = lowerBody.contains('limit: 0') ||
                lowerBody.contains('limit": 0') ||
                lowerBody.contains('quota_limit_value": "0"');
            if (isZeroLimit) {
              _modelCooldownUntil[modelId] =
                  DateTime.now().add(const Duration(minutes: 10));
              lastReason = 'Gemini $modelId 429 (Free Tier limit: 0)';
              break;
            }
            if (attempt == 0) {
              await Future.delayed(const Duration(milliseconds: 1600));
              continue;
            }
            _modelCooldownUntil[modelId] =
                DateTime.now().add(const Duration(seconds: 25));
            lastReason = 'Gemini $modelId 429 (quota exceeded)';
            break;
          }
          if (resp.statusCode == 401 || resp.statusCode == 403) {
            lastReason = 'Gemini API Key rejected (HTTP ${resp.statusCode})';
            _recordStatus(
              engine: 'Offline TTS',
              usedNeural: false,
              diagnostic: lastReason,
            );
            return null;
          }
          if (resp.statusCode != 200) {
            lastReason = 'Gemini $modelId HTTP ${resp.statusCode}';
            break;
          }

          final body = jsonDecode(resp.body) as Map<String, dynamic>;
          final candidates = body['candidates'] as List<dynamic>?;
          if (candidates == null || candidates.isEmpty) {
            lastReason = 'Gemini $modelId empty candidates';
            break;
          }
          final parts = candidates[0]['content']?['parts'] as List<dynamic>?;
          if (parts == null || parts.isEmpty) {
            lastReason = 'Gemini $modelId empty parts';
            break;
          }

          Map<String, dynamic>? inlineData;
          for (final p in parts) {
            if (p is Map && p['inlineData'] is Map) {
              final candidateData = p['inlineData'] as Map<String, dynamic>;
              final d = candidateData['data'] as String?;
              if (d != null && d.isNotEmpty) {
                inlineData = candidateData;
                break;
              }
            }
          }
          final b64 = inlineData?['data'] as String?;
          final mime = (inlineData?['mimeType'] as String? ?? '').toLowerCase();
          if (b64 == null || b64.isEmpty) {
            lastReason = 'Gemini $modelId no audio inlineData';
            break;
          }

          final rawBytes = base64Decode(b64);
          final tmpDir = await getTemporaryDirectory();

          _workingTtsModel = modelId;
          _recordStatus(
            engine: 'Gemini Neural ($modelId)',
            usedNeural: true,
            diagnostic: 'OK',
          );

          if (mime.contains('mpeg') || mime.contains('mp3')) {
            final p = '${tmpDir.path}/neroband_tts_${sessionId}_$seq.mp3';
            await File(p).writeAsBytes(rawBytes, flush: true);
            return p;
          }
          if (mime.contains('ogg')) {
            final p = '${tmpDir.path}/neroband_tts_${sessionId}_$seq.ogg';
            await File(p).writeAsBytes(rawBytes, flush: true);
            return p;
          }

          final parsed = _tryParseRiffWav(rawBytes);
          final Uint8List pcm;
          final int sampleRate;
          final int channels;
          final int bitsPerSample;

          if (parsed != null) {
            pcm = parsed.pcm;
            sampleRate = parsed.sampleRate;
            channels = parsed.channels;
            bitsPerSample = parsed.bitsPerSample;
          } else {
            final rateMatch = RegExp(r'rate=(\d+)').firstMatch(mime);
            pcm = rawBytes;
            sampleRate = int.tryParse(rateMatch?.group(1) ?? '') ?? 24000;
            channels = 1;
            bitsPerSample = 16;
          }

          final cleanWav = _cleanAndWrapPcmAsWav(
            pcm,
            sampleRate: sampleRate,
            channels: channels,
            bitsPerSample: bitsPerSample,
          );
          final filePath = '${tmpDir.path}/neroband_tts_${sessionId}_$seq.wav';
          await File(filePath).writeAsBytes(cleanWav, flush: true);
          return filePath;
        } catch (e) {
          lastReason = 'Gemini $modelId timeout/network';
          break;
        }
      }
    }

    _recordStatus(
      engine: 'Offline TTS',
      usedNeural: false,
      diagnostic: lastReason,
    );
    return null;
  }

  /// Parses a standard RIFF/WAV byte buffer and extracts ONLY the pure `data`
  /// PCM payload, discarding any RIFF header or trailing LIST/INFO metadata.
  _ParsedWav? _tryParseRiffWav(Uint8List bytes) {
    if (bytes.length < 44) return null;
    if (bytes[0] != 0x52 ||
        bytes[1] != 0x49 ||
        bytes[2] != 0x46 ||
        bytes[3] != 0x46 ||
        bytes[8] != 0x57 ||
        bytes[9] != 0x41 ||
        bytes[10] != 0x56 ||
        bytes[11] != 0x45) {
      return null;
    }

    final bd = ByteData.sublistView(bytes);
    int sampleRate = 24000;
    int channels = 1;
    int bitsPerSample = 16;
    Uint8List? dataChunk;

    int offset = 12;
    while (offset + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = bd.getUint32(offset + 4, Endian.little);
      final chunkDataStart = offset + 8;
      final chunkDataEnd = math.min(bytes.length, chunkDataStart + chunkSize);

      if (id == 'fmt ' && chunkSize >= 16 && chunkDataEnd <= bytes.length) {
        channels = bd.getUint16(chunkDataStart + 2, Endian.little);
        sampleRate = bd.getUint32(chunkDataStart + 4, Endian.little);
        bitsPerSample = bd.getUint16(chunkDataStart + 14, Endian.little);
      } else if (id == 'data') {
        dataChunk = bytes.sublist(chunkDataStart, chunkDataEnd);
        break;
      }

      // RIFF chunks are word-aligned (padded to even byte count)
      offset = chunkDataStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (dataChunk == null || dataChunk.isEmpty) return null;
    return _ParsedWav(
      pcm: dataChunk,
      sampleRate: sampleRate,
      channels: channels,
      bitsPerSample: bitsPerSample,
    );
  }

  /// Exposed for unit testing non-destructive PCM trimming & WAV wrapping.
  static Uint8List cleanAndWrapPcmForTest(
    Uint8List rawPcm, {
    int sampleRate = 24000,
    int channels = 1,
    int bitsPerSample = 16,
  }) {
    return _cleanAndWrapPcmAsWav(
      rawPcm,
      sampleRate: sampleRate,
      channels: channels,
      bitsPerSample: bitsPerSample,
    );
  }

  /// Trims ONLY true leading/trailing digital silence (RMS < 75.0) while
  /// keeping a generous 60ms trailing margin and NEVER chopping pauses or
  /// unvoiced Arabic consonants (س، ش، ص، ف، ث، ح، خ، ت، ك، ه).
  /// Applies a gentle 10ms fade-in, 25ms fade-out, and 80ms silence tail.
  static Uint8List _cleanAndWrapPcmAsWav(
    Uint8List rawPcm, {
    required int sampleRate,
    required int channels,
    required int bitsPerSample,
  }) {
    if (bitsPerSample != 16 || channels != 1) {
      return _buildWavBuffer(rawPcm, sampleRate, channels, bitsPerSample);
    }

    final pcmLen = rawPcm.length - (rawPcm.length % 2);
    final totalSamples = pcmLen ~/ 2;
    if (totalSamples < 64) {
      return _buildWavBuffer(Uint8List(0), sampleRate, channels, bitsPerSample);
    }

    final srcView = ByteData.sublistView(rawPcm, 0, pcmLen);
    final frameSamples = (sampleRate * 0.020).round(); // 20ms windows
    final frameCount = totalSamples ~/ frameSamples;
    if (frameCount == 0) {
      return _buildWavBuffer(rawPcm.sublist(0, pcmLen), sampleRate, channels, bitsPerSample);
    }

    final frameRms = List<double>.filled(frameCount, 0.0);
    for (int f = 0; f < frameCount; f++) {
      final base = f * frameSamples;
      double sumSq = 0.0;
      for (int i = 0; i < frameSamples; i++) {
        final s = srcView.getInt16((base + i) * 2, Endian.little);
        sumSq += s * s;
      }
      frameRms[f] = math.sqrt(sumSq / frameSamples);
    }

    const double silenceRms = 75.0;

    int startFrame = 0;
    while (startFrame < frameCount - 1 && frameRms[startFrame] < silenceRms) {
      startFrame++;
    }
    startFrame = math.max(0, startFrame - 1);

    int endFrame = frameCount - 1;
    while (endFrame > startFrame && frameRms[endFrame] < silenceRms) {
      endFrame--;
    }

    // Keep +3 frames (60ms) trailing margin so final consonants stay 100% intact.
    final endSample = math.min(totalSamples, (endFrame + 3) * frameSamples);
    final startSample = startFrame * frameSamples;
    final keptSamples = (endSample - startSample).clamp(0, totalSamples);
    if (keptSamples < 64) {
      return _buildWavBuffer(Uint8List(0), sampleRate, channels, bitsPerSample);
    }

    final cleanBytes = Uint8List(keptSamples * 2);
    cleanBytes.setRange(0, keptSamples * 2, rawPcm, startSample * 2);
    final view = ByteData.view(cleanBytes.buffer);

    // Gentle 10ms cosine fade-in
    final fadeIn = math.min((sampleRate * 0.010).round(), keptSamples ~/ 6);
    for (int i = 0; i < fadeIn; i++) {
      final gain = 0.5 * (1.0 - math.cos(math.pi * i / fadeIn));
      final s = (view.getInt16(i * 2, Endian.little) * gain).round();
      view.setInt16(i * 2, s.clamp(-32768, 32767), Endian.little);
    }

    // Gentle 25ms cosine fade-out to exact zero
    final fadeOut = math.min((sampleRate * 0.025).round(), keptSamples ~/ 6);
    for (int i = 0; i < fadeOut; i++) {
      final idx = keptSamples - 1 - i;
      final gain = 0.5 * (1.0 - math.cos(math.pi * i / fadeOut));
      final s = (view.getInt16(idx * 2, Endian.little) * gain).round();
      view.setInt16(idx * 2, s.clamp(-32768, 32767), Endian.little);
    }

    return _buildWavBuffer(cleanBytes, sampleRate, channels, bitsPerSample);
  }

  static Uint8List _buildWavBuffer(
    Uint8List cleanPcm,
    int sampleRate,
    int channels,
    int bitsPerSample,
  ) {
    final silenceBytes = (sampleRate * 0.080).round() * 2;
    final dataSize = cleanPcm.length + silenceBytes;
    final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final blockAlign = channels * (bitsPerSample ~/ 8);
    final header = ByteData(44);

    void writeAscii(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        header.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    header.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    writeAscii(36, 'data');
    header.setUint32(40, dataSize, Endian.little);

    final out = Uint8List(44 + dataSize);
    out.setRange(0, 44, header.buffer.asUint8List());
    out.setRange(44, 44 + cleanPcm.length, cleanPcm);
    return out;
  }

  /// Cleans markdown, strips Arabic tashkeel/diacritics & tatweel, converts
  /// English health units/symbols into natural spoken Egyptian Arabic, and
  /// avoids mid-word truncation (soft cap at 2000 chars on whitespace boundary).
  static String prepareTextForSpeech(String raw) {
    var t = raw
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll(RegExp(r'[*_`#>\[\]~|]'), '')
        // Strip Arabic tashkeel/diacritics & tatweel so TTS never pronounces robotic harakat
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        // Strip emojis & pictographs so TTS stays completely natural
        .replaceAll(
          RegExp(
            r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE00}-\u{FE0F}]',
            unicode: true,
          ),
          '',
        );

    final isArabicText = RegExp(r'[\u0600-\u06FF]').hasMatch(t);
    if (isArabicText) {
      // Convert English tech symbols/units into natural spoken Egyptian Arabic
      t = t.replaceAllMapped(
        RegExp(r'(\d+)\s*h\s*(\d+)\s*m', caseSensitive: false),
        (m) => '${m.group(1)} ساعات و ${m.group(2)} دقيقة',
      );
      t = t.replaceAllMapped(
        RegExp(r'(\d+)\s*%'),
        (m) => '${m.group(1)} في المية',
      );
      t = t
          .replaceAll('نبضة/دقيقة', 'نبضة في الدقيقة')
          .replaceAll(RegExp(r'\bBPM\b', caseSensitive: false), 'نبضة في الدقيقة')
          .replaceAll(RegExp(r'\bSpO2\b', caseSensitive: false), 'الأكسجين')
          .replaceAllMapped(
            RegExp(r'(\d{1,2}:\d{2})\s*ص\b'),
            (m) => '${m.group(1)} الصبح',
          )
          .replaceAllMapped(
            RegExp(r'(\d{1,2}:\d{2})\s*م\b'),
            (m) => '${m.group(1)} بالليل',
          )
          // Remove commas inside numbers (e.g. 6,420 -> 6420) so Arabic TTS reads one number
          .replaceAllMapped(
            RegExp(r'(\d),(\d{3})'),
            (m) => '${m.group(1)}${m.group(2)}',
          );
    }

    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length > 2000) {
      final cut = t.lastIndexOf(RegExp(r'[\s.!?؟،]'), 2000);
      t = (cut > 500 ? t.substring(0, cut) : t.substring(0, 2000)).trim();
    }
    return t;
  }

  Future<void> stop() async {
    _sessionId++;
    _streamEnded = true;
    _queue.clear();
    _completeActivePlay();
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _offlineTts.stop();
    } catch (_) {}
  }

  void dispose() {
    _sessionId++;
    _queue.clear();
    _completeActivePlay();
    _player.dispose();
    _offlineTts.stop();
  }
}
