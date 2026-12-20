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

/// Low-latency pipelined natural speech synthesis using Gemini TTS.
///
/// Key improvements:
/// 1. Sentence-level pipelining: synthesizes sentence 1 while the rest of the
///    reply is still streaming, and pre-fetches sentence N+1 while sentence N
///    plays — slashing time-to-first-audio from several seconds to ~1s.
/// 2. DSP trailing-static trimmer: removes walkie-talkie hiss/static tails
///    generated after the last word by analyzing per-frame RMS energy and
///    zero-crossing rate (ZCR), followed by a smooth cosine fade-out and
///    clean local WAV file playback (`DeviceFileSource`).
class VoiceService {
  final AudioPlayer _player = AudioPlayer();
  final FlutterTts _offlineTts = FlutterTts();

  void Function()? _onComplete;
  bool _offlineConfigured = false;
  String? _cachedKey;
  List<String> _ttsModels = [];

  int _sessionId = 0;
  int _clipSeq = 0;
  final List<_QueuedClip> _queue = [];
  bool _isDraining = false;
  bool _streamEnded = true;
  Completer<void>? _activePlayCompleter;

  VoiceService() {
    _player.onPlayerComplete.listen((_) {
      _completeActivePlay();
    });
    _offlineTts.setCompletionHandler(() {
      _completeActivePlay();
    });
  }

