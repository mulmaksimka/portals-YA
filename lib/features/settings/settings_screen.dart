import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/profile_store.dart';
import '../../core/version.dart';

/// Настройки: звук, озвучка слов, вибро-режим тени, гайд,
/// аккаунт и сведения о приложении.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _showGuide(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Правила и гайд'),
        content: const SingleChildScrollView(
          child: Text(
            'Portals — игра-курс английского A1–C1.\n\n'
            '• Миры: выбирай мир на карте и проходи уроки — сессии и чек.\n'
            '• Тренировки в Деревне: Снайпер (реакция), Тень страха '
            '(устойчивость), Словоед (еда), Подземелье (лут за бой), '
            'Разведка (повторение по расписанию).\n'
            '• Босс-файт приходит раз в неделю за жетоном.\n'
            '• Словарь: отмечай слова звёздочкой и откладывай на '
            'повторение — мини-игра закрепит их.\n'
            '• Монеты и опыт копятся в Профиле, звёзды дают прогресс миров.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ProfileStore store = ref.watch(profileStoreProvider);
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки'), centerTitle: true),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          children: [
            SwitchListTile(
              value: store.soundOn,
              onChanged: (bool value) =>
                  ref.read(profileStoreProvider).setSoundOn(value),
              secondary: const Icon(Icons.volume_up_outlined),
              title: const Text('Звуки игры'),
            ),
            SwitchListTile(
              value: store.voiceOn,
              onChanged: (bool value) =>
                  ref.read(profileStoreProvider).setVoiceOn(value),
              secondary: const Icon(Icons.record_voice_over_outlined),
              title: const Text('Озвучка слов'),
            ),
            SwitchListTile(
              value: store.shadowOn,
              onChanged: (bool value) =>
                  ref.read(profileStoreProvider).setShadowOn(value),
              secondary: const Icon(Icons.nightlight_outlined),
              title: const Text('Тень страха'),
              subtitle: const Text('Страшный режим тренировки'),
            ),
            const Divider(),
            const SwitchListTile(
              value: false,
              onChanged: null,
              secondary: Icon(Icons.dark_mode_outlined),
              title: Text('Отключить хоррор-мир'),
              subtitle: Text('Мир ещё не открыт — настройка появится позже'),
            ),
            const SwitchListTile(
              value: false,
              onChanged: null,
              secondary: Icon(Icons.notifications_outlined),
              title: Text('Уведомления'),
              subtitle: Text('Появятся в следующем обновлении'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.auto_stories_outlined),
              title: const Text('Правила игры и гайд'),
              onTap: () => _showGuide(context),
            ),
            const ListTile(
              leading: Icon(Icons.account_circle_outlined),
              title: Text('Аккаунт'),
              subtitle: Text('Вход через Яндекс'),
            ),
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('О приложении'),
              subtitle: Text('Portals v$appVersion'),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Тема оформления и скины интерфейса появятся вместе с '
                'магазинчиком наград.',
                style: textTheme.bodySmall?.copyWith(color: Colors.white54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}