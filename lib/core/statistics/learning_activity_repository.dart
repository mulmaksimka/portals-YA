// Интерфейс источника статистики (INC-054, пакет «№53–56»).
//
// Сервис агрегации остаётся чистой функцией; чтение Hive выполняет
// адаптер к текущему репозиторию истории. Реализация в этом пакете
// не создаётся: источник истории сессий в ядре отсутствует, формат
// Hive-ключей не вводится без согласования схемы.

import 'learning_activity_record.dart';

abstract interface class LearningActivityRepository {
  Future<List<LearningActivityRecord>> getAll();
}
