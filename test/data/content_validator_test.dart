import 'package:flutter_test/flutter_test.dart';
import 'package:portals/data/content/content_validator.dart';

Map<String, Object?> _baseWords() {
  Map<String, Object?> word(String en, String ru, {bool rare = false}) =>
      <String, Object?>{
        'en': en,
        'ru': ru,
        if (rare) 'rare': true,
      };
  return <String, Object?>{
    'levels': [
      <String, Object?>{
        'level': 1,
        'sessions': [
          [
            word('a1', 'а1'),
            word('a2', 'а2'),
            word('a3', 'а3'),
            word('a4', 'а4'),
            word('a5', 'а5', rare: true),
          ],
          [
            word('b1', 'б1'),
            word('b2', 'б2'),
            word('b3', 'б3'),
            word('b4', 'б4'),
            word('b5', 'б5'),
          ],
          [
            word('c1', 'в1'),
            word('c2', 'в2'),
            word('c3', 'в3'),
            word('c4', 'в4'),
            word('c5', 'в5'),
          ],
        ],
        'checkWords': [
          word('a1', 'а1'),
          word('a2', 'а2'),
          word('a3', 'а3'),
          word('a4', 'а4'),
          word('a5', 'а5'),
          word('b1', 'б1'),
          word('b2', 'б2'),
          word('b3', 'б3'),
          word('b4', 'б4'),
          word('b5', 'б5'),
        ],
      },
    ],
    'topics': <String, Object?>{
      for (final en in ['a1', 'a2', 'a3', 'a4', 'a5'])
        en: 'Тема1',
      for (final en in ['b1', 'b2', 'b3', 'b4', 'b5'])
        en: 'Тема2',
      for (final en in ['c1', 'c2', 'c3', 'c4', 'c5'])
        en: 'Тема1',
    },
    'topicsOrder': <String>['Тема1', 'Тема2'],
  };
}

Map<String, Object?> _baseDialogs() => <String, Object?>{
      'quests': [
        <String, Object?>{
          'level': 1,
          'scene': 'Рынок',
          'npcName': 'Tom',
          'npcIcon': 'storefront',
          'coins': 30,
          'xp': 20,
          'steps': [
            <String, Object?>{
              'npcEn': 'Hello!',
              'npcRu': 'Привет!',
              'replies': [
                <String, Object?>{
                  'en': 'Hi!',
                  'ru': 'Привет!',
                  'isCorrect': true,
                },
                <String, Object?>{'en': 'The cat.', 'ru': 'Кот.'},
                <String, Object?>{'en': 'The dog.', 'ru': 'Собака.'},
              ],
            },
          ],
        },
      ],
    };

void main() {
  test('Корректный контент слов не даёт ошибок', () {
    expect(validateVillageWordsJson(_baseWords()), isEmpty);
  });

  test('Корректный контент диалогов не даёт ошибок', () {
    expect(
      validateVillageDialogsJson(_baseDialogs(), allowedIcons: {'storefront'}),
      isEmpty,
    );
  });

  test('Не та сессия (2 вместо 3) ловится', () {
    final bad = _baseWords();
    final levels = bad['levels'] as List;
    (levels.first as Map)['sessions'].removeAt(0);
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Не 5 слов в сессии ловится', () {
    final bad = _baseWords();
    final session =
        (((bad['levels'] as List).first as Map)['sessions'] as List).first
            as List;
    session.removeAt(0);
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Ноль редких слов ловится', () {
    final bad = _baseWords();
    final words =
        ((((bad['levels'] as List).first as Map)['sessions'] as List).first
                as List)
            .first as Map;
    words.remove('rare');
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Два редких слова ловятся', () {
    final bad = _baseWords();
    final second =
        ((((bad['levels'] as List).first as Map)['sessions'] as List).first
                as List)[1] as Map;
    second['rare'] = true;
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Девять чековых слов ловятся', () {
    final bad = _baseWords();
    (((bad['levels'] as List).first as Map)['checkWords'] as List).removeAt(0);
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Чековое слово вне сессий ловится', () {
    final bad = _baseWords();
    (((bad['levels'] as List).first as Map)['checkWords'] as List)[0] =
        <String, Object?>{'en': 'unknown', 'ru': 'неизвестно'};
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Пустое поле en ловится', () {
    final bad = _baseWords();
    (((bad['levels'] as List).first as Map)['sessions'] as List).first[0] =
        <String, Object?>{'en': '  ', 'ru': 'слово'};
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Тема без словарного ключа ловится', () {
    final bad = _baseWords();
    (bad['topics'] as Map)['ghost'] = 'Тема1';
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Тема вне topicsOrder ловится', () {
    final bad = _baseWords();
    (bad['topicsOrder'] as List).removeAt(1);
    expect(validateVillageWordsJson(bad), isNotEmpty);
  });

  test('Две верные реплики в шаге ловятся', () {
    final bad = _baseDialogs();
    (((((bad['quests'] as List).first as Map)['steps'] as List).first as Map)
            ['replies'] as List)[1] = <String, Object?>{
      'en': 'Ok!',
      'ru': 'Ок!',
      'isCorrect': true,
    };
    expect(
      validateVillageDialogsJson(bad, allowedIcons: {'storefront'}),
      isNotEmpty,
    );
  });

  test('Ноль верных реплик в шаге ловится', () {
    final bad = _baseDialogs();
    ((((((bad['quests'] as List).first as Map)['steps'] as List).first as Map)
            ['replies'] as List)
        .first as Map)
        .remove('isCorrect');
    expect(
      validateVillageDialogsJson(bad, allowedIcons: {'storefront'}),
      isNotEmpty,
    );
  });

  test('Иконка вне белого списка ловится', () {
    final bad = _baseDialogs();
    ((bad['quests'] as List).first as Map)['npcIcon'] = 'unknown_icon';
    expect(
      validateVillageDialogsJson(bad, allowedIcons: {'storefront'}),
      isNotEmpty,
    );
  });

  test('Квест уровня вне уровней словаря ловится', () {
    final bad = _baseDialogs();
    ((bad['quests'] as List).first as Map)['level'] = 5;
    expect(
      validateVillageDialogsJson(
        bad,
        allowedIcons: {'storefront'},
        allowedLevels: {1},
      ),
      isNotEmpty,
    );
  });
}
