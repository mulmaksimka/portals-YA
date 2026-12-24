/// Portals ENG.
///
/// Банк вопросов адаптивного входного тестирования.
///
/// Уровни сложности:
/// 0 — A1
/// 1 — A2
/// 2 — B1
/// 3 — B2
/// 4 — C1

library;

const List<String> cefrLevels = <String>[
  'A1',
  'A2',
  'B1',
  'B2',
  'C1',
];

/// Модель одного вопроса.
///
/// correctIndex хранит индекс правильного ответа
/// до перемешивания вариантов интерфейсом.
class PlacementQuestion {
  const PlacementQuestion({
    required this.band,
    required this.prompt,
    required this.question,
    required this.options,
    required this.correctIndex,
    this.note,
  })  : assert(band >= 0 && band < 5),
        assert(correctIndex >= 0);

  final int band;
  final String prompt;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String? note;

  String get correctAnswer => options[correctIndex];

  String get level => cefrLevels[band];

  bool isCorrect(int originalIndex) {
    return originalIndex == correctIndex;
  }
}

/// ============================================================
/// A1 — НАЧАЛЬНЫЙ УРОВЕНЬ
/// ============================================================
const List<PlacementQuestion> questionsA1 = [
  PlacementQuestion(
    band: 0,
    prompt: 'Выбери правильный перевод слова.',
    question: 'Apple',
    options: ['Яблоко', 'Груша', 'Апельсин', 'Виноград'],
    correctIndex: 0,
    note: 'Apple — яблоко. An apple — одно яблоко.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Помоги путешественнику представиться.',
    question: 'I ___ Alex.',
    options: ['is', 'am', 'are', 'be'],
    correctIndex: 1,
    note: 'С местоимением I используется форма am.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Как переводится это слово?',
    question: 'Water',
    options: ['Огонь', 'Земля', 'Вода', 'Воздух'],
    correctIndex: 2,
    note: 'Water — вода. I need water — Мне нужна вода.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Выбери правильное продолжение.',
    question: 'She ___ my friend.',
    options: ['are', 'am', 'be', 'is'],
    correctIndex: 3,
    note: 'С he, she и it используется is.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Выбери правильный перевод.',
    question: 'Good morning!',
    options: ['Доброе утро!', 'Добрый вечер!', 'Спокойной ночи!', 'До свидания!'],
    correctIndex: 0,
    note: 'Good morning — приветствие в первой половине дня.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Какое число зашифровано в портале?',
    question: 'Seven',
    options: ['Пять', 'Семь', 'Девять', 'Одиннадцать'],
    correctIndex: 1,
    note: 'Seven — семь.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Выбери правильный артикль.',
    question: 'I have ___ orange.',
    options: ['a', 'two', 'an', 'many'],
    correctIndex: 2,
    note: 'Перед гласным звуком используется an.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Найди правильный перевод.',
    question: 'Where is my book?',
    options: ['Кто написал книгу?', 'Это твоя книга?', 'Где твой дом?', 'Где моя книга?'],
    correctIndex: 3,
    note: 'Where — где. My — мой, моя, моё.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Выбери правильную форму глагола.',
    question: 'They ___ happy.',
    options: ['are', 'is', 'am', 'has'],
    correctIndex: 0,
    note: 'С they используется are.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Что означает это слово?',
    question: 'House',
    options: ['Дорога', 'Дом', 'Город', 'Лес'],
    correctIndex: 1,
    note: 'House — дом как здание.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Выбери правильный перевод.',
    question: 'I like cats.',
    options: [
      'Я вижу кошек.',
      'Я боюсь кошек.',
      'Мне нравятся кошки.',
      'У меня есть кошка.',
    ],
    correctIndex: 2,
    note: 'I like — мне нравится или мне нравятся.',
  ),
  PlacementQuestion(
    band: 0,
    prompt: 'Заверши предложение.',
    question: 'He ___ a dog.',
    options: ['have', 'are', 'having', 'has'],
    correctIndex: 3,
    note: 'Для he, she и it используется has.',
  ),
];

