import 'package:flutter/material.dart';

/// Диалоговые квесты Деревни новичков (мир A1).
///
/// Квест = сценка с NPC: NPC говорит по-английски, игрок выбирает
/// реплики. Сцены — «реальная жизнь» деревни: рынок, тропа, кузница.
/// В репликах используются только слова соответствующего уровня.
///
/// Ошибка не наказывается: реплику можно выбрать снова — это
/// разговор, а не экзамен.

class DialogReply {
  final String en;
  final String ru;
  final bool isCorrect;

  const DialogReply(this.en, this.ru, {this.isCorrect = false});
}

class DialogStep {
  final String npcEn;
  final String npcRu;
  final List<DialogReply> replies;

  const DialogStep({
    required this.npcEn,
    required this.npcRu,
    required this.replies,
  });
}

class VillageDialogQuest {
  final int level; // 1..3
  final String scene; // название сценки
  final String npcName;
  final IconData npcIcon;
  final int coins; // награда за первый полный разговор
  final int xp;
  final List<DialogStep> steps;

  const VillageDialogQuest({
    required this.level,
    required this.scene,
    required this.npcName,
    required this.npcIcon,
    required this.coins,
    required this.xp,
    required this.steps,
  });
}

const villageDialogs = <VillageDialogQuest>[
  VillageDialogQuest(
    level: 1,
    scene: 'Рынок',
    npcName: 'Tom',
    npcIcon: Icons.storefront,
    coins: 30,
    xp: 20,
    steps: <DialogStep>[
      DialogStep(
        npcEn: 'Good morning! I have bread, water and milk.',
        npcRu: 'Доброе утро! У меня есть хлеб, вода и молоко.',
        replies: <DialogReply>[
          DialogReply('I want bread, please.', 'Хлеб, пожалуйста.', isCorrect: true),
          DialogReply('My cat is big.', 'Мой кот большой.'),
          DialogReply('The door is green.', 'Дверь зелёная.'),
        ],
      ),
      DialogStep(
        npcEn: 'Bread for you! Ten coins, please.',
        npcRu: 'Хлеб для тебя! Десять монет, пожалуйста.',
        replies: <DialogReply>[
          DialogReply('Here is the money. Thank you!', 'Вот деньги. Спасибо!', isCorrect: true),
          DialogReply('I am a dog.', 'Я — собака.'),
          DialogReply('The rain is on the road.', 'Дождь на дороге.'),
        ],
      ),
      DialogStep(
        npcEn: 'Thank you! Do you want milk too?',
        npcRu: 'Спасибо! Хочешь ещё молоко?',
        replies: <DialogReply>[
          DialogReply('Yes, milk and water, please.', 'Да, молоко и воду, пожалуйста.', isCorrect: true),
          DialogReply('No, I have no book.', 'Нет, у меня нет книги.'),
          DialogReply('The sun is in my house.', 'Солнце в моём доме.'),
        ],
      ),
      DialogStep(
        npcEn: 'Good shopping! See you!',
        npcRu: 'Удачной покупки! До встречи!',
        replies: <DialogReply>[
          DialogReply('Bye! See you!', 'Пока! До встречи!', isCorrect: true),
          DialogReply('The lantern is on the table.', 'Фонарь на столе.'),
          DialogReply('My key is new.', 'Мой ключ новый.'),
        ],
      ),
    ],
  ),
  VillageDialogQuest(
    level: 2,
    scene: 'Лесная тропа',
    npcName: 'Anna',
    npcIcon: Icons.terrain,
    coins: 30,
    xp: 20,
    steps: <DialogStep>[
      DialogStep(
        npcEn: 'Good afternoon! Look at my owl. It lives in the forest.',
        npcRu: 'Добрый день! Посмотри на мою сову. Она живёт в лесу.',
        replies: <DialogReply>[
          DialogReply('Hello! Your owl is beautiful.', 'Привет! Твоя сова красивая.', isCorrect: true),
          DialogReply('I have a big horse.', 'У меня есть большая лошадь.'),
          DialogReply('The bridge is made of stone.', 'Мост сделан из камня.'),
        ],
      ),
      DialogStep(
        npcEn: 'We walk on the path to the river. Watch out for the wolf!',
        npcRu: 'Мы идём по тропе к реке. Берегись волка!',
        replies: <DialogReply>[
          DialogReply('Where is the wolf? I see its eyes.', 'Где волк? Я вижу его глаза.', isCorrect: true),
          DialogReply('The fire is in the window.', 'Огонь в окне.'),
          DialogReply('My cup has honey.', 'В моей чашке мёд.'),
        ],
      ),
      DialogStep(
        npcEn: 'Let us eat. I have honey and an apple.',
        npcRu: 'Давай поедим. У меня есть мёд и яблоко.',
        replies: <DialogReply>[
          DialogReply('Thank you! I love honey with an apple.', 'Спасибо! Обожаю мёд с яблоком.', isCorrect: true),
          DialogReply('The stars are in the river.', 'Звёзды в реке.'),
          DialogReply('The bird sits on a stone.', 'Птица сидит на камне.'),
        ],
      ),
      DialogStep(
        npcEn: 'The path ends at the old bridge. Cross it and good luck!',
        npcRu: 'Тропа заканчивается у старого моста. Переходи и удачи!',
        replies: <DialogReply>[
          DialogReply('Thank you for the walk! Goodbye!', 'Спасибо за прогулку! До свидания!', isCorrect: true),
          DialogReply('My owl drinks milk.', 'Моя сова пьёт молоко.'),
          DialogReply('The wolf has a cup.', 'У волка есть чашка.'),
        ],
      ),
    ],
  ),
  VillageDialogQuest(
    level: 3,
    scene: 'Кузница Стража',
    npcName: 'Erik',
    npcIcon: Icons.construction,
    coins: 40,
    xp: 30,
    steps: <DialogStep>[
      DialogStep(
        npcEn: 'Welcome, hero! You want a sword for the cave?',
        npcRu: 'Добро пожаловать, герой! Тебе нужен меч для пещеры?',
        replies: <DialogReply>[
          DialogReply('Yes! I have a torch and a map.', 'Да! У меня есть факел и карта.', isCorrect: true),
          DialogReply('The tower is gold.', 'Башня золотая.'),
          DialogReply('My boat is on the hill.', 'Моя лодка на холме.'),
        ],
      ),
      DialogStep(
        npcEn: 'Take this shield. Arrows from the tower are fast at night.',
        npcRu: 'Возьми этот щит. Стрелы из башни быстры ночью.',
        replies: <DialogReply>[
          DialogReply('I will hide behind the shield.', 'Я спрячусь за щитом.', isCorrect: true),
          DialogReply('The wizard is on the water.', 'Волшебник на воде.'),
          DialogReply('The echo is my sword.', 'Эхо — мой меч.'),
        ],
      ),
      DialogStep(
        npcEn: 'In the cave lives the dragon. It guards gold and a gem.',
        npcRu: 'В пещере живёт дракон. Он сторожит золото и самоцвет.',
        replies: <DialogReply>[
          DialogReply('I want the gem, not the gold.', 'Мне нужен самоцвет, не золото.', isCorrect: true),
          DialogReply('The night is in the cave.', 'Ночь в пещере.'),
          DialogReply('My torch is on the boat.', 'Мой факел на лодке.'),
        ],
      ),
      DialogStep(
        npcEn: 'Then follow the map to the portal. Good luck, hero!',
        npcRu: 'Тогда иди по карте к порталу. Удачи, герой!',
        replies: <DialogReply>[
          DialogReply('Thank you, Erik! The portal will open tonight!', 'Спасибо, Эрик! Портал откроется сегодня ночью!', isCorrect: true),
          DialogReply('The cave is my shield.', 'Пещера — мой щит.'),
          DialogReply('The dragon has a map.', 'У дракона есть карта.'),
        ],
      ),
    ],
  ),
];
