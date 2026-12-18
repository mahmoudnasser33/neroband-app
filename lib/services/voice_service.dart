import 'dart:convert';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;

/// Natural human-like speech synthesis using Gemini 2.5 Flash TTS
/// (supports expressive Egyptian Arabic & English using the same Gemini API key),
/// with an automatic enhanced offline Android TTS fallback.
class VoiceService {
  final AudioPlayer _player = AudioPlayer();
  final FlutterTts _offlineTts = FlutterTts();
  void Function()? _onComplete;
  bool _offlineConfigured = false;
  String? _cachedKey;
  List<String> _ttsModels = [];

  /// Pre-discovers active Gemini TTS models in the background during startup.
  Future<void> warmUp(String apiKey) async {
    final key = apiKey.trim();
    if (key.isEmpty) return;
    await _resolveTtsModels(key);
  }

  void setCompletionHandler(void Function() handler) {
    _onComplete = handler;
    _player.onPlayerComplete.listen((_) => _onComplete?.call());
    _offlineTts.setCompletionHandler(() => _onComplete?.call());
  }

  Future<void> configureOffline({required bool isArabic}) async {
    try {
      await _offlineTts.setLanguage(isArabic ? 'ar-EG' : 'en-US');
      await _offlineTts.setSpeechRate(0.48);
      await _offlineTts.setPitch(1.0);

      // Prefer a higher-quality Google network/local voice when available.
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

  Future<void> speak({
    required String text,
    required String apiKey,
    required bool isArabic,
    required String voiceName,
  }) async {
    final cleaned = _cleanForSpeech(text);
    if (cleaned.isEmpty) {
      _onComplete?.call();
      return;
    }

    await stop();

    // 1. Try Gemini 2.5 Flash natural human TTS when an API key is configured.
    if (apiKey.trim().isNotEmpty) {
      final wav = await _synthesizeGeminiWav(
        text: cleaned,
        apiKey: apiKey.trim(),
        isArabic: isArabic,
        voiceName: voiceName,
      );
      if (wav != null) {
        try {
          await _player.play(BytesSource(wav, mimeType: 'audio/wav'));
          return;
        } catch (_) {
          // Fall through to offline TTS if playback fails.
        }
      }
    }

    // 2. Fallback to enhanced offline Android TTS.
    try {
      if (!_offlineConfigured) {
        await configureOffline(isArabic: isArabic);
      }
      await _offlineTts.speak(cleaned);
    } catch (_) {
      _onComplete?.call();
    }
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

  Future<Uint8List?> _synthesizeGeminiWav({
    required String text,
    required String apiKey,
    required bool isArabic,
    required String voiceName,
  }) async {
    final models = await _resolveTtsModels(apiKey);

    for (final modelId in models.take(2)) {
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
                      {'text': text}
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
            .timeout(const Duration(seconds: 14));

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
        return _wrapPcmAsWav(pcm, sampleRate: sampleRate, channels: 1, bitsPerSample: 16);
      } catch (_) {}
    }
    return null;
  }

  /// Cleans PCM edges (10ms fade-in, 35ms fade-out) and appends 180ms of pure
  /// silence before prepending a 44-byte RIFF/WAV header so Android MediaPlayer
  /// finishes cleanly with zero end-of-clip crackle or pop.
  Uint8List _wrapPcmAsWav(
    Uint8List rawPcm, {
    required int sampleRate,
    required int channels,
    required int bitsPerSample,
  }) {
    final pcmLen = rawPcm.length - (rawPcm.length % 2);
    final sampleCount = pcmLen ~/ 2;
    final cleanPcm = Uint8List.fromList(rawPcm.sublist(0, pcmLen));
    final pcmView = ByteData.view(cleanPcm.buffer);

    // Smooth 10ms fade-in
    final fadeInSamples = (sampleRate * 0.010).round().clamp(0, sampleCount ~/ 4);
    for (int i = 0; i < fadeInSamples; i++) {
      final gain = i / fadeInSamples;
      final s = (pcmView.getInt16(i * 2, Endian.little) * gain).round();
      pcmView.setInt16(i * 2, s.clamp(-32768, 32767), Endian.little);
    }

    // Smooth 35ms fade-out to exact zero (eliminates abrupt stop crackle)
    final fadeOutSamples = (sampleRate * 0.035).round().clamp(0, sampleCount ~/ 2);
    for (int i = 0; i < fadeOutSamples; i++) {
      final idx = sampleCount - 1 - i;
      final gain = i / fadeOutSamples;
      final s = (pcmView.getInt16(idx * 2, Endian.little) * gain).round();
      pcmView.setInt16(idx * 2, s.clamp(-32768, 32767), Endian.little);
    }

    // Append 180ms trailing digital silence (zeros)
    final silenceBytes = (sampleRate * 0.180).round() * 2;
    final dataSize = pcmLen + silenceBytes;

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
    header.setUint16(20, 1, Endian.little); // PCM format
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    writeAscii(36, 'data');
    header.setUint32(40, dataSize, Endian.little);

    final out = Uint8List(44 + dataSize); // zero-initialized (trailing silence)
    out.setRange(0, 44, header.buffer.asUint8List());
    out.setRange(44, 44 + pcmLen, cleanPcm);
    return out;
  }

  /// Strips markdown, URLs, and excessive symbols for faster, cleaner speech.
  String _cleanForSpeech(String raw) {
    var t = raw
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll(RegExp(r'[*_`#>\[\]]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.length > 520) {
      t = t.substring(0, 520);
    }
    return t;
  }

  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _offlineTts.stop();
    } catch (_) {}
  }

  void dispose() {
    _player.dispose();
    _offlineTts.stop();
  }
}
