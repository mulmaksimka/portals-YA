import 'package:flutter/material.dart';

import '../dictionary/dictionary_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';
import '../social/social_screen.dart';
import '../worlds/world_map_screen.dart';

/// Оболочка главного экрана: пять вкладок нижней панели.
///
/// «Профиль» — центральная, приподнятая над панелью (плавающая
/// кнопка с иконкой-амулетом) и визуально крупнее остальных.
/// Остальные четыре — обычные пункты на панели:
/// Миры · Социальная · [Профиль] · Словарь · Настройки.
///
/// IndexedStack держит все вкладки в дереве — состояние карты
/// и словаря не сбрасывается при переключении.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  void _select(int index) {
    if (_tab == index) return;
    setState(() => _tab = index);
  }

  Widget _tabItem(int index, IconData icon, String label) {
    final bool selected = _tab == index;
    final Color color = selected
        ? const Color(0xFF7CE0D3) // акцент порталов
        : Colors.white70;
    return Expanded(
      child: InkResponse(
        onTap: () => _select(index),
        radius: 36,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 22),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
/// IndexedStack заменим на стек с Offstage: скрытые вкладки остаются
/// в дереве (состояние сохраняется), но не рисуются и не ловят нажатия.
      body: Stack(
        children: <Widget>[
          Offstage(offstage: _tab != 0, child: const WorldMapScreen()),
          Offstage(offstage: _tab != 1, child: const SocialScreen()),
          Offstage(offstage: _tab != 2, child: const ProfileScreen()),
          Offstage(offstage: _tab != 3, child: const DictionaryScreen()),
          Offstage(offstage: _tab != 4, child: const SettingsScreen()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'profile-tab-fab',
        tooltip: 'Профиль',
        backgroundColor:
            _tab == 2 ? const Color(0xFF7CE0D3) : Colors.white12,
        onPressed: () => _select(2),
        child: Icon(
          Icons.auto_awesome,
          color: _tab == 2 ? Colors.white : Colors.amberAccent,
          size: 30,
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 6,
        child: Row(
          children: <Widget>[
            _tabItem(0, Icons.map_outlined, 'Миры'),
            _tabItem(1, Icons.people_alt_outlined, 'Социальная'),
            const SizedBox(width: 64), // место под центральную вкладку
            _tabItem(3, Icons.menu_book_outlined, 'Словарь'),
            _tabItem(4, Icons.settings_outlined, 'Настройки'),
          ],
        ),
      ),
    );
  }
}