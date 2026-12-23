import 'package:flutter/material.dart';

/// Описание игрового мира на карте порталов.
///
/// Миры передают настроение жанра оригинальными названиями —
/// без чужих торговых марок. Пока все миры, кроме стартового,
/// «строятся»: по мере разработки они будут открываться.
class WorldInfo {
  const WorldInfo({
    required this.id,
    required this.title,
    required this.cefrLabel,
    required this.genre,
    required this.subtitle,
    required this.icon,
    required this.colors,
    this.isLocked = false,
  });

  final String id;
  final String title;
  final String cefrLabel;
  final String genre;
  final String subtitle;
  final IconData icon;
  final List<Color> colors;
  final bool isLocked;
}

/// Карта из 15 миров, распределённых по уровням CEFR.
const List<WorldInfo> worlds = [
  // --- A1 ---
  WorldInfo(
    id: 'village',
    title: 'Деревня новичков',
    cefrLabel: 'A1',
    genre: 'Уютное начало приключения',
    subtitle: 'Учимся базовым механикам игры и языка в дружелюбной деревне',
    icon: Icons.cottage,
    colors: [Color(0xFF2E7D32), Color(0xFF00897B)],
  ),
  // --- A2 ---
  WorldInfo(
    id: 'pier',
    title: 'Старый причал',
    cefrLabel: 'A2',
    genre: 'Торговля и порт',
    subtitle: 'Рынок, лавки, торговцы: покупай, торгуйся, строй фразы',
    icon: Icons.storefront,
    colors: [Color(0xFF00695C), Color(0xFF0277BD)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'city',
    title: 'Город',
    cefrLabel: 'A2',
    genre: 'Повседневный симулятор',
    subtitle: 'Магазины, транспорт, рестораны и медпункт — жизнь большого города',
    icon: Icons.location_city,
    colors: [Color(0xFF4527A0), Color(0xFF283593)],
    isLocked: true,
  ),
  // --- B1 ---
  WorldInfo(
    id: 'neon_ridge',
    title: 'Неоновый рубеж',
    cefrLabel: 'B1',
    genre: 'Киберпанк-экшен',
    subtitle: 'Ночной мегаполис: скорость, неон и уличный сленг',
    icon: Icons.bolt,
    colors: [Color(0xFF311B92), Color(0xFFAA00FF)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'siege',
    title: 'Рубеж осады',
    cefrLabel: 'B1',
    genre: 'Оборона и стратегия',
    subtitle: 'Держи форт: команды, тактика и быстрые решения под давлением',
    icon: Icons.shield,
    colors: [Color(0xFF263238), Color(0xFF546E7A)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'wasteland',
    title: 'Дороги пустоши',
    cefrLabel: 'B1–B2',
    genre: 'Постапокалипсис, выживание',
    subtitle: 'Дороги через пустошь: припасы, опасности и дорожные разговоры',
    icon: Icons.wb_sunny,
    colors: [Color(0xFFBF360C), Color(0xFF4E342E)],
    isLocked: true,
  ),
  // --- B2 ---
  WorldInfo(
    id: 'lost_island',
    title: 'Затерянный остров',
    cefrLabel: 'B2',
    genre: 'Выживание и крафт',
    subtitle: 'Остров без карты: исследуй, строй, выживай — и рассказывай об этом',
    icon: Icons.beach_access,
    colors: [Color(0xFF00695C), Color(0xFF558B2F)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'manor',
    title: 'Старый особняк',
    cefrLabel: 'B2',
    genre: 'Хоррор, мистика',
    subtitle: 'Дом с секретами: серия верных ответов отгоняет то, что бродит в тени',
    icon: Icons.dark_mode,
    colors: [Color(0xFF212121), Color(0xFF4E342E)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'ruins',
    title: 'Древние руины',
    cefrLabel: 'B2',
    genre: 'RPG-подземелье',
    subtitle: 'Катакомбы и загадки: каждый выученный навык — новый уровень героя',
    icon: Icons.account_balance,
    colors: [Color(0xFF4E342E), Color(0xFF6D4C41)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'starship',
    title: 'Корабль «Странник»',
    cefrLabel: 'B2',
    genre: 'Космическая станция',
    subtitle: 'Межзвёздный корабль: бортовые журналы, переговоры, чёрные ходы',
    icon: Icons.rocket_launch,
    colors: [Color(0xFF0D47A1), Color(0xFF311B92)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'depths',
    title: 'Глубины океана',
    cefrLabel: 'B2',
    genre: 'Подводное выживание',
    subtitle: 'База на дне океана: тишина, давление и один быстрый выход наверх',
    icon: Icons.waves,
    colors: [Color(0xFF01579B), Color(0xFF006064)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'watchtower',
    title: 'Вышка наблюдателя',
    cefrLabel: 'B2',
    genre: 'Стелс и разведка',
    subtitle: 'Слушай радиоэфир и считай слова: кто промахнулся — тот попал в квест',
    icon: Icons.visibility,
    colors: [Color(0xFF37474F), Color(0xFF1C313A)],
    isLocked: true,
  ),
  // --- C1 ---
  WorldInfo(
    id: 'night_express',
    title: 'Ночной экспресс',
    cefrLabel: 'C1',
    genre: 'Детектив',
    subtitle: 'Долгий поезд и хитрый убийца: допросы, уловки и тонкие намёки',
    icon: Icons.train,
    colors: [Color(0xFF880E4F), Color(0xFF3E2723)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'atlas_lab',
    title: 'Лаборатория «Атлас»',
    cefrLabel: 'C1',
    genre: 'Научная фантастика',
    subtitle: 'Исследования будущего: профессиональная лексика и длинные отчёты',
    icon: Icons.science,
    colors: [Color(0xFF004D40), Color(0xFF00BFA5)],
    isLocked: true,
  ),
  WorldInfo(
    id: 'eternal_castle',
    title: 'Замок вечности',
    cefrLabel: 'C1',
    genre: 'Эпический финал',
    subtitle: 'Финальная крепость: всё, что выучено за игру, сойдётся здесь',
    icon: Icons.castle,
    colors: [Color(0xFF1A1A2E), Color(0xFF4A148C)],
    isLocked: true,
  ),
];
