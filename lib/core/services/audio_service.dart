import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';

class AudioService {
  static final AudioPlayer _player = AudioPlayer();
  static final FlutterTts _tts = FlutterTts();
  static bool soundEnabled = true;
  static bool _initialized = false;
  static bool _webUnlocked = false;
  static bool _isSpeaking = false;
  static String _currentLocale = 'en-US';
  static bool _preferMaleVoice = false;
  static String? _appliedVoiceKey;
  static String? _activeVoiceName;
  static final Set<String> _unreliableVoices = <String>{};
  static Completer<void>? _activeSpeechCompleter;
  static bool _suppressCancelHandler = false;
  static int _speechEpoch = 0;

  static const List<String> _maleVoiceHints = [
    'male',
    'daniel',
    'arthur',
    'oliver',
    'george',
    'ryan',
    'david',
    'mark',
    'guy',
    'andrew',
    'brian',
    'christopher',
    'eric',
    'steffan',
    'alex',
    'aaron',
    'fred',
    'thomas',
    'alfie',
    'reed',
    'rocko',
  ];

  static const List<String> _femaleVoiceHints = [
    'female',
    'samantha',
    'victoria',
    'jenny',
    'aria',
    'ava',
    'emma',
    'sonia',
    'libby',
    'hazel',
    'susan',
    'zira',
    'serena',
    'kate',
    'martha',
    'karen',
    'moira',
    'tessa',
    'flo',
    'shelley',
    'sandy',
    'google us english',
  ];

  static Future<void> setCompanionVoice({required bool isMale, String? locale}) async {
    _preferMaleVoice = isMale;
    if (locale != null && locale.isNotEmpty) {
      _currentLocale = locale;
    }
    _appliedVoiceKey = null;
    if (_initialized) {
      await _configureVoice(_currentLocale, _preferMaleVoice);
    }
  }

  static Future<void> _configureVoice(
    String locale,
    bool preferMale, {
    bool allowDelayRetry = false,
  }) async {
    final key = '${locale.toLowerCase()}_${preferMale ? 'M' : 'F'}';
    if (_appliedVoiceKey == key) return;
    _appliedVoiceKey = key;

    try {
      await _tts.setLanguage(locale);
      final normalizedTarget = locale.replaceAll('_', '-').toLowerCase();
      final isUk = normalizedTarget.contains('gb');
      final dynamic rawVoicesRaw = await _tts.getVoices;
      List<dynamic> rawVoices = rawVoicesRaw is List ? rawVoicesRaw : const [];
      if (rawVoices.isEmpty && kIsWeb && allowDelayRetry) {
        await Future.delayed(const Duration(milliseconds: 90));
        final retry = await _tts.getVoices;
        if (retry is List) rawVoices = retry;
      }
      if (rawVoices.isEmpty) {
        // Voices may load asynchronously on Web/Android; do not cache this miss permanently.
        _appliedVoiceKey = null;
      }

      Map<String, String>? matchedVoice;
      bool matchedGenderExplicitly = false;
      int bestScore = 0;

      for (final entry in rawVoices) {
        if (entry is! Map) continue;
        final name = (entry['name'] ?? '').toString();
        final vLocaleRaw = (entry['locale'] ?? '').toString();
        if (name.isEmpty || _unreliableVoices.contains(name)) continue;

        final vLocale = vLocaleRaw.replaceAll('_', '-').toLowerCase();
        final vName = name.toLowerCase();
        final vGender = (entry['gender'] ?? '').toString().toLowerCase();

        final bool localeExact = vLocale == normalizedTarget;
        final bool localeRegionMatch = isUk
            ? (vLocale.startsWith('en') &&
                (vLocale.contains('gb') ||
                    vName.contains('uk') ||
                    vName.contains('british')))
            : (vLocale.startsWith('en') &&
                (vLocale.contains('us') ||
                    vName.contains('us') ||
                    vName.contains('american')));
        if (!localeExact && !localeRegionMatch) continue;

        int score = localeExact ? 20 : 10;
        final targetHints = preferMale ? _maleVoiceHints : _femaleVoiceHints;
        final oppositeHints = preferMale ? _femaleVoiceHints : _maleVoiceHints;

        final bool genderExplicitMatch =
            (preferMale && vGender == 'male') ||
                (!preferMale && vGender == 'female');
        final bool genderOpposite =
            (preferMale && vGender == 'female') ||
                (!preferMale && vGender == 'male');
        final bool nameHintMatch = targetHints.any((h) => vName.contains(h));
        final bool nameHintOpposite =
            oppositeHints.any((h) => vName.contains(h));

        if (genderExplicitMatch) score += 60;
        if (genderOpposite) score -= 80;

        if (nameHintMatch) score += 45;
        if (nameHintOpposite) score -= 60;

        // Prefer offline/local mobile voices over network-only voices.
        if (vName.contains('-local')) score += 12;
        if (vName.contains('-network')) score -= 10;

        // Softly prefer OS/natural voices ahead of remote Chrome Google voices without disqualifying Mobile Chrome voices.
        if (kIsWeb && vName.contains('google')) score -= 10;
        if (vName.contains('microsoft') ||
            vName.contains('natural') ||
            vName.contains('apple')) {
          score += 15;
        }

        if (score > bestScore && score >= 15) {
          bestScore = score;
          matchedGenderExplicitly = genderExplicitMatch || nameHintMatch;
          matchedVoice = {
            'name': name,
            'locale': vLocaleRaw.isNotEmpty ? vLocaleRaw : locale,
          };
        }
      }

      if (matchedVoice != null) {
        _activeVoiceName = matchedVoice['name'];
        await _tts.setVoice(matchedVoice);
        await _tts.setPitch(
            matchedGenderExplicitly ? 1.0 : (preferMale ? 0.90 : 1.06));
      } else {
        _activeVoiceName = null;
        // Fallback when OS/browser only offers a single generic English voice per accent
        await _tts.setPitch(preferMale ? 0.86 : 1.08);
      }
    } catch (_) {}
  }

