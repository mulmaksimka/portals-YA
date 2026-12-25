/// Riverpod-селекторы снимка прогресса (INC-048, файл №24).
///
/// Провайдер источника подключается при интеграции UI (не в этом
/// инкременте): класс не создаёт второй источник прогресса (запрет J),
/// а только декларирует селекторы существующего источника. Совместимо
/// с flutter_riverpod ^2.5.1: ProviderListenable/select доступны в
/// этой версии.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'player_progress_snapshot.dart';

/// Готовые селекторы реактивного снимка прогресса (INC-048).
class PlayerProgressProviders {
  PlayerProgressProviders(ProviderListenable<PlayerProgressSnapshot> source)
      : source = source,
        xp = Provider<int>((ref) {
          return ref.watch(source.select((PlayerProgressSnapshot snapshot) {
            return snapshot.xp;
          }));
        }),
        coins = Provider<int>((ref) {
          return ref.watch(source.select((PlayerProgressSnapshot snapshot) {
            return snapshot.coins;
          }));
        }),
        streak = Provider<int>((ref) {
          return ref.watch(source.select((PlayerProgressSnapshot snapshot) {
            return snapshot.streak;
          }));
        }),
        completionPercent = Provider<int>((ref) {
          return ref.watch(source.select((PlayerProgressSnapshot snapshot) {
            return snapshot.completionPercent;
          }));
        }),
        completedLessons = Provider<int>((ref) {
          return ref.watch(source.select((PlayerProgressSnapshot snapshot) {
            return snapshot.completedLessons;
          }));
        }),
        remainingLessons = Provider<int>((ref) {
          return ref.watch(source.select((PlayerProgressSnapshot snapshot) {
            return snapshot.remainingLessons;
          }));
        }),
        isCompleted = Provider<bool>((ref) {
          return ref.watch(source.select((PlayerProgressSnapshot snapshot) {
            return snapshot.isCompleted;
          }));
        });

  /// Реактивный источник снимка.
  final ProviderListenable<PlayerProgressSnapshot> source;

  final Provider<int> xp;
  final Provider<int> coins;
  final Provider<int> streak;
  final Provider<int> completionPercent;
  final Provider<int> completedLessons;
  final Provider<int> remainingLessons;
  final Provider<bool> isCompleted;
}
