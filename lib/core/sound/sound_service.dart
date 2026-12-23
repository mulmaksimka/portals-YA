import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/profile_store.dart';

/// Короткие звуковые эффекты игры.
///
/// Все файлы — свободные звуки Kenney (kenney.nl), лицензия CC0:
/// их можно использовать бесплатно и без указания авторства.
/// Подробности — assets/sounds/LICENSE.txt.
enum SoundEffect {
  /// Верный ответ.
  correct('correct.wav'),

  /// Ошибка или время вышло.
  wrong('wrong.wav'),

  /// Открыт сундук с легендарным словом.
  chest('chest.ogg'),

  /// Сессия или чек завершены.
  win('win.ogg'),

  /// Нажатие на настройки (кнопка звука на карте).
  click('click.wav');

  const SoundEffect(this.asset);

  /// Имя файла внутри assets/sounds/.
  final String asset;
}

/// Проигрыватель звуковых эффектов.
///
/// Звук — приятный бонус, а не критичная функция: любые ошибки
/// воспроизведения (нет аудиоустройства, формат не поддержан и т.п.)
/// молча проглатываются, чтобы игра никогда не падала из-за аудио.
class SoundService {
  SoundService(this._profile);

  final ProfileStore _profile;
  final AudioPlayer _player = AudioPlayer();

  bool get isOn => _profile.soundOn;

  Future<void> play(SoundEffect effect) async {
    if (!isOn) return;
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/${effect.asset}'));
    } catch (_) {
      // Молча: игра без звука лучше, чем игра с падениями.
    }
  }
}

final soundServiceProvider = Provider<SoundService>((ref) {
  return SoundService(ref.watch(profileStoreProvider));
});
