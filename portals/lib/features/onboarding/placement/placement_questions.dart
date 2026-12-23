/// Банк вопросов для портала-квеста (входного теста уровня).
///
/// Каждый вопрос относится к одному из пяти уровней сложности
/// (0 — A1, 1 — A2, 2 — B1, 3 — B2, 4 — C1).
/// Внутри уровня вопросы смешиваются, порядок ответов фиксирован —
/// правильный всегда первый в данных, а при показе порядок не перемешиваем,
/// чтобы сохранить простоту первых версий (позже добавим перемешивание).
class PlacementQuestion {
  const PlacementQuestion({
    required this.band,
    required this.prompt,
    required this.question,
    required this.options,
    required this.correctIndex,
    this.note,
  });

  final int band;
  final String prompt;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String? note;
}

/// Уровни по порядку сложности.
const List<String> cefrLevels = ['A1', 'A2', 'B1', 'B2', 'C1'];

const List<List<PlacementQuestion>> questionsByBand = [
  // --- A1 ---
  [
    PlacementQuestion(
      band: 0,
      prompt: 'Переведи на английский',
      question: 'Собака',
      options: ['dog', 'cat', 'run', 'house'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 0,
      prompt: 'Вставь пропущенное слово',
      question: 'I ___ a student.',
      options: ['am', 'is', 'are', 'be'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 0,
      prompt: 'Переведи на английский',
      question: 'Книга',
      options: ['book', 'look', 'cook', 'sock'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 0,
      prompt: 'Выбери верный вариант',
      question: 'Как сказать «Привет»?',
      options: ['Hi', 'Bye', 'Please', 'Thanks'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 0,
      prompt: 'Вставь пропущенное слово',
      question: 'She ___ tea every morning.',
      options: ['drinks', 'drink', 'drinking', 'drank'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 0,
      prompt: 'Переведи на английский',
      question: 'Красный',
      options: ['red', 'read', 'ready', 'bread'],
      correctIndex: 0,
    ),
  ],
  // --- A2 ---
  [
    PlacementQuestion(
      band: 1,
      prompt: 'Выбери верную форму глагола',
      question: 'Yesterday we ___ to the cinema.',
      options: ['went', 'go', 'goes', 'going'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 1,
      prompt: 'Вставь пропущенное слово',
      question: 'There ___ two apples on the table.',
      options: ['are', 'is', 'am', 'be'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 1,
      prompt: 'Переведи на английский',
      question: 'Кухня',
      options: ['kitchen', 'chicken', 'garden', 'bathroom'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 1,
      prompt: 'Выбери верный вариант',
      question: 'Что означают слова "How are you?"',
      options: ['Как дела?', 'Кто ты?', 'Где ты?', 'Сколько стоит?'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 1,
      prompt: 'Выбери множественное число',
      question: 'child → ?',
      options: ['children', 'childs', 'childrens', 'childes'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 1,
      prompt: 'Переведи на английский',
      question: 'Магазин',
      options: ['shop', 'ship', 'show', 'sheep'],
      correctIndex: 0,
    ),
  ],
  // --- B1 ---
  [
    PlacementQuestion(
      band: 2,
      prompt: 'Вставь пропущенное слово',
      question: 'I ___ TV when the phone rang.',
      options: ['was watching', 'watched', 'have watched', 'watch'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 2,
      prompt: 'Выбери перевод',
      question: 'give up',
      options: ['сдаться', 'поднять', 'отдать', 'уйти'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 2,
      prompt: 'Вставь пропущенное слово',
      question: 'If it rains, we ___ at home.',
      options: ['will stay', 'would stay', 'stayed', 'stay'],
      correctIndex: 0,
      note: 'Первый тип условных: If + Present Simple, then will + глагол.',
    ),
    PlacementQuestion(
      band: 2,
      prompt: 'Выбери антоним',
      question: 'expensive → ?',
      options: ['cheap', 'poor', 'free', 'low'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 2,
      prompt: 'Вставь пропущенное слово',
      question: 'He has lived here ___ 2010.',
      options: ['since', 'for', 'from', 'at'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 2,
      prompt: 'Выбери верный вариант',
      question: 'Что означает "to look forward to"?',
      options: ['с нетерпением ждать', 'смотреть вперёд', 'присматривать', 'жалеть'],
      correctIndex: 0,
    ),
  ],
  // --- B2 ---
  [
    PlacementQuestion(
      band: 3,
      prompt: 'Вставь пропущенное слово',
      question: 'She suggested ___ a taxi.',
      options: ['taking', 'to take', 'take', 'took'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 3,
      prompt: 'Выбери перевод связки',
      question: 'however',
      options: ['тем не менее', 'потому что', 'например', 'таким образом'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 3,
      prompt: 'Вставь пропущенное слово',
      question: 'I wish I ___ more time.',
      options: ['had', 'have', 'will have', 'am having'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 3,
      prompt: 'Выбери перевод',
      question: 'to put off',
      options: ['отложить', 'отключить', 'надеть', 'отодвинуть'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 3,
      prompt: 'Собери устойчивое выражение',
      question: '___ a decision',
      options: ['make', 'do', 'have', 'get'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 3,
      prompt: 'Вставь пропущенное слово',
      question: 'By the time we arrived, the film ___.',
      options: ['had already started', 'already started', 'has already started', 'starts'],
      correctIndex: 0,
    ),
  ],
  // --- C1 ---
  [
    PlacementQuestion(
      band: 4,
      prompt: 'Выбери значение идиомы',
      question: 'to bite the bullet',
      options: [
        'стойко пережить неприятное',
        'уклониться от проблемы',
        'поддаться панике',
        'сделать глупость',
      ],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 4,
      prompt: 'Вставь пропущенное слово',
      question: 'Had I known, I ___ earlier.',
      options: ['would have come', 'would come', 'will come', 'had come'],
      correctIndex: 0,
      note: 'Инверсия в условном третьего типа: Had I known... = If I had known...',
    ),
    PlacementQuestion(
      band: 4,
      prompt: 'Выбери близкое по смыслу слово',
      question: 'ubiquitous',
      options: ['вездесущий', 'редкий', 'вкусный', 'опасный'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 4,
      prompt: 'Выбери самый формальный вариант',
      question: 'get → ?',
      options: ['obtain', 'get', 'got', 'gotten'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 4,
      prompt: 'Вставь пропущенное слово',
      question: 'No sooner ___ than the lights went out.',
      options: ['had we arrived', 'we had arrived', 'we arrived', 'had arrived we'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      band: 4,
      prompt: 'Выбери перевод',
      question: 'to catch up on',
      options: ['наверстать упущенное', 'поймать', 'догнать по цене', 'опоздать'],
      correctIndex: 0,
    ),
  ],
];