/// ============================================================
/// A2 — БАЗОВЫЙ УРОВЕНЬ
/// ============================================================
const List<PlacementQuestion> questionsA2 = [
  PlacementQuestion(
    band: 1,
    prompt: 'Выбери правильную форму прошедшего времени.',
    question: 'Yesterday I ___ to the village.',
    options: ['went', 'go', 'going', 'goes'],
    correctIndex: 0,
    note: 'Go — went — gone. Yesterday указывает на прошлое.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Что означает эта фраза?',
    question: 'How much does it cost?',
    options: ['Где это находится?', 'Сколько это стоит?', 'Как это работает?', 'Кому это принадлежит?'],
    correctIndex: 1,
    note: 'How much используется для вопросов о стоимости.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Выбери правильную форму глагола.',
    question: 'She usually ___ tea in the morning.',
    options: ['drink', 'drinking', 'drinks', 'to drink'],
    correctIndex: 2,
    note: 'В Present Simple после she добавляется окончание -s.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Выбери правильное сравнение.',
    question: 'This road is ___ than that one.',
    options: ['long', 'longest', 'more long', 'longer'],
    correctIndex: 3,
    note: 'Long — longer — the longest.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Выбери правильный предлог.',
    question: 'The lesson starts ___ nine o’clock.',
    options: ['at', 'on', 'in', 'by'],
    correctIndex: 0,
    note: 'Для точного времени начала используется at.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Действие происходит прямо сейчас.',
    question: 'Look! The children ___ in the garden.',
    options: ['plays', 'are playing', 'played', 'is playing'],
    correctIndex: 1,
    note: 'Present Continuous: am/is/are + глагол с -ing.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Выбери подходящее слово.',
    question: 'There isn’t ___ milk left.',
    options: ['many', 'a', 'any', 'few'],
    correctIndex: 2,
    note: 'Any часто используется в отрицательных предложениях.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Выбери правильный вопрос.',
    question: 'Где ты живёшь?',
    options: [
      'Where you live?',
      'Where are you live?',
      'Where does you live?',
      'Where do you live?',
    ],
    correctIndex: 3,
    note: 'Для вопроса в Present Simple с you используется do.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Выбери правильный перевод.',
    question: 'I am going to visit my grandmother.',
    options: [
      'Я собираюсь навестить бабушку.',
      'Я уже навестил бабушку.',
      'Я боюсь навещать бабушку.',
      'Я никогда не навещаю бабушку.',
    ],
    correctIndex: 0,
    note: 'Be going to выражает намерение или план.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Заверши предложение.',
    question: 'We ___ a great movie last night.',
    options: ['watch', 'watched', 'watching', 'watches'],
    correctIndex: 1,
    note: 'Watch — правильный глагол: watched.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Выбери правильную форму.',
    question: 'There ___ three keys on the table.',
    options: ['is', 'am', 'are', 'be'],
    correctIndex: 2,
    note: 'Во множественном числе используется there are.',
  ),
  PlacementQuestion(
    band: 1,
    prompt: 'Что означает эта фраза?',
    question: 'Could you help me, please?',
    options: ['Ты уже закончил?', 'Мне нужно идти.', 'Я могу тебе помочь.', 'Не мог бы ты мне помочь?'],
    correctIndex: 3,
    note: 'Could you — вежливая форма просьбы.',
  ),
];

/// ============================================================
/// B1 — СРЕДНИЙ УРОВЕНЬ
/// ============================================================
const List<PlacementQuestion> questionsB1 = [
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери правильную временную форму.',
    question: 'I ___ here since 2020.',
    options: ['have lived', 'live', 'am living', 'will live'],
    correctIndex: 0,
    note: 'Present Perfect связывает прошлое с настоящим.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Заверши условное предложение.',
    question: 'If it rains tomorrow, we ___ at home.',
    options: ['stayed', 'will stay', 'would stayed', 'had stayed'],
    correctIndex: 1,
    note: 'First Conditional: if + Present Simple, will + глагол.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери подходящее продолжение.',
    question: 'She enjoys ___ books in English.',
    options: ['read', 'to read', 'reading', 'reads'],
    correctIndex: 2,
    note: 'После enjoy используется герундий.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери правильный вариант.',
    question: 'This castle ___ in the 18th century.',
    options: ['built', 'has building', 'is build', 'was built'],
    correctIndex: 3,
    note: 'Пассивный залог в прошлом: was/were + V3.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Что означает фразовый глагол?',
    question: 'Never give up.',
    options: ['Никогда не сдавайся.', 'Никогда не возвращайся.', 'Никогда не спеши.', 'Никогда не забывай.'],
    correctIndex: 0,
    note: 'Give up — сдаваться или прекращать попытки.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери правильную конструкцию.',
    question: 'I used ___ football every weekend.',
    options: ['playing', 'to play', 'play', 'played'],
    correctIndex: 1,
    note: 'Used to описывает привычку в прошлом.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери правильное относительное местоимение.',
    question: 'The woman ___ lives next door is a doctor.',
    options: ['which', 'what', 'who', 'where'],
    correctIndex: 2,
    note: 'Who относится к людям.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери правильную форму.',
    question: 'When I arrived, they ___ dinner.',
    options: ['have', 'are having', 'has had', 'were having'],
    correctIndex: 3,
    note: 'Past Continuous описывает процесс в прошлом.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери подходящий предлог.',
    question: 'I am interested ___ learning languages.',
    options: ['in', 'at', 'for', 'with'],
    correctIndex: 0,
    note: 'Устойчивая конструкция: interested in.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери правильное продолжение.',
    question: 'He has never ___ to London.',
    options: ['be', 'been', 'being', 'was'],
    correctIndex: 1,
    note: 'Have been to — побывать в каком-либо месте.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Выбери правильное косвенное выражение.',
    question: 'She asked me where I ___.',
    options: ['did live', 'do live', 'lived', 'am live'],
    correctIndex: 2,
    note: 'В косвенном вопросе сохраняется прямой порядок слов.',
  ),
  PlacementQuestion(
    band: 2,
    prompt: 'Определи значение слова.',
    question: 'Although',
    options: ['Поэтому', 'Поскольку', 'Вместо', 'Хотя'],
    correctIndex: 3,
    note: 'Although используется для выражения противопоставления.',
  ),
];