  void setCompletionHandler(void Function() handler) {
    _onComplete = handler;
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

  /// Starts a fresh pipelined speech session, cancelling any ongoing audio.
  Future<void> beginSession() async {
    await stop();
    _streamEnded = false;
  }

  /// Immediately kicks off TTS synthesis for [sentence] in parallel and queues
  /// it for gapless FIFO playback.
  void enqueueSentence({
    required String sentence,
    required String apiKey,
    required bool isArabic,
    required String voiceName,
  }) {
    final cleaned = _cleanForSpeech(sentence);
    if (cleaned.isEmpty) return;

    final sid = _sessionId;
    final seq = ++_clipSeq;
    final Future<String?> wavFuture = apiKey.trim().isNotEmpty
        ? _synthesizeToWavFile(
            text: cleaned,
            apiKey: apiKey.trim(),
            voiceName: voiceName,
            sessionId: sid,
            seq: seq,
          )
        : Future<String?>.value(null);

    _queue.add(_QueuedClip(
      text: cleaned,
      isArabic: isArabic,
      wavFileFuture: wavFuture,
    ));

    if (!_isDraining) {
      unawaited(_drainQueue(sid));
    }
  }

  /// Signals that all sentences for the current reply have been enqueued.
  void finishSession() {
    _streamEnded = true;
    if (!_isDraining && _queue.isEmpty) {
      _onComplete?.call();
    }
  }

  /// Convenience single-shot speak (for short non-streamed messages).
  Future<void> speak({
    required String text,
    required String apiKey,
    required bool isArabic,
    required String voiceName,
  }) async {
    await beginSession();
    enqueueSentence(
      sentence: text,
      apiKey: apiKey,
      isArabic: isArabic,
      voiceName: voiceName,
    );
    finishSession();
  }

  Future<void> _drainQueue(int sid) async {
    _isDraining = true;
    try {
      while (_queue.isNotEmpty) {
        if (sid != _sessionId) return;
        final clip = _queue.removeAt(0);
        final wavPath = await clip.wavFileFuture;
        if (sid != _sessionId) {
          _deleteFileQuietly(wavPath);
          return;
        }

        if (wavPath != null) {
          await _playWavFile(wavPath, sid);
          _deleteFileQuietly(wavPath);
        } else {
          await _speakOffline(clip.text, clip.isArabic, sid);
        }
      }
    } finally {
      _isDraining = false;
      if (sid == _sessionId && _streamEnded && _queue.isEmpty) {
        _onComplete?.call();
      }
    }
  }

  Future<void> _playWavFile(String path, int sid) async {
    if (sid != _sessionId) return;
    final completer = Completer<void>();
    _activePlayCompleter = completer;
    try {
      await _player.play(DeviceFileSource(path));
      await completer.future.timeout(const Duration(seconds: 35));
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
        // Prefer low-latency lite TTS first, then newer versions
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

  Future<String?> _synthesizeToWavFile({
    required String text,
    required String apiKey,
    required String voiceName,
    required int sessionId,
    required int seq,
  }) async {
    final models = await _resolveTtsModels(apiKey);
    if (sessionId != _sessionId) return null;

    // Ensure clean terminal punctuation so neural TTS closes prosody cleanly
    final endsClean = RegExp(r'[.!?؟،]$').hasMatch(text);
    final promptText = endsClean ? text : '$text.';

    for (final modelId in models.take(3)) {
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
            .timeout(const Duration(seconds: 12));

        if (sessionId != _sessionId) return null;
        if (resp.statusCode != 200) continue;

        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final candidates = body['candidates'] as List<dynamic>?;
        if (candidates == null || candidates.isEmpty) continue;
        final parts = candidates[0]['content']?['parts'] as List<dynamic>?;
        if (parts == null || parts.isEmpty) continue;

        final inlineData = parts[0]['inlineData'] as Map<String, dynamic>?;
        final b64 = inlineData?['data'] as String?;
        final mime = (inlineData?['mimeType'] as String? ?? '').toLowerCase();
        if (b64 == null || b64.isEmpty) continue;

        final pcm = base64Decode(b64);
        final rateMatch = RegExp(r'rate=(\d+)').firstMatch(mime);
        final sampleRate = int.tryParse(rateMatch?.group(1) ?? '') ?? 24000;
        final wavBytes = _cleanAndWrapPcmAsWav(
          pcm,
          sampleRate: sampleRate,
          channels: 1,
          bitsPerSample: 16,
        );

        final tmpDir = await getTemporaryDirectory();
        final filePath = '${tmpDir.path}/neroband_tts_${sessionId}_$seq.wav';
        await File(filePath).writeAsBytes(wavBytes, flush: true);
        return filePath;
      } catch (_) {}
    }
    return null;
  }

  /// Trims leading/trailing walkie-talkie hiss & static tails using per-frame
  /// RMS energy and zero-crossing rate (ZCR), applies smooth cosine fade-in &
  /// fade-out, appends 100ms of clean digital silence, and wraps as RIFF/WAV.
  Uint8List _cleanAndWrapPcmAsWav(
    Uint8List rawPcm, {
    required int sampleRate,
    required int channels,
    required int bitsPerSample,
  }) {
    final pcmLen = rawPcm.length - (rawPcm.length % 2);
    final totalSamples = pcmLen ~/ 2;
    if (totalSamples < 64) {
      return _buildWavBuffer(Uint8List(0), sampleRate, channels, bitsPerSample);
    }

    final srcView = ByteData.sublistView(rawPcm, 0, pcmLen);
    final frameSamples = (sampleRate * 0.020).round(); // 20ms analysis frames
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

    final quietFloor = math.max(700.0, peakRms * 0.075);
    final hissEnergyCap = peakRms * 0.28;

    bool isNoiseOrStatic(int f) {
      final rms = frameRms[f];
      final zcr = frameZcr[f];
      // 1. Low-energy room noise / breath / faint hiss
      if (rms < quietFloor) return true;
      // 2. High-frequency walkie-talkie white-noise hiss (high ZCR + moderate/low RMS)
      if (zcr > 0.29 && rms < hissEnergyCap) return true;
      return false;
    }

    // Find first real speech frame
    int startFrame = 0;
    while (startFrame < frameCount - 1 && isNoiseOrStatic(startFrame)) {
      startFrame++;
    }
    startFrame = math.max(0, startFrame - 1); // keep 20ms natural attack

    // Find last real speech frame (strips trailing walkie-talkie static tail!)
    int endFrame = frameCount - 1;
    while (endFrame > startFrame && isNoiseOrStatic(endFrame)) {
      endFrame--;
    }
    // Keep 40ms natural release after the final spoken syllable
    final endSample =
        math.min(totalSamples, (endFrame + 2) * frameSamples);
    final startSample = startFrame * frameSamples;

    final keptSamples =
        (endSample - startSample).clamp(0, totalSamples);
    if (keptSamples < 64) {
      return _buildWavBuffer(Uint8List(0), sampleRate, channels, bitsPerSample);
    }

    final cleanBytes = Uint8List(keptSamples * 2);
    cleanBytes.setRange(
      0,
      keptSamples * 2,
      rawPcm,
      startSample * 2,
    );
    final view = ByteData.view(cleanBytes.buffer);

    // Smooth 15ms cosine fade-in
    final fadeIn =
        math.min((sampleRate * 0.015).round(), keptSamples ~/ 4);
    for (int i = 0; i < fadeIn; i++) {
      final gain = 0.5 * (1.0 - math.cos(math.pi * i / fadeIn));
      final s = (view.getInt16(i * 2, Endian.little) * gain).round();
      view.setInt16(i * 2, s.clamp(-32768, 32767), Endian.little);
    }

    // Smooth 50ms cosine fade-out to exact zero
    final fadeOut =
        math.min((sampleRate * 0.050).round(), keptSamples ~/ 2);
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
    // Append 100ms of pure digital silence (0x0000) for clean MediaPlayer EOF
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
    if (t.length > 360) {
      t = t.substring(0, 360);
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
