import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Хранилище профиля игрока (пока минимальное): был ли пройден
/// входной тест и какой уровень получен. Данные хранятся локально.
class ProfileStore {
  ProfileStore(this._box);

  final Box _box;

  bool get placementDone => _box.get('placementDone', defaultValue: false) == true;

  String get level => _box.get('level', defaultValue: 'A1') as String;

  Future<void> savePlacement(String level) async {
    await _box.put('placementDone', true);
    await _box.put('level', level);
  }

  /// Пока тест можно перепройти сколько угодно раз.
  Future<void> resetPlacement() async {
    await _box.put('placementDone', false);
  }
}

final profileStoreProvider = Provider<ProfileStore>((ref) {
  return ProfileStore(Hive.box('profile'));
});