/// ============================================================
/// B2 — УРОВЕНЬ ВЫШЕ СРЕДНЕГО
/// ============================================================
const List<PlacementQuestion> questionsB2 = [
  PlacementQuestion(
    band: 3,
    prompt: 'Заверши условное предложение.',
    question: 'If I had known, I ___ you.',
    options: ['would have helped', 'will help', 'would helping', 'had help'],
    correctIndex: 0,
    note: 'Third Conditional описывает нереальное прошлое.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери правильную форму.',
    question: 'By next Friday, I ___ the project.',
    options: ['have finish', 'will have finished', 'will finishing', 'would finished'],
    correctIndex: 1,
    note: 'Future Perfect описывает завершение к моменту в будущем.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери правильную конструкцию.',
    question: 'I wish I ___ more time right now.',
    options: ['have', 'will have', 'had', 'am having'],
    correctIndex: 2,
    note: 'Wish + Past Simple выражает желание изменить настоящее.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери грамматически правильный вариант.',
    question: 'Despite ___ tired, she continued working.',
    options: ['be', 'was', 'to be', 'being'],
    correctIndex: 3,
    note: 'После despite возможен герундий.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Определи значение выражения.',
    question: 'To run out of time',
    options: ['Остаться без времени', 'Выиграть время', 'Ускорить время', 'Назначить встречу'],
    correctIndex: 0,
    note: 'Run out of — исчерпать запас чего-либо.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери правильное продолжение.',
    question: 'He denied ___ the documents.',
    options: ['to steal', 'stealing', 'steal', 'stole'],
    correctIndex: 1,
    note: 'После deny используется герундий.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери правильную форму.',
    question: 'You ___ told me earlier. Now it is too late.',
    options: ['must', 'ought', 'should have', 'would'],
    correctIndex: 2,
    note: 'Should have + V3 выражает сожаление или упрёк.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери правильный порядок слов.',
    question: 'Not only ___ late, but he also forgot his keys.',
    options: ['he arrived', 'arrived he', 'he did arrive', 'did he arrive'],
    correctIndex: 3,
    note: 'После Not only в начале предложения нужна инверсия.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери правильное значение.',
    question: 'To put off a meeting',
    options: ['Отложить встречу', 'Провести встречу', 'Забыть о встрече', 'Завершить встречу'],
    correctIndex: 0,
    note: 'Put off — откладывать.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери правильную конструкцию.',
    question: 'It is essential that every applicant ___ on time.',
    options: ['arriving', 'be', 'to be', 'been'],
    correctIndex: 1,
    note: 'Здесь используется сослагательная форма глагола.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Выбери подходящую временную форму.',
    question: 'She ___ for two hours before the bus arrived.',
    options: ['has waited', 'will wait', 'had been waiting', 'is waiting'],
    correctIndex: 2,
    note: 'Past Perfect Continuous подчёркивает длительность действия.',
  ),
  PlacementQuestion(
    band: 3,
    prompt: 'Определи значение слова.',
    question: 'Reliable',
    options: ['Решительный', 'Редкий', 'Зависимый', 'Надёжный'],
    correctIndex: 3,
    note: 'A reliable person — человек, на которого можно положиться.',
  ),
];

