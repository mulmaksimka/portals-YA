import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../storage/profile_store.dart';

/// Озвучивание английских слов системным синтезатором речи (TTS).
///
/// Сервис бесплатный и работает без интернета: используется движок,
/// встроенный в телефон (на Android это, как правило, Google TTS).
/// Платных API и ключей нет.
class SpeechService {
  SpeechService(this._profile);

  final ProfileStore _profile;
  final FlutterTts _tts = FlutterTts();
  bool _configured = false;

  Future<void> _configure() async {
    if (_configured) return;
    try {
      await _tts.setLanguage('en-US');
      // Чуть медленнее обычной речи: слово нужно расслышать.
      await _tts.setSpeechRate(0.45);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      _configured = true;
    } catch (_) {
      // Настройки не применились — попробуем снова при следующем
      // запросе. Игра не должна падать из-за голоса.
      _configured = false;
    }
  }

  Future<void> speak(String text) async {
    // Общая настройка звука на карте глушит и голос.
    if (!_profile.soundOn) return;
    await _configure();
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      // Молча: без TTS игра остаётся работоспособной.
    }
  }
}

final speechServiceProvider = Provider<SpeechService>((ref) {
  return SpeechService(ref.watch(profileStoreProvider));
});
