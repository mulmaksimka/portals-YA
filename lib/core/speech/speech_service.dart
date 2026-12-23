import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../storage/profile_store.dart';

/// Озвучивание английских слов системным синтезатором речи (TTS).
///
/// Сервис бесплатный и работает без интернета: используется движок,
/// встроенный в телефон (на Android это, как правило, Google TTS).
/// Платных API и ключей нет.
///
/// Если в телефоне нет голосового движка (бывает на прошивках без
/// сервисов Google), озвучка тихо не работает — приложение не падает.
/// Проверить движок можно через [isAvailable].
class SpeechService {
  SpeechService(this._profile);

  final ProfileStore _profile;
  final FlutterTts _tts = FlutterTts();

  bool _configured = false;
  bool? _available;

  /// Есть ли в системе голосовой движок? Результат запоминается.
  Future<bool> isAvailable() async {
    if (_available != null) return _available!;
    try {
      final List<dynamic> engines = await _tts.getEngines;
      _available = engines.isNotEmpty;
    } catch (_) {
      // В тестовой среде или без движка плагин недоступен.
      _available = false;
    }
    return _available!;
  }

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

  /// Произносит текст, если включён общий звук.
  ///
  /// По умолчанию учитывает и тумблер озвучки (автоозвучка в упражнениях).
  /// Ручные кнопки «Послушать» передают respectVoiceSetting: false —
  /// пользователь нажал сам, значит хочет услышать.
  Future<void> speak(String text, {bool respectVoiceSetting = true}) async {
    if (!_profile.soundOn) return;
    if (respectVoiceSetting && !_profile.voiceOn) return;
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
