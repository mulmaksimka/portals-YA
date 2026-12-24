/// Словарь Деревни новичков (мир A1).
///
/// Каждый уровень = 3 сессии по 5 новых слов + финальный чек из 10 слов.
/// Повторения в сессиях приходят из уже пройденных сессий этого мира.
/// Редкое слово (rare) — ключ к сундуку с легендарным словом.
library;

class SprintWord {
  final String en;
  final String ru;

  /// Редкое слово: за верный ответ открывается сундук с наградой.
  final bool rare;

  const SprintWord(this.en, this.ru, {this.rare = false});
}

class VillageLevelWords {
  final int level; // 1..3
  final List<List<SprintWord>> sessions; // по 5 новых слов в каждой
  final List<SprintWord> checkWords; // 10 слов для финального чека

  const VillageLevelWords({
    required this.level,
    required this.sessions,
    required this.checkWords,
  });

  /// Все слова уровня — из них собираются варианты ответа.
  List<SprintWord> get allWords => <SprintWord>[for (final s in sessions) ...s];
}

const villageLevels = <VillageLevelWords>[
  VillageLevelWords(
    level: 1,
    sessions: <List<SprintWord>>[
      <SprintWord>[
        SprintWord('cat', 'кот'),
        SprintWord('dog', 'собака'),
        SprintWord('house', 'дом'),
        SprintWord('water', 'вода'),
        SprintWord('bread', 'хлеб'),
      ],
      <SprintWord>[
        SprintWord('tree', 'дерево'),
        SprintWord('sun', 'солнце'),
        SprintWord('book', 'книга'),
        SprintWord('door', 'дверь'),
        SprintWord('milk', 'молоко'),
      ],
      <SprintWord>[
        SprintWord('rain', 'дождь'),
        SprintWord('road', 'дорога'),
        SprintWord('key', 'ключ'),
        SprintWord('table', 'стол'),
        SprintWord('lantern', 'фонарь', rare: true),
      ],
    ],
    checkWords: <SprintWord>[
      SprintWord('cat', 'кот'),
      SprintWord('house', 'дом'),
      SprintWord('water', 'вода'),
      SprintWord('tree', 'дерево'),
      SprintWord('book', 'книга'),
      SprintWord('door', 'дверь'),
      SprintWord('milk', 'молоко'),
      SprintWord('rain', 'дождь'),
      SprintWord('key', 'ключ'),
      SprintWord('lantern', 'фонарь'),
    ],
  ),
  VillageLevelWords(
    level: 2,
    sessions: <List<SprintWord>>[
      <SprintWord>[
        SprintWord('apple', 'яблоко'),
        SprintWord('river', 'река'),
        SprintWord('horse', 'лошадь'),
        SprintWord('window', 'окно'),
        SprintWord('fire', 'огонь'),
      ],
      <SprintWord>[
        SprintWord('star', 'звезда'),
        SprintWord('path', 'тропа'),
        SprintWord('wolf', 'волк'),
        SprintWord('honey', 'мёд'),
        SprintWord('owl', 'сова', rare: true),
      ],
      <SprintWord>[
        SprintWord('forest', 'лес'),
        SprintWord('stone', 'камень'),
        SprintWord('bird', 'птица'),
        SprintWord('cup', 'чашка'),
        SprintWord('bridge', 'мост'),
      ],
    ],
    checkWords: <SprintWord>[
      SprintWord('apple', 'яблоко'),
      SprintWord('river', 'река'),
      SprintWord('fire', 'огонь'),
      SprintWord('star', 'звезда'),
      SprintWord('path', 'тропа'),
      SprintWord('owl', 'сова'),
      SprintWord('honey', 'мёд'),
      SprintWord('forest', 'лес'),
      SprintWord('bird', 'птица'),
      SprintWord('bridge', 'мост'),
    ],
  ),
  VillageLevelWords(
    level: 3,
    sessions: <List<SprintWord>>[
      <SprintWord>[
        SprintWord('sword', 'меч'),
        SprintWord('cave', 'пещера'),
        SprintWord('gold', 'золото'),
        SprintWord('torch', 'факел'),
        SprintWord('arrow', 'стрела'),
      ],
      <SprintWord>[
        SprintWord('shield', 'щит'),
        SprintWord('tower', 'башня'),
        SprintWord('gem', 'самоцвет'),
        SprintWord('boat', 'лодка'),
        SprintWord('night', 'ночь'),
      ],
      <SprintWord>[
        SprintWord('map', 'карта'),
        SprintWord('wizard', 'волшебник'),
        SprintWord('portal', 'портал'),
        SprintWord('dragon', 'дракон', rare: true),
        SprintWord('echo', 'эхо'),
      ],
    ],
    checkWords: <SprintWord>[
      SprintWord('sword', 'меч'),
      SprintWord('gold', 'золото'),
      SprintWord('torch', 'факел'),
      SprintWord('shield', 'щит'),
      SprintWord('gem', 'самоцвет'),
      SprintWord('boat', 'лодка'),
      SprintWord('wizard', 'волшебник'),
      SprintWord('portal', 'портал'),
      SprintWord('dragon', 'дракон'),
      SprintWord('echo', 'эхо'),
    ],
  ),
];

/// Темы слов для словаря. Каждому слову — своя тема:
/// словарь вкладки группируется по темам.
const Map<String, String> wordTopics = <String, String>{
  // Животные
  'cat': 'Животные',
  'dog': 'Животные',
  'horse': 'Животные',
  'wolf': 'Животные',
  'owl': 'Животные',
  'bird': 'Животные',
  'dragon': 'Животные',
  // Природа
  'tree': 'Природа',
  'sun': 'Природа',
  'rain': 'Природа',
  'river': 'Природа',
  'star': 'Природа',
  'fire': 'Природа',
  'forest': 'Природа',
  'stone': 'Природа',
  'night': 'Природа',
  // Дом и вещи
  'house': 'Дом и вещи',
  'door': 'Дом и вещи',
  'window': 'Дом и вещи',
  'table': 'Дом и вещи',
  'cup': 'Дом и вещи',
  'book': 'Дом и вещи',
  'key': 'Дом и вещи',
  'lantern': 'Дом и вещи',
  // Еда и напитки
  'water': 'Еда и напитки',
  'bread': 'Еда и напитки',
  'milk': 'Еда и напитки',
  'apple': 'Еда и напитки',
  'honey': 'Еда и напитки',
  // Приключения
  'road': 'Приключения',
  'path': 'Приключения',
  'bridge': 'Приключения',
  'cave': 'Приключения',
  'boat': 'Приключения',
  'map': 'Приключения',
  'tower': 'Приключения',
  'portal': 'Приключения',
  'sword': 'Приключения',
  'torch': 'Приключения',
  'arrow': 'Приключения',
  'shield': 'Приключения',
  'gem': 'Приключения',
  'gold': 'Приключения',
  'wizard': 'Приключения',
  'echo': 'Приключения',
};

/// Порядок тем для вкладки словаря.
const List<String> wordTopicsOrder = <String>[
  'Животные',
  'Природа',
  'Дом и вещи',
  'Еда и напитки',
  'Приключения',
];

/// Уникальные слова словаря (сессии повторяют чековые — дубликаты
/// отбрасываются, сохраняется первое вхождение).
List<SprintWord> get villageDictionaryWords {
  final List<SprintWord> seen = <SprintWord>[];
  for (final VillageLevelWords data in villageLevels) {
    for (final SprintWord w in data.allWords) {
      if (!seen.any((SprintWord s) => s.en == w.en)) {
        seen.add(w);
      }
    }
  }
  return seen;
}