  static String _sanitizeForSpeech(String text) {
    var clean = text
        .replaceAll(RegExp(r'[*_`#]'), ' ')
        .replaceAll(RegExp(r'[•·]+'), ', ')
        .replaceAll(
            RegExp(
                r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
                unicode: true),
            ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return clean;
  }

  static void _completePendingSpeech() {
    _isSpeaking = false;
    final completer = _activeSpeechCompleter;
    _activeSpeechCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  static Future<void> init() async {
    if (_initialized) return;
    try {
      await _player.setReleaseMode(ReleaseMode.stop);
      if (!kIsWeb) {
        await _player.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              audioFocus: AndroidAudioFocus.none,
              contentType: AndroidContentType.sonification,
              usageType: AndroidUsageType.assistanceSonification,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
              options: const {AVAudioSessionOptions.mixWithOthers},
            ),
          ),
        );
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await _tts.setSharedInstance(true);
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.allowBluetooth,
            IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
            IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
          ],
          IosTextToSpeechAudioMode.spokenAudio,
        );
      }
      await _tts.awaitSpeakCompletion(false);
      _tts.setCompletionHandler(_completePendingSpeech);
      _tts.setCancelHandler(() {
        if (!_suppressCancelHandler) {
          _completePendingSpeech();
        }
      });
      _tts.setErrorHandler((dynamic err) {
        final errStr = (err ?? '').toString().toLowerCase();
        if (!errStr.contains('interrupt') &&
            !errStr.contains('cancel') &&
            _activeVoiceName != null) {
          _unreliableVoices.add(_activeVoiceName!);
          _appliedVoiceKey = null;
        }
        _completePendingSpeech();
      });
      await _tts.setLanguage('en-US');
      // Web Speech API uses 1.0 as normal speed; mobile native engines use ~0.5
      await _tts.setSpeechRate(kIsWeb ? 0.95 : 0.5);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      _initialized = true;
      unawaited(_configureVoice(_currentLocale, _preferMaleVoice, allowDelayRetry: true));
    } catch (_) {}
  }

  /// Marks Web audio context unlocked on user gesture without queueing a dummy TTS utterance.
  static void unlockOnWebGesture() {
    if (!kIsWeb || _webUnlocked || !soundEnabled) return;
    _webUnlocked = true;
    unawaited(init());
  }

  static Future<void> stopSpeaking() async {
    _speechEpoch++;
    _completePendingSpeech();
    _suppressCancelHandler = true;
    try {
      await _tts.stop();
    } catch (_) {
    } finally {
      _suppressCancelHandler = false;
    }
  }

  static Future<void> speak(String text, {String? locale, bool? preferMale}) async {
    await speakAndWait(
      text,
      locale: locale,
      preferMale: preferMale,
      interrupt: true,
      awaitCompletion: false,
    );
  }

  static Future<void> speakAndWait(
    String text, {
    String? locale,
    bool? preferMale,
    bool interrupt = false,
    bool awaitCompletion = true,
  }) async {
    final clean = _sanitizeForSpeech(text);
    if (!soundEnabled || clean.isEmpty) return;
    final epoch = ++_speechEpoch;
    await init();
    if (epoch != _speechEpoch) return;
    try {
      final targetLocale = (locale != null && locale.isNotEmpty) ? locale : _currentLocale;
      _currentLocale = targetLocale;
      final targetMale = preferMale ?? _preferMaleVoice;
      await _configureVoice(targetLocale, targetMale, allowDelayRetry: false);
      if (epoch != _speechEpoch) return;
      if (interrupt && _isSpeaking) {
        _completePendingSpeech();
        _suppressCancelHandler = true;
        try {
          await _tts.stop();
          await Future.delayed(const Duration(milliseconds: kIsWeb ? 100 : 30));
        } finally {
          _suppressCancelHandler = false;
        }
      } else if (!interrupt && _isSpeaking) {
        _completePendingSpeech();
      }
      if (epoch != _speechEpoch) return;

      final completer = awaitCompletion ? Completer<void>() : null;
      _activeSpeechCompleter = completer;
      _isSpeaking = true;

      var result = await _tts.speak(clean);
      if (kIsWeb && result == 0) {
        _suppressCancelHandler = true;
        try {
          await _tts.stop();
          await Future.delayed(const Duration(milliseconds: 100));
        } finally {
          _suppressCancelHandler = false;
        }
        if (epoch == _speechEpoch) {
          result = await _tts.speak(clean);
        }
      }

      if (awaitCompletion && completer != null && epoch == _speechEpoch) {
        final words = clean.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
        final timeoutMs = (words * 1100 + 4500).clamp(4500, 28000);
        await completer.future.timeout(
          Duration(milliseconds: timeoutMs),
          onTimeout: () {
            if (identical(_activeSpeechCompleter, completer)) {
              _completePendingSpeech();
            }
          },
        );
      }
    } catch (_) {
      if (epoch == _speechEpoch) {
        _completePendingSpeech();
      }
    }
  }

  static double _lastPlaybackRate = 1.0;

  static Future<void> _playSafe(String assetPath, {double rate = 1.0}) async {
    if (!soundEnabled) return;
    try {
      if (!_initialized) {
        await init();
      }
      await _player.stop();
      if (rate != _lastPlaybackRate) {
        _lastPlaybackRate = rate;
        await _player.setPlaybackRate(rate);
      }
      await _player.play(AssetSource(assetPath));
    } catch (_) {
      // Audio playback should never interrupt game flow or throw unhandled exceptions
    }
  }

  static Future<void> playComboHit(int combo) async {
    final double pitch = (1.0 + (combo * 0.05)).clamp(1.0, 2.0);
    await _playSafe('audio/combo_hit.wav', rate: pitch);
  }

  static Future<void> playCardFlip() async {
    await _playSafe('audio/combo_hit.wav', rate: 1.2);
  }

  static Future<void> playSuccess() async {
    await _playSafe('audio/success.wav');
  }

  static Future<void> playError() async {
    await _playSafe('audio/error.wav');
  }

  static Future<void> playLevelUp() async {
    await _playSafe('audio/level_up.wav');
  }
}
