import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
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

/// Low-latency pipelined natural speech synthesis using Gemini TTS.
///
/// Fixes walkie-talkie static ("شخشخشخ") permanently by:
/// 1. Properly parsing RIFF/WAV containers returned by Gemini TTS and extracting
///    ONLY the exact `data` chunk (discarding all trailing metadata/INFO blocks
///    that otherwise play as loud static bursts!).
/// 2. Trimming any trailing neural-TTS hiss/breath bursts (RMS + ZCR + isolated
///    post-pause burst removal) and applying a smooth 60ms cosine fade-out.
/// 3. Firing `onAudioStarted` the exact millisecond playback begins so voice
///    and UI stay tightly synchronized.
class VoiceService {
  final AudioPlayer _player = AudioPlayer();
  final FlutterTts _offlineTts = FlutterTts();

  void Function()? _onComplete;
  void Function()? _onAudioStarted;
  bool _offlineConfigured = false;
  String? _cachedKey;
  List<String> _ttsModels = [];
  String? _workingTtsModel;
  DateTime? _geminiTtsCooldownUntil;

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
    try {
      await _player.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
          ),
        ),
      );
    } catch (_) {}
  }

  void setHandlers({
    required void Function() onComplete,
    void Function()? onAudioStarted,
  }) {
    _onComplete = onComplete;
    _onAudioStarted = onAudioStarted;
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

  Future<void> configureOffline({required bool isArabic}) async {
    try {
      await _offlineTts.setLanguage(isArabic ? 'ar-EG' : 'en-US');
      await _offlineTts.setSpeechRate(0.48);
      await _offlineTts.setPitch(1.0);

      final rawVoices = await _offlineTts.getVoices;
      if (rawVoices is List) {
        final targetPrefix = isArabic ? 'ar' : 'en';
        Map<String, String>? bestVoice;
        for (final entry in rawVoices) {
          if (entry is! Map) continue;
          final name = (entry['name'] ?? '').toString();
          final locale = (entry['locale'] ?? '').toString().toLowerCase();
          if (!locale.startsWith(targetPrefix)) continue;
          final isEg = isArabic && locale.contains('eg');
          final isNetwork = name.toLowerCase().contains('network') ||
              name.toLowerCase().contains('wavenet');
          if (bestVoice == null || isEg || isNetwork) {
            bestVoice = {
              'name': name,
              'locale': (entry['locale'] ?? '').toString(),
            };
            if (isEg && isNetwork) break;
          }
        }
        if (bestVoice != null) {
          await _offlineTts.setVoice(bestVoice);
        }
      }
      _offlineConfigured = true;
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
    final cleaned = _cleanForSpeech(sentence);
    if (cleaned.isEmpty) return;

    final sid = _sessionId;
    final seq = ++_clipSeq;
    final hasEleven = elevenLabsApiKey.trim().isNotEmpty;
    final hasGemini = apiKey.trim().isNotEmpty;

    final Future<String?> audioFuture = (hasEleven || hasGemini)
        ? _synthesizeToAudioFile(
            text: cleaned,
            apiKey: apiKey.trim(),
            elevenLabsApiKey: elevenLabsApiKey.trim(),
            voiceName: voiceName,
            sessionId: sid,
            seq: seq,
          )
        : Future<String?>.value(null);

    _queue.add(_QueuedClip(
      text: cleaned,
      isArabic: isArabic,
      wavFileFuture: audioFuture,
    ));

    if (!_isDraining) {
      unawaited(_drainQueue(sid));
    }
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
      await _player.play(DeviceFileSource(path));
      await completer.future.timeout(const Duration(seconds: 40));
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
      if (!_offlineConfigured) {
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

  Future<List<String>> _resolveTtsModels(String apiKey) async {
    if (_cachedKey == apiKey && _ttsModels.isNotEmpty) return _ttsModels;
    if (_cachedKey != apiKey) {
      _workingTtsModel = null;
    }
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey&pageSize=100',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final rawList = body['models'] as List<dynamic>? ?? [];
        final found = <String>[];
        for (final item in rawList) {
          if (item is! Map) continue;
          final fullName = (item['name'] ?? '').toString();
          final id = fullName.startsWith('models/')
              ? fullName.substring(7)
              : fullName;
          if (id.toLowerCase().contains('tts')) {
            found.add(id);
          }
        }
        found.sort((a, b) {
          final aLite = a.toLowerCase().contains('lite') ? 1 : 0;
          final bLite = b.toLowerCase().contains('lite') ? 1 : 0;
          if (aLite != bLite) return bLite.compareTo(aLite);
          return b.compareTo(a);
        });
        if (found.isNotEmpty) {
          _cachedKey = apiKey;
          _ttsModels = found;
          return found;
        }
      }
    } catch (_) {}
    return const [
      'gemini-3.8-flash-lite-tts',
      'gemini-3.8-flash-tts',
      'gemini-2.5-flash-preview-tts',
    ];
  }

  Future<String?> _synthesizeElevenLabsMp3({
    required String text,
    required String elevenLabsKey,
    required String voiceName,
    required int sessionId,
    required int seq,
  }) async {
    try {
      // Adam (warm natural male) vs Sarah (warm natural female) on ElevenLabs Flash v2.5
      final voiceId = voiceName == 'Kore'
          ? 'EXAVITQu4vr4xnSDxMaL'
          : 'pNInz6obpgDQGcFmaJgB';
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
              'model_id': 'eleven_flash_v2_5',
              'voice_settings': {
                'stability': 0.55,
                'similarity_boost': 0.78,
              },
            }),
          )
          .timeout(const Duration(seconds: 9));

      if (sessionId != _sessionId) return null;
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) return null;

      final tmpDir = await getTemporaryDirectory();
      final p = '${tmpDir.path}/neroband_el_${sessionId}_$seq.mp3';
      await File(p).writeAsBytes(resp.bodyBytes, flush: true);
      return p;
    } catch (_) {
      return null;
    }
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

    // 1. Prefer ElevenLabs Flash v2.5 if configured (ultra-fast <300ms + natural Egyptian Arabic)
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

    if (apiKey.isEmpty || sessionId != _sessionId) return null;

    // Skip Gemini TTS immediately during active 429 cooldown (no multi-second stalls!)
    if (_geminiTtsCooldownUntil != null &&
        DateTime.now().isBefore(_geminiTtsCooldownUntil!)) {
      return null;
    }

    final models = await _resolveTtsModels(apiKey);
    if (sessionId != _sessionId) return null;

    // Lock to the previously successful TTS model so voice timbre never drifts.
    final orderedModels = <String>[
      if (_workingTtsModel != null) _workingTtsModel!,
      ...models.where((m) => m != _workingTtsModel),
    ];

    final bool isArabicText = RegExp(r'[\u0600-\u06FF]').hasMatch(promptText);
    final String langCode = isArabicText ? 'ar-EG' : 'en-US';

    for (final modelId in orderedModels.take(2)) {
      // Pass explicit languageCode ("ar-EG" for authentic Egyptian Arabic) and pure
      // verbatim text with NO English instruction prefix. Retry once without languageCode on 400.
      for (final includeLangCode in const [true, false]) {
        if (sessionId != _sessionId) return null;
        try {
          final uri = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent?key=$apiKey',
          );

          final speechConfig = <String, dynamic>{
            'voiceConfig': {
              'prebuiltVoiceConfig': {'voiceName': voiceName}
            },
          };
          if (includeLangCode) {
            speechConfig['languageCode'] = langCode;
          }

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
                    'speechConfig': speechConfig,
                  }
                }),
              )
              .timeout(const Duration(seconds: 9));

          if (sessionId != _sessionId) return null;
          if (resp.statusCode == 429) {
            // Free-tier Gemini TTS rate/daily limit hit — set brief cooldown & stop stalling!
            _geminiTtsCooldownUntil =
                DateTime.now().add(const Duration(seconds: 45));
            return null;
          }
          if (resp.statusCode == 400 && includeLangCode) {
            continue; // retry same model without languageCode
          }
          if (resp.statusCode != 200) break;

          final body = jsonDecode(resp.body) as Map<String, dynamic>;
          final candidates = body['candidates'] as List<dynamic>?;
          if (candidates == null || candidates.isEmpty) break;
          final parts = candidates[0]['content']?['parts'] as List<dynamic>?;
          if (parts == null || parts.isEmpty) break;

          final inlineData = parts[0]['inlineData'] as Map<String, dynamic>?;
          final b64 = inlineData?['data'] as String?;
          final mime = (inlineData?['mimeType'] as String? ?? '').toLowerCase();
          if (b64 == null || b64.isEmpty) break;

          final rawBytes = base64Decode(b64);
          final tmpDir = await getTemporaryDirectory();

          _workingTtsModel = modelId;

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
        } catch (_) {
          break;
        }
      }
    }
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

  /// Strips trailing walkie-talkie static/hiss tails (including isolated static
  /// bursts after a brief pause) using per-frame RMS + ZCR analysis, then
  /// applies a smooth 60ms cosine fade-out + 100ms digital silence.
  Uint8List _cleanAndWrapPcmAsWav(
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

    final frameRms = List<double>.filled(frameCount, 0.0);
    final frameZcr = List<double>.filled(frameCount, 0.0);
    double peakRms = 1.0;

    for (int f = 0; f < frameCount; f++) {
      final base = f * frameSamples;
      double sumSq = 0.0;
      int crossings = 0;
      int prev = srcView.getInt16(base * 2, Endian.little);
      for (int i = 0; i < frameSamples; i++) {
        final s = srcView.getInt16((base + i) * 2, Endian.little);
        sumSq += s * s;
        if ((s >= 0 && prev < 0) || (s < 0 && prev >= 0)) {
          crossings++;
        }
        prev = s;
      }
      final rms = math.sqrt(sumSq / frameSamples);
      frameRms[f] = rms;
      frameZcr[f] = crossings / frameSamples;
      if (rms > peakRms) peakRms = rms;
    }

    final quietFloor = math.max(850.0, peakRms * 0.09);
    final hissCap = peakRms * 0.45;

    bool isStaticOrSilence(int f) {
      final rms = frameRms[f];
      final zcr = frameZcr[f];
      if (rms < quietFloor) return true;
      // High-frequency walkie-talkie hiss/static has high zero-crossing rate
      if (zcr > 0.24 && rms < hissCap) return true;
      return false;
    }

    int startFrame = 0;
    while (startFrame < frameCount - 1 && isStaticOrSilence(startFrame)) {
      startFrame++;
    }
    startFrame = math.max(0, startFrame - 1);

    // Trim trailing static/silence frames
    int endFrame = frameCount - 1;
    while (endFrame > startFrame && isStaticOrSilence(endFrame)) {
      endFrame--;
    }

    // Also detect & strip a disconnected short static burst at the very end
    // (e.g., [real speech] -> [>=80ms quiet gap] -> [<480ms static burst])
    if (endFrame - startFrame > 25) {
      final scanBackLimit = math.max(startFrame + 10, endFrame - 24);
      int quietRun = 0;
      for (int f = endFrame; f >= scanBackLimit; f--) {
        if (frameRms[f] < quietFloor * 1.15) {
          quietRun++;
          if (quietRun >= 4) {
            int realEnd = f;
            while (realEnd > startFrame && isStaticOrSilence(realEnd)) {
              realEnd--;
            }
            if (realEnd > startFrame + 5) {
              endFrame = realEnd;
            }
            break;
          }
        } else {
          quietRun = 0;
        }
      }
    }

    final endSample = math.min(totalSamples, (endFrame + 2) * frameSamples);
    final startSample = startFrame * frameSamples;
    final keptSamples = (endSample - startSample).clamp(0, totalSamples);
    if (keptSamples < 64) {
      return _buildWavBuffer(Uint8List(0), sampleRate, channels, bitsPerSample);
    }

    final cleanBytes = Uint8List(keptSamples * 2);
    cleanBytes.setRange(0, keptSamples * 2, rawPcm, startSample * 2);
    final view = ByteData.view(cleanBytes.buffer);

    // Smooth 15ms cosine fade-in
    final fadeIn = math.min((sampleRate * 0.015).round(), keptSamples ~/ 4);
    for (int i = 0; i < fadeIn; i++) {
      final gain = 0.5 * (1.0 - math.cos(math.pi * i / fadeIn));
      final s = (view.getInt16(i * 2, Endian.little) * gain).round();
      view.setInt16(i * 2, s.clamp(-32768, 32767), Endian.little);
    }

    // Smooth 60ms cosine fade-out to exact zero
    final fadeOut = math.min((sampleRate * 0.060).round(), keptSamples ~/ 2);
    for (int i = 0; i < fadeOut; i++) {
      final idx = keptSamples - 1 - i;
      final gain = 0.5 * (1.0 - math.cos(math.pi * i / fadeOut));
      final s = (view.getInt16(idx * 2, Endian.little) * gain).round();
      view.setInt16(idx * 2, s.clamp(-32768, 32767), Endian.little);
    }

    return _buildWavBuffer(cleanBytes, sampleRate, channels, bitsPerSample);
  }

  Uint8List _buildWavBuffer(
    Uint8List cleanPcm,
    int sampleRate,
    int channels,
    int bitsPerSample,
  ) {
    final silenceBytes = (sampleRate * 0.100).round() * 2;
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

  String _cleanForSpeech(String raw) {
    var t = raw
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll(RegExp(r'[*_`#>\[\]~]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.length > 520) {
      t = t.substring(0, 520);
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