/// ============================================================
/// C1 — ПРОДВИНУТЫЙ УРОВЕНЬ
/// ============================================================
const List<PlacementQuestion> questionsC1 = [
  PlacementQuestion(
    band: 4,
    prompt: 'Выбери правильную инверсию.',
    question: 'Rarely ___ such a remarkable performance.',
    options: ['have I seen', 'I have seen', 'I seen', 'I did seen'],
    correctIndex: 0,
    note: 'Rarely в начале предложения вызывает инверсию.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Выбери правильную конструкцию.',
    question: 'Had I been aware of the risks, I ___ differently.',
    options: ['will act', 'would have acted', 'would acting', 'had act'],
    correctIndex: 1,
    note: 'Had I been — инверсия вместо If I had been.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Определи наиболее точное значение.',
    question: 'Ambiguous',
    options: ['Очевидный', 'Обязательный', 'Неоднозначный', 'Незначительный'],
    correctIndex: 2,
    note: 'Ambiguous означает допускающий несколько толкований.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Выбери правильную конструкцию.',
    question: 'No sooner had we arrived ___ it started raining.',
    options: ['when', 'then', 'that', 'than'],
    correctIndex: 3,
    note: 'Устойчивая конструкция: no sooner ... than.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Выбери подходящее слово.',
    question: 'The evidence was too ___ to support a conclusion.',
    options: ['inconclusive', 'compelling', 'decisive', 'conclusive'],
    correctIndex: 0,
    note: 'Inconclusive — не позволяющий сделать однозначный вывод.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Определи значение выражения.',
    question: 'To take something for granted',
    options: ['Получить разрешение', 'Воспринимать как должное', 'Принять решение', 'Пойти на уступку'],
    correctIndex: 1,
    note: 'Выражение означает не ценить то, что кажется само собой разумеющимся.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Выбери правильную форму.',
    question: 'He is believed ___ the country last week.',
    options: ['leaving', 'to leave yesterday', 'to have left', 'having leave'],
    correctIndex: 2,
    note: 'Perfect Infinitive показывает предшествующее действие.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Выбери правильную инверсию.',
    question: 'Under no circumstances ___ this information.',
    options: ['you should disclose', 'you disclose should', 'disclose you should', 'should you disclose'],
    correctIndex: 3,
    note: 'После отрицательного обстоятельства требуется инверсия.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Определи значение слова.',
    question: 'Meticulous',
    options: ['Скрупулёзный', 'Беспечный', 'Мимолётный', 'Противоречивый'],
    correctIndex: 0,
    note: 'Meticulous — очень внимательный к деталям.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Выбери правильное выражение.',
    question: 'Were it not ___ your help, we would be lost.',
    options: ['with', 'for', 'about', 'from'],
    correctIndex: 1,
    note: 'Were it not for — если бы не.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Выбери наиболее точный перевод.',
    question: 'The proposal is feasible.',
    options: ['Предложение обязательно.', 'Предложение отклонено.', 'Предложение осуществимо.', 'Предложение нарушает правила.'],
    correctIndex: 2,
    note: 'Feasible означает практически осуществимый.',
  ),
  PlacementQuestion(
    band: 4,
    prompt: 'Заверши предложение.',
    question: 'Hardly had the meeting begun ___ the alarm rang.',
    options: ['than', 'that', 'although', 'when'],
    correctIndex: 3,
    note: 'Устойчивая конструкция: hardly ... when.',
  ),
];

/// Общий банк вопросов.
///
/// Индекс группы совпадает с индексом уровня CEFR.
const List<List<PlacementQuestion>> questionsByBand = [
  questionsA1,
  questionsA2,
  questionsB1,
  questionsB2,
  questionsC1,
];

/// Количество вопросов во всём банке.
int get placementQuestionCount {
  return questionsByBand.fold<int>(
    0,
    (int total, List<PlacementQuestion> group) => total + group.length,
  );
}

/// Возвращает индекс сложности по обозначению CEFR.
///
/// Неизвестный уровень безопасно преобразуется в A1.
int placementBandForLevel(String level) {
  final int index = cefrLevels.indexOf(level.trim().toUpperCase());
  return index == -1 ? 0 : index;
}
