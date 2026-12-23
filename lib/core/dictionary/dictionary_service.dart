import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/profile_store.dart';

/// Запись о слове из Free Dictionary API (dictionaryapi.dev).
///
/// Сервис бесплатный, без ключей и оплаты — как требует ТЗ.
/// Если интернета нет, возвращается null: игра продолжается
/// без транскрипции и живого аудио.
class DictionaryEntry {
  const DictionaryEntry({
    required this.word,
    this.phonetic,
    this.audioUrl,
  });

  final String word;

  /// Транскрипция (IPA), например `/brɛd/`.
  final String? phonetic;

  /// Прямая ссылка на mp3 с живым произношением.
  final String? audioUrl;
}

/// Словарь: транскрипция и живое аудио произношения.
///
/// Ответы кэшируются в памяти на время сессии, чтобы не дёргать
/// сеть на каждый раунд. Ошибки (нет сети, нет слова) — тихо дают null:
/// словарь не должен ломать игру.
class DictionaryService {
  DictionaryService(this._profile);

  final ProfileStore _profile;
  final Map<String, DictionaryEntry?> _cache = {};
  final AudioPlayer _audio = AudioPlayer();

  /// Запрос транскрипции и аудио слова.
  Future<DictionaryEntry?> lookup(String word) async {
    final String key = word.trim().toLowerCase();
    if (_cache.containsKey(key)) return _cache[key];

    DictionaryEntry? entry;
    HttpClient? client;
    try {
      client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 5);
      final Uri uri = Uri.https(
          'api.dictionaryapi.dev', '/api/v2/entries/en/$key');
      final HttpClientRequest request = await client.getUrl(uri);
      final HttpClientResponse response = await request
          .close()
          .timeout(const Duration(seconds: 7));
      if (response.statusCode == 200) {
        final String body = await response.transform(utf8.decoder).join();
        entry = parseEntry(jsonDecode(body), key);
      }
    } catch (_) {
      // Нет сети, таймаут или сервис недоступен — обходится без словаря.
      entry = null;
    } finally {
      client?.close();
    }
    _cache[key] = entry;
    return entry;
  }

  /// Разбор ответа API. Вынесен отдельно, чтобы покрыть тестами.
  static DictionaryEntry? parseEntry(dynamic json, String word) {
    if (json is! List || json.isEmpty) return null;
    final dynamic firstRaw = json.first;
    if (firstRaw is! Map<String, dynamic>) return null;

    String? phonetic;
    String? audio;
    final dynamic phonetics = firstRaw['phonetics'];
    if (phonetics is List) {
      for (final dynamic p in phonetics) {
        if (p is! Map<String, dynamic>) continue;
        final String? text = p['text'] is String ? p['text'] as String : null;
        final String? url = p['audio'] is String ? p['audio'] as String : null;
        if (audio == null && url != null && url.isNotEmpty) audio = url;
        if (phonetic == null && text != null && text.isNotEmpty) {
          phonetic = text;
        }
      }
    }
    if (phonetic == null || phonetic.isEmpty) {
      final dynamic direct = firstRaw['phonetic'];
      if (direct is String && direct.isNotEmpty) phonetic = direct;
    }
    if ((phonetic == null || phonetic.isEmpty) &&
        (audio == null || audio.isEmpty)) {
      return null;
    }
    return DictionaryEntry(word: word, phonetic: phonetic, audioUrl: audio);
  }

  /// Проигрывает живое произношение из словаря.
  /// Возвращает false, если аудио нет (тогда UI вызывает TTS).
  /// Подчиняется общему выключателю звука, но не тумблеру озвучки:
  /// пользователь нажал кнопку сам — слышит слово.
  Future<bool> playPronunciation(String word) async {
    if (!_profile.soundOn) return false;
    try {
      final DictionaryEntry? entry = await lookup(word);
      final String? url = entry?.audioUrl;
      if (url == null) return false;
      await _audio.stop();
      await _audio.play(UrlSource(url));
      return true;
    } catch (_) {
      return false;
    }
  }
}

final dictionaryServiceProvider = Provider<DictionaryService>((ref) {
  return DictionaryService(ref.watch(profileStoreProvider));
});
