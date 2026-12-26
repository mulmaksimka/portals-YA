import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/speech/speech_service.dart';
import '../../core/storage/profile_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui/soft_route.dart';
import '../../data/content/village_content_provider.dart';
import '../../data/content/word_id.dart';
import '../worlds/world_info.dart';
import 'repeat_game_screen.dart';

/// Словарь: раздел «Темы» (слова по темам), «Избранное»
/// (отмеченные звёздочкой) и «Повторение» (слова после уроков).
/// Отсюда запускается мини-игра на повторение.
class DictionaryScreen extends ConsumerStatefulWidget {
  const DictionaryScreen({super.key});

  @override
  ConsumerState<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends ConsumerState<DictionaryScreen> {
  int _section = 0;

  /// Уровень каждого слова контента — для idFor(level).
  Map<String, int> _levelByEn(VillageContent content) => <String, int>{
        for (int i = 0; i < content.levels.length; i++)
          for (final SprintWord w in content.levels[i].allWords)
            w.en: i + 1,
      };

  SprintWord? _byEn(List<SprintWord> words, String en) {
    for (final SprintWord w in words) {
      if (w.en == en) return w;
    }
    return null;
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {});
  }

  Widget _wordRow(SprintWord w, int level, ProfileStore store) {
    final String wordId = w.idFor(level);
    final bool isFav = store.favorites.contains(wordId);
    final bool inRepeats = store.repeats.contains(wordId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
          child: Row(
            children: [
              IconButton(
                icon: Icon(
                  isFav ? Icons.star : Icons.star_border,
                  color: Colors.amberAccent,
                  size: 22,
                ),
                tooltip: 'Избранное',
                onPressed: () async {
                  await store.toggleFavorite(wordId);
                  await _refresh();
                },
              ),
              Expanded(
                child: Text(
                  '${w.en} — ${w.ru}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.record_voice_over,
                    size: 20, color: AppTheme.portalTeal),
                tooltip: 'Послушать',
                onPressed: () =>
                    ref.read(speechServiceProvider).speak(w.en),
              ),
              IconButton(
                icon: Icon(
                  inRepeats ? Icons.bookmark : Icons.bookmark_add,
                  size: 20,
                  color: inRepeats ? AppTheme.portalTeal : Colors.white70,
                ),
                tooltip: 'В повторение',
                onPressed: () async {
                  if (inRepeats) {
                    await store.removeRepeatWord(wordId);
                  } else {
                    await store.addRepeatWord(wordId);
                  }
                  await _refresh();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Все темы с их словами — для раздела «Темы».
  /// Этап 2 A3-07: темы и слова приходят из контента провайдера.
  Map<String, List<SprintWord>> _byTopic(
    List<SprintWord> words,
    Map<String, String> topics,
    List<String> topicsOrder,
  ) {
    final Map<String, List<SprintWord>> groups = <String, List<SprintWord>>{
      for (final String topic in topicsOrder) topic: <SprintWord>[],
    };
    for (final SprintWord w in words) {
      groups.putIfAbsent(topics[w.en] ?? 'Прочее', () => <SprintWord>[])
          .add(w);
    }
    return groups;
  }

  Future<void> _openRepeatGame() async {
    await Navigator.of(context).push(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            RepeatGameScreen(world: worlds.first),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final VillageContent? content =
        ref.watch(villageContentProvider).valueOrNull;
    if (content == null) {
      // Контент ещё грузится: индикатор без слов.
      return Scaffold(
        appBar: AppBar(title: const Text('Словарь'), centerTitle: true),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final ProfileStore store = ref.watch(profileStoreProvider);
    final TextTheme textTheme = Theme.of(context).textTheme;
    final List<SprintWord> all = <SprintWord>[
      for (final VillageLevelWords level in content.levels) ...level.allWords,
    ];
    final Map<String, List<SprintWord>> groups =
        _byTopic(all, content.topics, content.topicsOrder);
    final Map<String, int> levelByEn = _levelByEn(content);

    // A3-06 этап 3: favorites/repeats хранят wordId; для карточек
    // ищем написание умным разбором (enFromWordId), legacy-списки
    // старых профилей тоже видны.
    SprintWord? byEnWordId(String wordId) =>
        _byEn(all, enFromWordId(wordId) ?? wordId);
    final List<SprintWord> favorites = <SprintWord>[
      for (final String wordId in store.favorites)
        if (byEnWordId(wordId) != null) byEnWordId(wordId)!,
    ];
    final List<SprintWord> repeats = <SprintWord>[
      for (final String wordId in store.repeats)
        if (byEnWordId(wordId) != null) byEnWordId(wordId)!,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Словарь'), centerTitle: true),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SegmentedButton<int>(
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(value: 0, label: Text('Темы')),
                  ButtonSegment<int>(value: 1, label: Text('Избранное')),
                  ButtonSegment<int>(value: 2, label: Text('Повторение')),
                ],
                selected: <int>{_section},
                onSelectionChanged: (Set<int> value) {
                  setState(() => _section = value.first);
                },
              ),
            ),
            Expanded(child: _sectionContent(
                store, textTheme, groups, favorites, repeats,
                content.topicsOrder, levelByEn)),
          ],
        ),
      ),
    );
  }

  Widget _sectionContent(
    ProfileStore store,
    TextTheme textTheme,
    Map<String, List<SprintWord>> groups,
    List<SprintWord> favorites,
    List<SprintWord> repeats,
    List<String> topicsOrder,
    Map<String, int> levelByEn,
  ) {
    if (_section == 0) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final String topic in topicsOrder) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Row(
                children: [
                  Text(
                    topic,
                    style: textTheme.titleSmall
                        ?.copyWith(color: AppTheme.portalTeal),
                  ),
                  const Spacer(),
                  Text(
                    '${groups[topic]?.length ?? 0} слов',
                    style: textTheme.bodySmall
                        ?.copyWith(color: Colors.white54),
                  ),
                ],
              ),
            ),
            for (final SprintWord w in groups[topic] ?? <SprintWord>[])
              _wordRow(w, levelByEn[w.en] ?? 1, store),
          ],
        ],
      );
    }
    if (_section == 1) {
      return favorites.isEmpty
          ? _emptyHint('Пока пусто. Отмечай слова звёздочкой во вкладке «Темы» — они соберутся здесь.')
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
              for (final SprintWord w in favorites)
                _wordRow(w, levelByEn[w.en] ?? 1, store),
            ],
            );
    }
    return repeats.isEmpty
        ? _emptyHint('Раздел пуст. После урока жми «Добавить слова в повторение» — и они появятся здесь.')
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.sports_esports),
                    label: const Text('Мини-игра на повторение'),
                    onPressed: _openRepeatGame,
                  ),
                ),
              ),
              for (final SprintWord w in repeats)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      title: Text(
                        '${w.en} — ${w.ru}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.bookmark_remove,
                            size: 20, color: Colors.white70),
                        tooltip: 'Убрать из повторения',
                        onPressed: () async {
                          await store.removeRepeatWord(
                            w.idFor(levelByEn[w.en] ?? 1),
                          );
                          await _refresh();
                        },
                      ),
                    ),
                  ),
                ),
            ],
          );
  }

  Widget _emptyHint(String text) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Colors.white70),
        ),
      ),
    );
  }
}