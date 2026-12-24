import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../storage/profile_store.dart';

/// Озвучивание английских слов системным синтезатором речи (TTS).
///
/// Сервис бесплатный и работает без интернета: используется ЛЮБОЙ
/// движок, выбранный в системе (Настройки → Синтез речи). Игра НЕ
/// навязывает конкретный движок — на телефонах без сервисов Google
/// хорошо подходят бесплатные RHVoice или SherpaTTS.
///
/// Голосу на Android нужны две вещи, и обе настраиваются в телефоне:
/// 1. Установленный и ВЫБРАННЫЙ движок синтеза речи.
/// 2. Скачанные голосовые данные для английского языка.
///
/// Если чего-то нет — игра не падает, а [diagnose] возвращает
/// понятную подсказку, что сделать на телефоне.
class SpeechService {
  SpeechService(this._profile);

  final ProfileStore _profile;
  final FlutterTts _tts = FlutterTts();

  bool _configured = false;
  bool _availableKnown = false;
  bool _available = false;

  /// Список движков синтеза речи в системе. Пусто — движка нет.
  Future<List<dynamic>> _engines() async {
    try {
      final List<dynamic> engines = await _tts.getEngines;
      return engines;
    } catch (_) {
      // В тестовой среде или без TTS-плагина список недоступен.
      return const <dynamic>[];
    }
  }

  /// Человекочитаемое имя движка по имени пакета.
  static String engineName(String packageName) {
    const Map<String, String> names = <String, String>{
      'com.google.android.tts': 'Google TTS',
      'com.github.olga_yakovleva.rhvoice.android': 'RHVoice',
      'org.woheller69.ttsengine': 'SherpaTTS',
      'com.samsung.SMT': 'Samsung TTS',
      'com.iflytek.speechsuite': 'движок производителя',
      'huawei.texttospeech': 'Huawei TTS',
    };
    return names[packageName] ?? packageName;
  }

  /// Есть ли голосовой движок? Результат «есть» кэшируется,
  /// «нет» — нет: пользователь мог установить движок, пока игра
  /// была открыта, и тогда следующая проверка его найдёт.
  Future<bool> isAvailable() async {
    if (_availableKnown && _available) return true;
    final List<dynamic> engines = await _engines();
    _available = engines.isNotEmpty;
    _availableKnown = true;
    return _available;
  }

  /// Диагностика голоса: null — всё в порядке, иначе понятная
  /// подсказка, что сделать на телефоне.
  ///
  /// ВАЖНО: мы НЕ переключаем движок принудительно. Раньше код
  /// всегда выбирал Google TTS, если тот установлен — даже если
  /// дефолтный движок телефона работает, а у Google не скачаны
  /// голосовые данные. Это могло ломать озвучку. Теперь игра
  /// говорит тем движком, который пользователь выбрал в настройках
  /// телефона.
  Future<String?> diagnose() async {
    final List<dynamic> engines = await _engines();
    if (engines.isEmpty) {
      return 'Голосовой движок не найден. Установи бесплатный движок — RHVoice или SherpaTTS, выбери его в Настройках → Синтез речи и перезапусти игру.';
    }

    await _configure();

    // Движок есть, но голосовые данные для английского не скачаны —
    // частая причина «тихой» озвучки. Подсказка называет движок
    // по имени, чтобы пользователь знал, какое приложение открыть.
    String engineLabel = 'установленный движок';
    try {
      final dynamic def = await _tts.getDefaultEngine;
      if (def is String && def.isNotEmpty) {
        engineLabel = engineName(def);
      }
    } catch (_) {
      // Не получили имя дефолтного движка — обойдёмся общей формулировкой.
    }

    try {
      final dynamic available = await _tts.isLanguageAvailable('en-US');
      final bool ok = available == true || available == 1 || available == '1';
      if (!ok) {
        return 'Английский голос не скачан в движке $engineLabel. Открой это приложение (или Настройки → Синтез речи → $engineLabel) и скачай голос для английского (США), затем перезапусти игру.';
      }
    } catch (_) {
      // Проверка не прошла — попробуем говорить как обычно.
    }
    return null;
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
